terraform {
  required_providers {
    libvirt = {
      source = "dmacvicar/libvirt"
      version = "0.7.1"
    }
    template = {
      source = "hashicorp/template"
      version = "2.2.0"
    }
  }
}

provider "libvirt" {
  uri = "qemu:///system"    
}

resource "libvirt_volume" "base_volume" {
  name   = "base-jammy-disk"
  pool   = "default"
  source = var.vm_img_path
  format = "qcow2"
}

resource "libvirt_cloudinit_disk" "vm_commoninit" {
  count = length(var.vm_names)
  name  = "${var.vm_names[count.index]}-commoninit.iso"
  user_data = templatefile("${path.module}/cloud_init.cfg", {
    hostname = var.vm_names[count.index],
    fqdn = "${var.vm_names[count.index]}.${var.domain}"
  })
  network_config = templatefile("${path.module}/network_config_static.cfg", {
    interface = var.interface,
    ip_addr   = var.vm_ips[count.index]
  })
}

resource "libvirt_volume" "vm_volume" {
  count  = length(var.vm_names)
  name   = "${var.vm_names[count.index]}-disk.qcow2"
  pool   = "default"
  format = "qcow2"
  base_volume_id = libvirt_volume.base_volume.id
  size   = var.vm_disk[count.index] * 1024 * 1024 * 1024
}

resource "libvirt_domain" "vm" {
  count  = length(var.vm_names)
  name   = var.vm_names[count.index]
  memory = var.vm_memory[count.index]
  vcpu   = var.vm_vcpu[count.index]

  network_interface {
    network_name= var.libvirt_network_name
    addresses 	= [var.vm_ips[count.index]]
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
}

output "vm_name_ips" {
  value = [for idx in range(length(var.vm_names)): 
           "${var.vm_names[idx]} - ${var.vm_ips[idx]}"]
  description = "List of VM names with their corresponding IP addresses"
}

output "notification" {
  value = "Congratulations, your VM(s) will be accessible soon.
           Note: If connectivity between VMs in different nodes is required, don't forget to add the corresponding routes and iptables rules."
}

