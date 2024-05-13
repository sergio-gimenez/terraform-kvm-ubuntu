vm_names = ["controlplane-2", "etcd-2", "worker-2"]
vm_memory = [6144, 8192, 35840]                                     # 6GB, 8GB, 35GB
vm_vcpu = [3, 3, 6]                                                 # 3 vCPUs, 3 vCPUs, 6vCPUs
vm_disk = [40, 50, 100]                                             # 40GB, 50GB, 100GB
libvirt_network_name = "k8s-nodes-network-sna-nuc-9"
vm_ips = ["192.168.132.11", "192.168.132.12", "192.168.132.13"]
gateway_ip = "192.168.132.1"
