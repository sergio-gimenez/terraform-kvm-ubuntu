#!/bin/bash
#
# setup_bridge.sh - Create a Linux bridge for libvirt VMs (idempotent)
#
# Usage:
#   ./setup_bridge.sh                  # Interactive mode (prompts for NIC)
#   ./setup_bridge.sh --auto           # Auto-detect active ethernet NIC
#   ./setup_bridge.sh --iface eth0     # Use a specific NIC
#   ./setup_bridge.sh --iface eth0 --mac aa:bb:cc:dd:ee:ff
#
# Portable across Debian-based systems. Automatically detects whether the host
# uses NetworkManager, netplan, or plain systemd-networkd and creates the bridge
# using the appropriate tool.
#
# Safe to re-run: exits early when the bridge is already up, and handles
# partial states (bridge defined but down, connections exist but inactive, etc.).

set -euo pipefail

BRIDGE_NAME="tf-bridge"
AUTO_MODE=false
IFACE=""
MAC=""

# ---------------------------------------------------------------------------
# Parse arguments
# ---------------------------------------------------------------------------

while [ $# -gt 0 ]; do
  case "$1" in
    --auto)      AUTO_MODE=true; shift ;;
    --iface)     IFACE="$2"; shift 2 ;;
    --mac)       MAC="$2"; shift 2 ;;
    -h|--help)
      echo "Usage: $0 [--auto] [--iface NIC] [--mac MAC]"
      echo "  --auto     Auto-detect active ethernet NIC, no prompts"
      echo "  --iface    Specify which NIC to bridge"
      echo "  --mac      Set bridge MAC address"
      exit 0
      ;;
    *) echo "Unknown option: $1"; exit 1 ;;
  esac
done

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

prompt() {
  local label="$1"
  local default="$2"
  local value=""

  if [ -n "$default" ]; then
    read -r -p "$label [$default]: " value
    echo "${value:-$default}"
  else
    read -r -p "$label: " value
    echo "$value"
  fi
}

prompt_required() {
  local label="$1"
  local default="$2"
  local value=""

  while true; do
    value="$(prompt "$label" "$default")"
    if [ -n "$value" ]; then
      echo "$value"
      return
    fi
    echo "Value required. Please try again."
  done
}

prompt_yes_no() {
  local label="$1"
  local default="$2"
  local value=""

  while true; do
    value="$(prompt "$label" "$default")"
    case "$value" in
      y|Y|yes|YES) echo "yes"; return ;;
      n|N|no|NO)   echo "no";  return ;;
    esac
    echo "Please enter yes or no."
  done
}

# Detect which networking backend is managing this host.
detect_backend() {
  if systemctl is-active --quiet NetworkManager 2>/dev/null && command -v nmcli >/dev/null 2>&1; then
    echo "networkmanager"
  elif command -v netplan >/dev/null 2>&1; then
    echo "netplan"
  elif systemctl is-enabled --quiet systemd-networkd 2>/dev/null || \
       systemctl is-active  --quiet systemd-networkd 2>/dev/null; then
    echo "systemd-networkd"
  else
    echo "none"
  fi
}

bridge_exists() {
  ip link show "$BRIDGE_NAME" >/dev/null 2>&1
}

bridge_has_ip() {
  ip -4 addr show "$BRIDGE_NAME" 2>/dev/null | grep -q 'inet '
}

wait_for_ip() {
  echo "Waiting for DHCP lease on $BRIDGE_NAME ..."
  for _ in $(seq 1 20); do
    if bridge_has_ip; then
      return 0
    fi
    sleep 1
  done
  return 1
}

show_result() {
  echo ""
  if bridge_has_ip; then
    echo "Bridge $BRIDGE_NAME is UP with an IP address:"
    ip -4 addr show "$BRIDGE_NAME"
    echo ""
    echo "Bridge ready. VMs using libvirt network 'bridged-sna-vlan' will now"
    echo "appear on your LAN and get DHCP from your router."
  else
    echo "WARNING: Bridge $BRIDGE_NAME was created but has no IP yet."
    echo "Check: ip addr show $BRIDGE_NAME"
    echo "You may need to wait longer or debug DHCP."
    return 1
  fi
}

