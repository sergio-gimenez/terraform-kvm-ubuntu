#!/bin/bash

# The DEVICE variable is expected to be set before running the script.

# Uncomment the next line and set the DEVICE appropriately when running the script.
# DEVICE="sna-nuc-8"  # Example: sna-nuc-8, sna-nuc-9, sna-nuc-10

# Check if the DEVICE variable is set and not empty
if [ -z "$DEVICE" ]; then
    echo "Error: DEVICE variable is not set. Please specify a device name within the script."
    echo "Uncomment the DEVICE line in the script and set it to a valid device name, e.g., DEVICE=\"sna-nuc-9\""
    exit 1
fi

echo "Destroying the infrastructure for $DEVICE"
terraform destroy -var-file="./tfvars/$DEVICE.tfvars"
