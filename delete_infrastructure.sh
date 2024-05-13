#!/bin/bash

# Automatically set DEVICE based on the hostname of the machine
DEVICE=$(hostname)

echo "Deleting the infrastructure for $DEVICE"
terraform destroy -var-file="./tfvars/$DEVICE.tfvars"

#echo " "
#echo "Deleting the libvirt network"
#./network/delete_libvirt_network.sh

