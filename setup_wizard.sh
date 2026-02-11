#!/bin/bash

set -euo pipefail

CONFIG_FILE="./tfvars/config.tfvars"
DEBIAN_13_IMG="https://cloud.debian.org/images/cloud/trixie/daily/latest/debian-13-generic-amd64-daily.qcow2"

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

prompt_number() {
  local label="$1"
  local default="$2"
  local value=""

  while true; do
    value="$(prompt "$label" "$default")"
    if [[ "$value" =~ ^[0-9]+$ ]]; then
      echo "$value"
      return
    fi
    echo "Please enter a whole number."
  done
}

prompt_choice() {
  local label="$1"
  local default="$2"
  local value=""

  while true; do
    value="$(prompt "$label" "$default")"
    case "$value" in
      dhcp|static)
        echo "$value"
        return
        ;;
    esac
    echo "Please enter 'dhcp' or 'static'."
  done
}

prompt_yes_no() {
  local label="$1"
  local default="$2"
  local value=""

  while true; do
    value="$(prompt "$label" "$default")"
    case "$value" in
      y|Y|yes|YES)
        echo "yes"
        return
        ;;
      n|N|no|NO)
        echo "no"
        return
        ;;
    esac
    echo "Please enter yes or no."
  done
}

prompt_password() {
  local label="$1"
  local default="$2"
  local value=""
  local confirm=""

  while true; do
    if [ -n "$default" ]; then
      read -r -s -p "$label [$default]: " value
      echo "" >&2
      value="${value:-$default}"
    else
      read -r -s -p "$label: " value
      echo "" >&2
    fi

    if [ -z "$value" ]; then
      echo "Password cannot be empty. Please try again." >&2
      continue
    fi

    read -r -s -p "Confirm password: " confirm
    echo "" >&2
    if [ "$value" = "$confirm" ]; then
      echo "$value"
      return
    fi
    echo "Passwords do not match. Please try again." >&2
  done
}

build_string_list() {
  local -a items=("$@")
  local out="["
  local i

  for i in "${!items[@]}"; do
    if [ "$i" -gt 0 ]; then
      out+=", "
    fi
    out+="\"${items[$i]}\""
  done
  out+="]"
  echo "$out"
}

build_number_list() {
  local -a items=("$@")
  local out="["
  local i

  for i in "${!items[@]}"; do
    if [ "$i" -gt 0 ]; then
      out+=", "
    fi
    out+="${items[$i]}"
  done
  out+="]"
  echo "$out"
}

echo "Terraform KVM Ubuntu - Setup Wizard"
echo "This will write ${CONFIG_FILE}"
echo ""

if [ -f "$CONFIG_FILE" ]; then
  overwrite="$(prompt_yes_no "${CONFIG_FILE} already exists. Overwrite" "yes")"
  if [ "$overwrite" = "no" ]; then
    echo "Aborted."
    exit 0
  fi

  backup="$(prompt_yes_no "Create a backup before overwriting" "yes")"
  if [ "$backup" = "yes" ]; then
    backup_file="${CONFIG_FILE}.bak-$(date +%Y%m%d%H%M%S)"
    cp "$CONFIG_FILE" "$backup_file"
    echo "Backup created: $backup_file"
  fi
fi

network_mode="$(prompt_choice "Network mode (dhcp or static)" "dhcp")"
vm_count="$(prompt_number "How many VMs" "1")"

vm_names=()
vm_memory=()
vm_vcpu=()
vm_disk=()
vm_ips=()

for ((i=1; i<=vm_count; i++)); do
  echo ""
  vm_names+=("$(prompt_required "VM $i name" "vm-$i")")
  vm_memory+=("$(prompt_number "VM $i memory (MB)" "2048")")
  vm_vcpu+=("$(prompt_number "VM $i vCPU" "2")")
  vm_disk+=("$(prompt_number "VM $i disk (GB)" "20")")

  if [ "$network_mode" = "static" ]; then
    vm_ips+=("$(prompt_required "VM $i IP address" "")")
  fi
done

gateway_ip=""
if [ "$network_mode" = "static" ]; then
  gateway_ip="$(prompt_required "Gateway IP" "")"
fi

