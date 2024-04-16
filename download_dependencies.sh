#!/bin/bash

echo "Downloading genisoimage"
sudo apt-get update
sudo apt-get install genisoimage -y

echo "Downloading terraform dependencies"
terraform init
