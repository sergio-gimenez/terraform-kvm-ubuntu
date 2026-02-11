terraform {
  required_providers {
    libvirt = {
      source  = "dmacvicar/libvirt"
      version = "0.7.1"
    }
    template = {
      source  = "hashicorp/template"
      version = "2.2.0"
    }
  }
}

provider "libvirt" {
  uri = "qemu:///system"
}

resource "libvirt_volume" "base_volume" {
  name   = "base-os-disk"
  pool   = "default"
  source = var.vm_img_path
  format = "qcow2"
}

resource "libvirt_cloudinit_disk" "vm_commoninit" {
  count = length(var.vm_names)
  name  = "${var.vm_names[count.index]}-commoninit.iso"
  user_data = templatefile("${path.module}/cloud_init.cfg", {
    hostname            = var.vm_names[count.index],
    fqdn                = "${var.vm_names[count.index]}.${var.domain}",
    users               = var.vm_users,
    root_password       = var.root_password,
    ssh_authorized_keys = var.ssh_authorized_keys
  })
  network_config = var.network_mode == "dhcp" ? templatefile("${path.module}/network/network_config_dhcp.cfg", {
    interface = var.interface
    }) : templatefile("${path.module}/network/network_config_static.cfg", {
    interface  = var.interface
    ip_addr    = var.vm_ips[count.index]
    gateway_ip = var.gateway_ip
  })
}

resource "libvirt_volume" "vm_volume" {
  count          = length(var.vm_names)
  name           = "${var.vm_names[count.index]}-disk.qcow2"
  pool           = "default"
  format         = "qcow2"
  base_volume_id = libvirt_volume.base_volume.id
  size           = var.vm_disk[count.index] * 1024 * 1024 * 1024
}

resource "libvirt_domain" "vm" {
  count      = length(var.vm_names)
  name       = var.vm_names[count.index]
  memory     = var.vm_memory[count.index]
  vcpu       = var.vm_vcpu[count.index]
  running    = true
  qemu_agent = true

  cpu {
    mode = "host-passthrough"
  }

  network_interface {
    network_name = var.libvirt_network_name
    addresses    = var.network_mode == "dhcp" ? null : [var.vm_ips[count.index]]
  }

  disk {
    volume_id = libvirt_volume.vm_volume[count.index].id
  }

  disk {
    file = "/var/lib/libvirt/images/${var.vm_names[count.index]}-commoninit.iso"
  }

  console {
    type        = "pty"
    target_type = "serial"
    target_port = "0"
  }

  graphics {
    type        = "spice"
    listen_type = "address"
    autoport    = true
  }

  # The libvirt provider reads back "bridge" from the domain XML even though
  # we specify "network_name". This causes a perpetual no-op diff. Ignore it.
  lifecycle {
    ignore_changes = [network_interface]
  }
}

output "vm_name_ips" {
  value = var.network_mode == "dhcp" ? [
    for name in var.vm_names : "${name} - dhcp"
    ] : [
    for idx in range(length(var.vm_names)) : "${var.vm_names[idx]} - ${var.vm_ips[idx]}"
  ]
  description = "List of VM names with their corresponding IP addresses (or dhcp if assigned dynamically)"
}
