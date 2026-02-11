# Infrastructure-as-Code: KVM Virtual Machines (Terraform + libvirt)

Provision KVM/libvirt virtual machines on any Debian-based Linux host using Terraform. Supports DHCP (bridged LAN) and static IP networking.

## Quick Start

```bash
# 1. Install dependencies (one-time, requires sudo)
./download_dependencies.sh

# 2. Deploy everything (bridge, network, pool, VMs - fully automated)
./deploy_infrastructure.sh
```

That's it. The deploy script handles everything: libvirt group membership, bridge creation (auto-detects your NIC and networking backend), libvirt network/pool setup, and `terraform apply`.

### Optional: customize before deploying

```bash
# Copy the example config and edit it
cp tfvars/config.tfvars.example tfvars/config.tfvars
vim tfvars/config.tfvars

# Or use the interactive config wizard
./setup_wizard.sh
```

### Tearing down

```bash
./delete_infrastructure.sh
```

## How It Works

`deploy_infrastructure.sh` is the single entry point. It runs these steps, all idempotent:

1. **Libvirt group** - adds your user to `libvirt` and re-execs under the new group (no logout needed)
2. **Stale config cleanup** - removes orphan netplan files from previous attempts
3. **Host bridge** - creates `tf-bridge` by auto-detecting your active ethernet NIC and networking backend (NetworkManager, netplan, or systemd-networkd)
4. **Libvirt network** - defines/starts `bridged-sna-vlan` (bridge mode)
5. **Storage pool** - defines/starts/autostarts the `default` pool
6. **Terraform apply** - provisions VMs (auto-approved; use `--confirm` to prompt)
7. **IP detection** - waits for DHCP and prints VM IPs + SSH instructions

## Project Structure

```
.
├── main.tf                          # Terraform resources (volumes, cloud-init, VMs)
├── variables.tf                     # Variable declarations
├── cloud_init.cfg                   # Cloud-init user-data template
├── tfvars/
│   └── config.tfvars.example        # Example config (copy to config.tfvars)
├── network/
│   ├── network_config_dhcp.cfg      # Cloud-init netplan (DHCP mode)
│   ├── network_config_static.cfg    # Cloud-init netplan (static mode)
│   ├── create_libvirt_network.sh    # Define/start libvirt bridged network (generates XML dynamically)
│   └── delete_libvirt_network.sh    # Remove the libvirt network
├── download_dependencies.sh         # Install packages + terraform init
├── setup_wizard.sh                  # Interactive config generator
├── setup_bridge.sh                  # Create host bridge (auto-detects backend)
├── deploy_infrastructure.sh         # Single entry point: everything automated
├── delete_infrastructure.sh         # terraform destroy
└── README.md
```

## Prerequisites

- A Debian-based Linux host (Debian 12/13, Ubuntu 22.04/24.04, etc.)
- A physical ethernet NIC for bridged networking
- sudo access (for first-time setup)

Run `./download_dependencies.sh` to install everything else automatically:
- libvirt, qemu-kvm, genisoimage, curl, gnupg, virtinst
- Adds your user to the `libvirt` group
- Sets `security_driver = "none"` in `/etc/libvirt/qemu.conf`
- Installs Terraform from the HashiCorp APT repo
- Runs `terraform init`

## VM Configuration

Edit `tfvars/config.tfvars` or run `./setup_wizard.sh` to generate it interactively.

| Variable | Description | Example |
|---|---|---|
| `vm_names` | List of VM names | `["vm-1", "vm-2"]` |
| `vm_memory` | Memory in MB per VM | `[2048, 4096]` |
| `vm_vcpu` | vCPU count per VM | `[2, 4]` |
| `vm_disk` | Disk size in GB per VM | `[20, 40]` |
| `network_mode` | `"dhcp"` or `"static"` | `"dhcp"` |
| `vm_ips` | Static IPs (only if static) | `["10.0.0.10"]` |
| `gateway_ip` | Gateway (only if static) | `"10.0.0.1"` |
| `vm_img_path` | Cloud image URL or path | See default |
| `libvirt_network_name` | Libvirt network name | `"bridged-sna-vlan"` |
| `interface` | Guest NIC name | `"ens3"` |
| `domain` | DNS domain for VMs | `"local"` |

### Networking modes

#### DHCP (recommended for bridged LAN)

VMs get IPs from your LAN router, just like physical hosts.

```hcl
network_mode = "dhcp"
vm_ips = []
gateway_ip = ""
```

#### Static IPs

Fixed IPs assigned via cloud-init.

```hcl
network_mode = "static"
vm_ips = ["172.27.13.210", "172.27.13.211"]
gateway_ip = "172.27.13.1"
```

## Bridge Details

The deploy script calls `setup_bridge.sh --auto` automatically. The bridge script supports three networking backends and picks the right one:

| Backend | Detected when | Typical distro |
|---|---|---|
| **NetworkManager** (nmcli) | NM service is active | Debian desktop, Ubuntu desktop |
| **netplan** | `netplan` command exists | Ubuntu server >= 18.04 |
| **systemd-networkd** | networkd is enabled | Minimal Debian server |

You can also run the bridge script standalone:

```bash
./setup_bridge.sh                          # Interactive (prompts for NIC)
./setup_bridge.sh --auto                   # Auto-detect active NIC
./setup_bridge.sh --iface eth0             # Specific NIC
./setup_bridge.sh --iface eth0 --mac aa:bb:cc:dd:ee:ff
```

## Supported OS Images

Set `vm_img_path` in `config.tfvars`:

```hcl
# Debian 13 (Trixie) - default
vm_img_path = "https://cloud.debian.org/images/cloud/trixie/daily/latest/debian-13-generic-amd64-daily.qcow2"

# Debian 12 (Bookworm)
# vm_img_path = "https://cloud.debian.org/images/cloud/bookworm/latest/debian-12-generic-amd64.qcow2"

# Ubuntu 24.04 (Noble)
# vm_img_path = "https://cloud-images.ubuntu.com/noble/current/noble-server-cloudimg-amd64.img"

# Ubuntu 22.04 (Jammy)
# vm_img_path = "https://cloud-images.ubuntu.com/jammy/current/jammy-server-cloudimg-amd64.img"
```

## Script Reference

| Script | Purpose | Needs sudo | Idempotent |
|---|---|---|---|
| `download_dependencies.sh` | Install all packages + terraform init | Yes | Yes |
| `deploy_infrastructure.sh` | Full automated deploy (bridge + VMs) | Yes (first run) | Yes |
| `delete_infrastructure.sh` | Destroy VMs | No | Yes |
| `setup_wizard.sh` | Generate config interactively | No | Yes |
| `setup_bridge.sh` | Create host bridge | Yes | Yes |
| `network/create_libvirt_network.sh` | Create libvirt network | No* | Yes |
| `network/delete_libvirt_network.sh` | Remove libvirt network | No* | Yes |

*Requires `libvirt` group membership.

## Idempotency

Every script is safe to re-run. They check current state before acting and skip steps that are already done. Re-running `./deploy_infrastructure.sh` on a fully deployed system is a no-op.
