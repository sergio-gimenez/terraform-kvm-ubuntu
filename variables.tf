variable "vm_names" {
  description = "Names of the VMs"
  type        = list(string)
}

variable "vm_ips" {
  description = "IP addresses for the VMs"
  type        = list(string)
  default     = []
}

variable "gateway_ip" {
  description = "Default gateway IP address for the VM"
  type        = string
  default     = ""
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

variable "network_mode" {
  description = "Network mode for VMs: dhcp or static"
  type        = string
  default     = "static"
  validation {
    condition     = contains(["dhcp", "static"], var.network_mode)
    error_message = "network_mode must be either dhcp or static."
  }
}

variable "interface" {
  description = "Network interface for VMs"
  type        = string
}

variable "domain" {
  description = "Domain for the VMs"
  type        = string
}

variable "vm_img_path" {
  description = "Path to the VM disk image"
  type        = string
}

variable "vm_users" {
  description = "List of users to create on all VMs"
  type = list(object({
    name     = string
    password = string
    sudo     = bool
  }))
  default = [
    { name = "apino", password = "i2cati2cat", sudo = true },
    { name = "i2operator", password = "i2cati2cat", sudo = true }
  ]
}

variable "root_password" {
  description = "Root password for VMs (set to empty string to disable root password login)"
  type        = string
  default     = "root"
}

variable "ssh_authorized_keys" {
  description = "List of SSH public keys to add to all VM users (leave empty for password-only access)"
  type        = list(string)
  default     = []
}
