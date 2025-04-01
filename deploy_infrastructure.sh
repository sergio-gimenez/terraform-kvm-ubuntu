#!/bin/bash

echo "Creating the libvirt network in case it is missing"
./network/create_libvirt_network.sh

echo ""
virsh net-list

echo "Deploying the infrastructure specified in /tfvars/config.tfvars"
terraform apply -var-file="./tfvars/config.tfvars"

echo ""
virsh list

echo ""
echo "So far so good, your VM(s) will be accessible soon"