# Auto-detect the first active physical ethernet NIC.
# Skips loopback, wireless, docker, veth, bridges, wireguard, etc.
auto_detect_iface() {
  local dev state
  for dev in /sys/class/net/*; do
    dev="$(basename "$dev")"
    case "$dev" in
      lo|docker*|br-*|veth*|virbr*|wl*|wg*|$BRIDGE_NAME) continue ;;
    esac
    # Must have a device driver (i.e. a physical device)
    [ -d "/sys/class/net/$dev/device" ] 2>/dev/null || continue
    state="$(cat "/sys/class/net/$dev/operstate" 2>/dev/null || echo "unknown")"
    if [ "$state" = "up" ]; then
      echo "$dev"
      return 0
    fi
  done
  # No "up" interface found; try any physical ethernet
  for dev in /sys/class/net/*; do
    dev="$(basename "$dev")"
    case "$dev" in
      lo|docker*|br-*|veth*|virbr*|wl*|wg*|$BRIDGE_NAME) continue ;;
    esac
    [ -d "/sys/class/net/$dev/device" ] 2>/dev/null || continue
    echo "$dev"
    return 0
  done
  return 1
}

# ---------------------------------------------------------------------------
# Bridge already fully operational? Exit early.
# ---------------------------------------------------------------------------

if bridge_exists && bridge_has_ip; then
  echo "Bridge $BRIDGE_NAME already exists and has an IP address."
  ip -4 addr show "$BRIDGE_NAME"
  echo ""
  echo "Nothing to do."
  exit 0
fi

# ---------------------------------------------------------------------------
# Detect backend early (needed for partial-state recovery)
# ---------------------------------------------------------------------------

BACKEND="$(detect_backend)"

# ---------------------------------------------------------------------------
# Handle partial state: bridge link exists but has no IP.
# ---------------------------------------------------------------------------

if bridge_exists && ! bridge_has_ip; then
  echo "Bridge $BRIDGE_NAME exists but has no IP. Attempting to bring it up..."

  case "$BACKEND" in
    networkmanager)
      if nmcli connection show "$BRIDGE_NAME" >/dev/null 2>&1; then
        sudo nmcli connection up "$BRIDGE_NAME" 2>/dev/null || true
        if wait_for_ip; then show_result; exit 0; fi
        echo "Could not get IP by activating existing connection. Will recreate."
      fi
      ;;
    netplan)
      sudo netplan apply 2>/dev/null || true
      if wait_for_ip; then show_result; exit 0; fi
      echo "Netplan apply did not bring the bridge up. Will recreate."
      ;;
    systemd-networkd)
      sudo networkctl reload 2>/dev/null || sudo systemctl restart systemd-networkd 2>/dev/null || true
      if wait_for_ip; then show_result; exit 0; fi
      echo "systemd-networkd reload did not bring the bridge up. Will recreate."
      ;;
    none)
      sudo ip link set dev "$BRIDGE_NAME" up 2>/dev/null || true
      if command -v dhclient >/dev/null 2>&1; then
        sudo dhclient "$BRIDGE_NAME" 2>/dev/null || true
      fi
      if wait_for_ip; then show_result; exit 0; fi
      echo "Could not get IP on existing bridge. Will recreate."
      ;;
  esac
fi

# ---------------------------------------------------------------------------
# Handle partial state (NetworkManager): NM connections exist but no link
# ---------------------------------------------------------------------------

if [ "$BACKEND" = "networkmanager" ] && ! bridge_exists; then
  if nmcli connection show "$BRIDGE_NAME" >/dev/null 2>&1; then
    echo "NM connection '$BRIDGE_NAME' exists but bridge link is missing. Activating..."
    sudo nmcli connection up "$BRIDGE_NAME" 2>/dev/null || true
    if wait_for_ip; then show_result; exit 0; fi
    echo "Activation failed. Will recreate."
  fi
fi

# ---------------------------------------------------------------------------
# Determine which NIC to bridge
# ---------------------------------------------------------------------------

if [ -n "$IFACE" ]; then
  # Provided via --iface
  iface="$IFACE"
elif $AUTO_MODE; then
  # Auto-detect
  iface="$(auto_detect_iface)" || { echo "ERROR: No physical ethernet NIC found."; exit 1; }
  echo "Auto-detected interface: $iface"
else
  # Interactive
  echo ""
  echo "Bridge setup for libvirt (creates ${BRIDGE_NAME})"
  echo "This will briefly interrupt your wired connection while the bridge is created."
  echo "Detected networking backend: $BACKEND"
  echo ""
  echo "Detected physical ethernet interfaces:"
  for dev in /sys/class/net/*; do
    dev="$(basename "$dev")"
    case "$dev" in
      lo|docker*|br-*|veth*|virbr*|wl*|wg*|$BRIDGE_NAME) continue ;;
    esac
    [ -d "/sys/class/net/$dev/device" ] 2>/dev/null || continue
    state="$(cat "/sys/class/net/$dev/operstate" 2>/dev/null || echo "unknown")"
    driver="$(basename "$(readlink -f "/sys/class/net/$dev/device/driver" 2>/dev/null)" 2>/dev/null || echo "")"
    echo "  $dev  (state: $state)  driver: $driver"
  done
  echo ""
  iface="$(prompt_required "Physical interface to bridge" "")"
fi

# Validate
if ! ip link show "$iface" >/dev/null 2>&1; then
  echo "Error: interface $iface does not exist."
  exit 1
fi

mac="$MAC"

# Confirm in interactive mode
if ! $AUTO_MODE && [ -z "$IFACE" ]; then
  echo ""
  confirm="$(prompt_yes_no "Create bridge $BRIDGE_NAME on $iface? (will briefly drop connection)" "yes")"
  if [ "$confirm" = "no" ]; then
    echo "Aborted."
    exit 0
  fi
fi

# ---------------------------------------------------------------------------
# Backend-specific bridge creation
# ---------------------------------------------------------------------------

echo ""
echo "Using backend: $BACKEND"
echo "Bridging interface: $iface"

case "$BACKEND" in

  # =========================================================================
  # NetworkManager (nmcli)
  # =========================================================================
  networkmanager)
    # Idempotent cleanup: remove stale connections before recreating
    if nmcli connection show "$BRIDGE_NAME" >/dev/null 2>&1; then
      echo "Removing stale NM connection: $BRIDGE_NAME"
      sudo nmcli connection delete "$BRIDGE_NAME" 2>/dev/null || true
    fi
    if nmcli connection show "bridge-slave-$iface" >/dev/null 2>&1; then
      echo "Removing stale NM slave connection: bridge-slave-$iface"
      sudo nmcli connection delete "bridge-slave-$iface" 2>/dev/null || true
    fi
    if bridge_exists; then
      echo "Removing stale bridge link"
      sudo ip link set dev "$BRIDGE_NAME" down 2>/dev/null || true
      sudo ip link delete "$BRIDGE_NAME" type bridge 2>/dev/null || true
    fi

    echo "Creating bridge $BRIDGE_NAME via NetworkManager"

    mac_args=()
    if [ -n "$mac" ]; then
      mac_args=(bridge.mac-address "$mac")
    fi

    sudo nmcli connection add type bridge \
      ifname "$BRIDGE_NAME" \
      con-name "$BRIDGE_NAME" \
      autoconnect yes \
      ipv4.method auto \
      ipv6.method auto \
      bridge.stp no \
      "${mac_args[@]}"

    sudo nmcli connection add type bridge-slave \
      ifname "$iface" \
      con-name "bridge-slave-$iface" \
      master "$BRIDGE_NAME" \
      autoconnect yes

    current_conn="$(nmcli -t -f NAME,DEVICE connection show --active 2>/dev/null | grep ":${iface}$" | head -1 | cut -d: -f1)" || true
    if [ -n "$current_conn" ] && [ "$current_conn" != "$BRIDGE_NAME" ] && [ "$current_conn" != "bridge-slave-$iface" ]; then
      echo "Deactivating current connection '$current_conn' on $iface"
      sudo nmcli connection down "$current_conn" 2>/dev/null || true
    fi

    echo "Activating bridge"
    sudo nmcli connection up "$BRIDGE_NAME" 2>/dev/null || true
    wait_for_ip || true
    ;;

  # =========================================================================
  # Netplan
  # =========================================================================
  netplan)
    NETPLAN_FILE="/etc/netplan/99-tf-bridge.yaml"

    if [ -f "$NETPLAN_FILE" ]; then
      echo "$NETPLAN_FILE already exists, overwriting (idempotent run)"
      backup_file="${NETPLAN_FILE}.bak-$(date +%Y%m%d%H%M%S)"
      sudo cp "$NETPLAN_FILE" "$backup_file"
      echo "Backup: $backup_file"
    fi

    mac_block=""
    if [ -n "$mac" ]; then
      mac_block=$'\n'"      macaddress: ${mac}"
    fi

    sudo mkdir -p "$(dirname "$NETPLAN_FILE")"
    sudo tee "$NETPLAN_FILE" > /dev/null <<NETPLAN_EOF
network:
  version: 2
  ethernets:
    ${iface}:
      dhcp4: false
  bridges:
    ${BRIDGE_NAME}:
      interfaces:
        - ${iface}
      dhcp4: true${mac_block}
NETPLAN_EOF

    echo "Applying netplan"
    sudo netplan apply
    wait_for_ip || true
    ;;

  # =========================================================================
  # systemd-networkd
  # =========================================================================
  systemd-networkd)
    NETDEV_FILE="/etc/systemd/network/50-tf-bridge.netdev"
    NETWORK_FILE="/etc/systemd/network/51-tf-bridge.network"
    SLAVE_FILE="/etc/systemd/network/52-tf-bridge-slave.network"

    echo "Writing systemd-networkd config for $BRIDGE_NAME"

    mac_line=""
    if [ -n "$mac" ]; then
      mac_line="MACAddress=${mac}"
    fi

    sudo tee "$NETDEV_FILE" > /dev/null <<EOF
[NetDev]
Name=${BRIDGE_NAME}
Kind=bridge
${mac_line}
EOF

    sudo tee "$NETWORK_FILE" > /dev/null <<EOF
[Match]
Name=${BRIDGE_NAME}

[Network]
DHCP=yes

[DHCP]
UseDNS=yes
EOF

    sudo tee "$SLAVE_FILE" > /dev/null <<EOF
[Match]
Name=${iface}

[Network]
Bridge=${BRIDGE_NAME}
EOF

    sudo systemctl enable --now systemd-networkd
    sudo networkctl reload 2>/dev/null || sudo systemctl restart systemd-networkd
    wait_for_ip || true
    ;;

  # =========================================================================
  # Fallback: raw ip commands (non-persistent)
  # =========================================================================
  none)
    echo "WARNING: No supported network manager found."
    echo "Creating bridge with raw ip commands. This will NOT persist across reboots."

    if ! bridge_exists; then
      sudo ip link add name "$BRIDGE_NAME" type bridge
    fi
    if [ -n "$mac" ]; then
      sudo ip link set dev "$BRIDGE_NAME" address "$mac"
    fi
    if ! ip link show "$iface" 2>/dev/null | grep -q "master $BRIDGE_NAME"; then
      sudo ip link set dev "$iface" master "$BRIDGE_NAME"
    fi
    sudo ip link set dev "$BRIDGE_NAME" up

    if command -v dhclient >/dev/null 2>&1; then
      sudo dhclient "$BRIDGE_NAME" 2>/dev/null || true
    else
      echo "dhclient not found. Please obtain an IP manually."
    fi
    wait_for_ip || true
    ;;
esac

# ---------------------------------------------------------------------------
# Verify
# ---------------------------------------------------------------------------

show_result
