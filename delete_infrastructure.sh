#!/bin/bash

echo "Deleting the infrastructure specified in /tfvars/config.tfvars"
terraform destroy -var-file="./tfvars/config.tfvars"

#echo " "
#echo "Deleting the libvirt network"
#./network/delete_libvirt_network.sh
