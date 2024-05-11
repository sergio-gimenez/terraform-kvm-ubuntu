#!/bin/bash

# Automatically set DEVICE based on the hostname of the machine
DEVICE=$(hostname)

echo "Deploying the infrastructure for $DEVICE"
terraform apply -var-file="./tfvars/$DEVICE.tfvars"