# --- VM Users ---
echo ""
echo "--- VM Users ---"
echo "These users will be created on all VMs with SSH password login."

user_count="$(prompt_number "How many users" "2")"
user_names=()
user_passwords=()
user_sudo=()

for ((i=1; i<=user_count; i++)); do
  echo ""
  local_name="$(prompt_required "User $i username" "")"
  local_pass="$(prompt_password "User $i password" "")"
  local_sudo="$(prompt_yes_no "User $i sudo access" "yes")"
  user_names+=("$local_name")
  user_passwords+=("$local_pass")
  user_sudo+=("$local_sudo")
done

echo ""
root_password="$(prompt_password "Root password (leave empty to disable)" "root")"

# --- SSH Keys ---
echo ""
echo "--- SSH Keys (optional) ---"
echo "SSH public keys will be added to all VM users for passwordless login."
ssh_keys=()
add_key="$(prompt_yes_no "Add SSH public keys" "no")"
if [ "$add_key" = "yes" ]; then
  while true; do
    echo ""
    echo "Enter SSH public key (paste key or path to .pub file):"
    read -r key_input
    if [ -z "$key_input" ]; then
      echo "Skipping empty input."
    elif [ -f "$key_input" ]; then
      # It's a file path - read the key from the file
      key_content="$(cat "$key_input" | head -1)"
      if [[ "$key_content" == ssh-* ]] || [[ "$key_content" == ecdsa-* ]]; then
        ssh_keys+=("$key_content")
        echo "Added key from $key_input"
      else
        echo "File does not appear to contain an SSH public key. Skipping." >&2
      fi
    elif [[ "$key_input" == ssh-* ]] || [[ "$key_input" == ecdsa-* ]]; then
      ssh_keys+=("$key_input")
      echo "Added key."
    else
      echo "Does not look like an SSH public key (should start with ssh-* or ecdsa-*). Skipping." >&2
    fi
    more="$(prompt_yes_no "Add another SSH key" "no")"
    if [ "$more" = "no" ]; then break; fi
  done
fi

libvirt_network_name="$(prompt_required "Libvirt network name" "bridged-sna-vlan")"
interface="$(prompt_required "VM interface name" "ens3")"
domain="$(prompt_required "Domain" "local")"
vm_img_path="$(prompt_required "VM image URL" "$DEBIAN_13_IMG")"

vm_names_list="$(build_string_list "${vm_names[@]}")"
vm_memory_list="$(build_number_list "${vm_memory[@]}")"
vm_vcpu_list="$(build_number_list "${vm_vcpu[@]}")"
vm_disk_list="$(build_number_list "${vm_disk[@]}")"
vm_ips_list="[]"

if [ "$network_mode" = "static" ]; then
  vm_ips_list="$(build_string_list "${vm_ips[@]}")"
fi

# Build vm_users block for tfvars
vm_users_block="["
for ((i=0; i<${#user_names[@]}; i++)); do
  if [ "$i" -gt 0 ]; then
    vm_users_block+=","
  fi
  local_sudo_bool="true"
  if [ "${user_sudo[$i]}" = "no" ]; then
    local_sudo_bool="false"
  fi
  vm_users_block+="
  { name = \"${user_names[$i]}\", password = \"${user_passwords[$i]}\", sudo = $local_sudo_bool }"
done
vm_users_block+="
]"

# Build ssh_authorized_keys list
ssh_keys_block="[]"
if [ "${#ssh_keys[@]}" -gt 0 ]; then
  ssh_keys_block="[$(printf '\n  "%s",' "${ssh_keys[@]}" | sed '$ s/,$//')
]"
fi

cat > "$CONFIG_FILE" <<EOF
vm_names = $vm_names_list
vm_ips = $vm_ips_list
gateway_ip = "$gateway_ip"
vm_memory = $vm_memory_list
vm_vcpu = $vm_vcpu_list
vm_disk = $vm_disk_list

vm_users = $vm_users_block
root_password = "$root_password"
ssh_authorized_keys = $ssh_keys_block

libvirt_network_name = "$libvirt_network_name"
network_mode = "$network_mode"
interface = "$interface"
domain = "$domain"
vm_img_path = "$vm_img_path"
EOF

echo ""
echo "Wrote $CONFIG_FILE"
