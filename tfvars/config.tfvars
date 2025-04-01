vm_names = ["kubecp-1", "kubecp-2", "kubecp-3", "kubeworker-1", "kubeworker-2"]
vm_memory = [6144, 6144, 6144, 8192, 8192] # 6144 = 6 GB. 8192 = 8GB
vm_vcpu = [3, 3, 3, 4, 4]
vm_disk = [40, 40, 40, 100, 100]

# No need to touch
libvirt_network_name = "bridged-sna-vlan"
interface = "ens3"
domain = "sna.i2cat.net"
vm_img_path = "https://cloud-images.ubuntu.com/oracular/current/oracular-server-cloudimg-amd64.img"
