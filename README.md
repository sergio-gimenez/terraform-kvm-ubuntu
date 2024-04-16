
# UB/K8s Pilot - Infrastructure Deployment

This repository contains the necessary Terraform configurations and scripts for setting up a Kubernetes cluster on specified devices. The infrastructure is managed separately for each device, with dedicated Terraform variable files for each node.

## Project Structure

- **`cloud_init.cfg`**: Cloud initialization configurations for setting up the Kubernetes nodes.
- **`delete_infrastructure.sh`**: Script to tear down the deployed infrastructure.
- **`deploy_infrastructure.sh`**: Script to deploy the infrastructure using Terraform.
- **`main.tf`**: Main Terraform configuration file that defines the required resources for the Kubernetes cluster.
- **`network_config.cfg`**: Network configurations for the Kubernetes nodes.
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

### Setting Up the Infrastructure

1. **Configure the Device Variable**: Open `deploy_infrastructure.sh` and set the `DEVICE` variable to match the device name for which you are deploying the infrastructure. The device name should correspond to a `.tfvars` file.

   ```bash
   DEVICE="sna-nuc-9"  # Environments accepted: sna-nuc-8|sna-nuc-9|sna-nuc-10
   ```

2. **Deploy the Infrastructure**: Run the deployment script after configuring the device. This script applies Terraform configurations using the specified device settings.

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
2. To modify any other variable; Edit `variables.tf` file
3. Re-run the deployment script to apply changes.
