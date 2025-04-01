#!/bin/bash

# Note: is it recommended to automate the execution of this script after every reboot
# e.g: with a cronjob
# @reboot sudo /home/apino/ub-k8s-pilot-infrastructure-automation/network/delete_reject_iptables_for_libvirt.sh

# Function to delete rules by searching for specific reject messages
delete_iptables_rule() {
    local chain=$1
    local match_text=$2

    # Get line numbers in reverse order to avoid shifting indices after each deletion
    local line_numbers=$(iptables -L $chain --line-numbers -n | grep 'REJECT' | grep "$match_text" | awk '{print $1}' | tac)

    # If line numbers exist, delete the rules
    if [ ! -z "$line_numbers" ]; then
        for line in $line_numbers; do
            iptables -D $chain $line
        done
    fi
}

# Function to delete specific lines from a chain in the nat table
delete_nat_iptables_rule() {
    local chain=$1
    shift
    local lines=("$@")

    for line in "${lines[@]}"; do
        iptables -t nat -D $chain $line
    done
}

# Function to determine the octet based on the hostname
determine_octet() {
    local hostname=$(hostname)
    case $hostname in
        "sna-nuc-8")
            echo "131"
            ;;
        "sna-nuc-9")
            echo "132"
            ;;
        "sna-nuc-10")
            echo "133"
            ;;
        *)
            echo "Unknown hostname: $hostname" >&2
            exit 1
            ;;
    esac
}

# Delete rules related to icmp-port-unreachable in both LIBVIRT_FWI and LIBVIRT_FWO chains
delete_iptables_rule "LIBVIRT_FWI" "icmp-port-unreachable"
delete_iptables_rule "LIBVIRT_FWO" "icmp-port-unreachable"

# Delete specific rules in the LIBVIRT_PRT chain in the nat table
delete_nat_iptables_rule "LIBVIRT_PRT" 5 4 3

# Determine the octet based on the hostname
OCTET=$(determine_octet)

# Add the new MASQUERADE rule to the POSTROUTING chain in the nat table
if [ ! -z "$OCTET" ]; then
    sudo iptables -t nat -A POSTROUTING -s 192.168.$OCTET.0/24 ! -d 192.168.0.0/16 -j MASQUERADE
    echo "MASQUERADE rule added for 192.168.$OCTET.0/24"
else
    echo "Failed to determine the octet. No rule added."
fi

echo "Default rules have been deleted from LIBVIRT_FWI, LIBVIRT_FWO, and LIBVIRT_PRT."
