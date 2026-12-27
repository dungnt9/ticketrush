# Lab definition: the only file to edit. Read by New-LabVms.ps1 and Stop-LabVms.ps1.
# Host: 16 GB RAM, 4 logical CPUs. Stop Docker Desktop (kind, Jenkins) while the VMs run.
@{
    VmRoot     = 'D:\VMs\ticketrush-lab'          # ~3 x 25 GB thin disks (only used space is allocated)
    # Data files cannot use $env: variables; New-LabVms.ps1 expands %USERPROFILE%.
    CloudImage = '%USERPROFILE%\Downloads\ubuntu-cloud\ubuntu-24.04-server-cloudimg-amd64.ova'
    SshKey     = '%USERPROFILE%\.ssh\ticketrush_lab_ed25519'
    AdminUser  = 'ops'
    DiskGB     = 25
    # Last octet on the VMware NAT network (vmnet8). .10-.32 belong to the ClinicUp lab, so TicketRush uses .41-.43. Its subnet is chosen when VMware is installed
    # and read at runtime. .1 = host adapter, .2 = NAT gateway, .128-.254 = DHCP: stay below.
    Nodes = @(
        @{ Name = 'k8s-master';  HostOctet = 41; Cpus = 2; MemoryMB = 2560 }
        @{ Name = 'k8s-worker1'; HostOctet = 42; Cpus = 1; MemoryMB = 1792 }
        @{ Name = 'k8s-worker2'; HostOctet = 43; Cpus = 1; MemoryMB = 1792 }
    )
}
