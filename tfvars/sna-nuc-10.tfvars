vm_names = ["controlplane-3", "etcd-3", "worker-3"]
vm_memory = [6144, 8192, 35840]                                     # 6GB, 8GB, 35GB
vm_vcpu = [3, 3, 6]                                                 # 3 vCPUs, 3 vCPUs, 6vCPUs
vm_disk = [40, 50, 100]                                             # 40GB, 50GB, 100GB
libvirt_network_name = "k8s-nodes-network-sna-nuc-10"
vm_ips = ["192.168.133.11", "192.168.133.12", "192.168.133.13"]
gateway_ip = "192.168.133.1"
