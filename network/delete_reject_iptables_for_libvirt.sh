#!/bin/bash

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

# Delete rules related to icmp-port-unreachable in both LIBVIRT_FWI and LIBVIRT_FWO chains
delete_iptables_rule "LIBVIRT_FWI" "icmp-port-unreachable"
delete_iptables_rule "LIBVIRT_FWO" "icmp-port-unreachable"

echo "Specified rules have been deleted from LIBVIRT_FWI and LIBVIRT_FWO."
