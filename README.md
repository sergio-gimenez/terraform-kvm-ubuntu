# Infrastructure-as-a-Code: Ubuntu VMs (Terraform, KVM)

This repository contains the necessary Terraform configurations and scripts for setting up VMs. The infrastructure is managed separately for each device, with dedicated Terraform variable files for each node. This repository reflects the Terraform and KVM-related setup.

## Project Structure

- **`cloud_init.cfg`**: Cloud initialization configurations for setting up the VMs.
- **`delete_infrastructure.sh`**: Script to tear down the deployed infrastructure.
- **`deploy_infrastructure.sh`**: Script to deploy the infrastructure using Terraform.
- **`main.tf`**: Main Terraform configuration file that defines the required resources for the VMs.
- **`network_config.cfg`**: Network configurations for the VMs.
- **`README.md`**: This file, providing project documentation and instructions.
- **`*.tfvars`**: Terraform variable files named per device (e.g., `sna-nuc-9.tfvars`) containing device-specific configurations.
- **`variables.tf`**: Terraform variable definitions.

## Prerequisites

Before you begin, ensure you have the following installed on your system:
- **Linux System**: A Linux computer (VM or physical) with the required KVM/libvirt components installed ([kvmhost setup guide](https://linuxhint.com/install-kvm-ubuntu-22-04/)).
- **Terraform**: Install Terraform (v1.3.7) from [HashiCorp's official site](https://developer.hashicorp.com/terraform/cli/install/apt).

Additionally, configure `libvirt` on your system to allow Terraform to manage virtual machines without security restrictions:

```bash
sudo sed -i '/^#*security_driver/c\security_driver = "none"' /etc/libvirt/qemu.conf
sudo systemctl restart libvirtd
sudo systemctl status libvirtd
```

## Usage

### Configure the VMs flavours

Before deploying the infrastructure, you must define the desired hardware specifications (flavours) of each VM in the `tfvars/config.tfvars` file. This includes:

- `vm_names`: List of VM instance names.
- `vm_memory`: Memory (in MB) for each VM. For example, `6144` means 6 GB.
- `vm_vcpu`: Number of virtual CPUs assigned to each VM.
- `vm_disk`: Disk size (in GB) for each VM.

Example configuration:
```hcl
vm_names  = ["kubecp-1", "kubecp-2", "kubecp-3", "kubeworker-1", "kubeworker-2"]
vm_memory = [6144, 6144, 6144, 8192, 8192] # 6144 = 6 GB. 8192 = 8 GB
vm_vcpu   = [3, 3, 3, 4, 4]
vm_disk   = [40, 40, 40, 100, 100]
```

### Download Dependencies
```bash
./download_dependencies.sh
```

### Setting Up the Infrastructure

Now that the flavours have been specified, we are ready to provision the infrastructure with Terraform:

```bash
./deploy_infrastructure.sh
```

### Cleaning Up the Infrastructure

To destroy the infrastructure that has been deployed, run the following script:

```bash
./delete_infrastructure.sh
```

### Modifying Configurations

To change configurations for any specific device:
1. To modify hostnames or IPs; Edit the corresponding `*.tfvars` file.
2. To modify any other variable; Edit `variables.tf` file.
3. Re-run the deployment script to apply changes.
