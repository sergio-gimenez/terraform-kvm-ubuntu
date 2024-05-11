#!/bin/bash

# Automatically set DEVICE based on the hostname of the machine
DEVICE=$(hostname)

echo "Deploying the infrastructure for $DEVICE"
terraform apply -var-file="./tfvars/$DEVICE.tfvars"

echo""
echo "Congratulations, your VM(s) will be accessible soon"
echo "Note: If connectivity between VMs in different nodes is required, don't forget to manage the corresponding routes and iptables rules."
