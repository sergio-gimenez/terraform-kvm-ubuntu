variable "vm_names" {
  description = "Names of the VMs"
  type        = list(string)
}

variable "vm_memory" {
  description = "Memory allocation for the VMs, in MB"
  type        = list(number)
}

variable "vm_vcpu" {
  description = "Number of vCPUs for the VMs"
  type        = list(number)
}

variable "vm_disk" {
  description = "Disk sizes for the VMs in GB"
  type        = list(number)
}

variable "libvirt_network_name" {
  description = "Name of the libvirt network with which the VM(s) connects to the host"
  type        = string
}

variable "vm_ips" {
  description = "IP addresses for the VMs"
  type        = list(string)
}

variable "gateway_ip" {
  description = "Default gateway IP address for the VM"
  type        = string
}

variable "interface" {
  description = "Network interface for VMs"
  default     = "ens3"
}

variable "domain" {
  description = "Domain for the VMs"
  default     = "ub-pilot.i2cat.net"
}

variable "vm_img_path" {
  description = "Path to the VM disk image"
  default     = "https://cloud-images.ubuntu.com/jammy/current/jammy-server-cloudimg-amd64.img"
}
