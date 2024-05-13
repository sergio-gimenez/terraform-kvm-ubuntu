vm_names = ["controlplane-1", "etcd-1", "worker-1"]
vm_memory = [6144, 8192, 35840]                                     # 6GB, 8GB, 35GB
vm_vcpu = [3, 3, 6]                                                 # 3 vCPUs, 3 vCPUs, 6vCPUs
vm_disk = [40, 50, 100]                                             # 40GB, 50GB, 100GB
libvirt_network_name = "k8s-nodes-network-sna-nuc-8"
vm_ips = ["192.168.131.11", "192.168.131.12", "192.168.131.13"]
gateway_ip = "192.168.131.1"
