variable "vm_names" {
  description = "Names of the VMs"
  default     = ["controlplane-1", "etcd-1", "worker-1"]
}

variable "vm_ips" {
  description = "IP addresses for the VMs"
  default     = ["192.168.122.111", "192.168.122.121", "192.168.122.131"]
}

variable "vm_memory" {
  description = "Memory allocation for the VMs, in MB"
  default     = [6144, 8192, 35840] # 6GB, 8GB, 35GB
}

variable "vm_vcpu" {
  description = "Number of vCPUs for the VMs"
  default     = [2, 4, 7] # 2 vCPUs, 4 vCPUs, approx 6.5 rounded to 7
}

variable "vm_img_path" {
  description = "Path to the VM disk image"
  default     = "/var/lib/libvirt/images/ubuntu-22.04.4-live-server-amd64.iso"
}

variable "interface" {
  description = "Network interface for VMs"
  default     = "ens3"
}

variable "domain" {
  description = "Domain for the VMs"
  default     = "i2cat.ub-pilot"
}