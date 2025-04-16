vm_names = ["cilium-cp", "cilium-worker"]
vm_ips=["172.27.13.210", "172.27.13.211"] # Please be sure that this IPs are free!
gateway_ip = "172.27.13.1"
vm_memory = [5120, 20480]
vm_vcpu = [10, 10]
vm_disk = [50, 50]

# No need to touch
libvirt_network_name = "bridged-sna-vlan"
interface = "ens3"
domain = "sna.i2cat.net"
vm_img_path = "https://cloud-images.ubuntu.com/jammy/current/jammy-server-cloudimg-amd64-disk-kvm.img"
