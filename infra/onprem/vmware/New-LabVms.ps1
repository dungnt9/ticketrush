<#
.SYNOPSIS
  Create and start the kubeadm lab VMs on VMware Workstation from the Ubuntu cloud image.

.DESCRIPTION
  For every node in lab.psd1:
    1. import the Ubuntu 24.04 cloud image (OVA) with ovftool
    2. grow the disk, set CPU/RAM, NAT network, serial log
    3. render cloud-init (user, SSH key, static IP, /etc/hosts) into a "cidata" seed ISO
    4. power on headless (nogui) and wait until SSH answers
  Idempotent: a fully prepared node is only started, never rebuilt. A half-prepared one stops the script.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File infra\onprem\vmware\New-LabVms.ps1
#>
[CmdletBinding()]
param(
    [string] $ConfigPath
)

$ErrorActionPreference = 'Stop'
# Set here, not as the parameter default: PowerShell 5.1 leaves $PSScriptRoot empty there with -File.
if (-not $ConfigPath) { $ConfigPath = Join-Path $PSScriptRoot 'lab.psd1' }
Import-Module (Join-Path $PSScriptRoot 'VmwareLab.psm1') -Force

$lab = Import-PowerShellDataFile -Path $ConfigPath
foreach ($key in 'CloudImage', 'SshKey') { $lab[$key] = [Environment]::ExpandEnvironmentVariables($lab[$key]) }
$nat = Get-NatNetwork
$ovftool = Get-VmwareTool -Name 'ovftool.exe'
$vdiskmanager = Get-VmwareTool -Name 'vmware-vdiskmanager.exe'
Write-Host "NAT network: $($nat.Prefix).0/$($nat.Bits), gateway $($nat.Gateway)"

# 0. Ubuntu cloud image (~600 MB): downloaded once, checked against Ubuntu's SHA256SUMS.
if (-not (Test-Path $lab.CloudImage)) {
    New-Item -ItemType Directory -Force -Path (Split-Path $lab.CloudImage) | Out-Null
    $release = 'https://cloud-images.ubuntu.com/releases/noble/release'
    $file = Split-Path $lab.CloudImage -Leaf
    $partial = "$($lab.CloudImage).part"
    Write-Host "Downloading $release/$file"
    & curl.exe -fL --retry 5 -o $partial "$release/$file"
    if ($LASTEXITCODE -ne 0) { throw 'Download failed. Run the script again.' }
    $line = (& curl.exe -fsSL "$release/SHA256SUMS") | Where-Object { $_ -match [regex]::Escape($file) } | Select-Object -First 1
    if (-not $line) { throw "No checksum for $file in SHA256SUMS" }
    if ((Get-FileHash $partial -Algorithm SHA256).Hash -ne $line.Split(' ')[0]) { throw "Checksum mismatch: delete $partial and run again." }
    Move-Item $partial $lab.CloudImage
}

# 1. SSH key pair for the lab (private key stays in ~/.ssh, never in Git).
if (-not (Test-Path $lab.SshKey)) {
    New-Item -ItemType Directory -Force -Path (Split-Path $lab.SshKey) | Out-Null
    & ssh-keygen.exe -t ed25519 -N '""' -C 'ticketrush-lab' -f $lab.SshKey | Out-Null
}
$publicKey = (Get-Content "$($lab.SshKey).pub" -Raw).Trim()

$hostsBlock = ($lab.Nodes | ForEach-Object { "$($nat.Prefix).$($_.HostOctet) $($_.Name)" }) -join "`n      "
$templates = Join-Path $PSScriptRoot 'cloud-init'
New-Item -ItemType Directory -Force -Path $lab.VmRoot | Out-Null

foreach ($node in $lab.Nodes) {
    $vmDir = Join-Path $lab.VmRoot $node.Name
    $vmx = Join-Path $vmDir "$($node.Name).vmx"
    $ip = "$($nat.Prefix).$($node.HostOctet)"
    $prepared = Join-Path $vmDir 'prepared.ok'   # written last, so a failed run is never mistaken for a ready VM

    if ((Test-Path $vmDir) -and -not (Test-Path $prepared)) {
        throw "$vmDir exists but was not fully prepared. Check it, delete it, then run again."
    }
    if (-not (Test-Path $prepared)) {
        Write-Host "==> $($node.Name): import cloud image"
        & $ovftool --acceptAllEulas --allowExtraConfig --name="$($node.Name)" $lab.CloudImage $lab.VmRoot | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "ovftool failed for $($node.Name)" }

        Write-Host "==> $($node.Name): grow disk to $($lab.DiskGB) GB"
        $disk = Get-ChildItem -Path $vmDir -Filter '*.vmdk' | Select-Object -First 1
        & $vdiskmanager -x "$($lab.DiskGB)GB" $disk.FullName | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "Growing the disk failed for $($node.Name)" }

        Write-Host "==> $($node.Name): cloud-init seed ($ip)"
        $seedDir = Join-Path $vmDir 'seed'
        New-Item -ItemType Directory -Force -Path $seedDir | Out-Null
        $replacements = @{
            '__HOSTNAME__'       = $node.Name
            '__ADMIN_USER__'     = $lab.AdminUser
            '__SSH_PUBLIC_KEY__' = $publicKey
            '__HOSTS__'          = $hostsBlock
            '__IP__'             = $ip
            '__PREFIX__'         = "$($nat.Bits)"
            '__GATEWAY__'        = $nat.Gateway
            '__INSTANCE__'       = (Get-Date -Format 'yyyyMMddHHmmss')
        }
        foreach ($pair in @(@('user-data.yaml', 'user-data'), @('meta-data.yaml', 'meta-data'), @('network-config.yaml', 'network-config'))) {
            $text = Get-Content (Join-Path $templates $pair[0]) -Raw
            foreach ($key in $replacements.Keys) { $text = $text.Replace($key, $replacements[$key]) }
            # cloud-init wants LF line endings and no BOM.
            [System.IO.File]::WriteAllText((Join-Path $seedDir $pair[1]), $text.Replace("`r`n", "`n"), (New-Object System.Text.UTF8Encoding($false)))
        }
        New-SeedIso -SourceDir $seedDir -IsoPath (Join-Path $vmDir 'seed.iso')

        Write-Host "==> $($node.Name): hardware ($($node.Cpus) vCPU, $($node.MemoryMB) MB)"
        Set-VmxValue -VmxPath $vmx -Values @{
            'numvcpus'                 = "$($node.Cpus)"
            'memsize'                  = "$($node.MemoryMB)"
            'ethernet0.present'        = 'TRUE'
            'ethernet0.connectionType' = 'nat'
            'ethernet0.virtualDev'     = 'vmxnet3'
            'ide1:0.present'           = 'TRUE'
            # ovftool imports the CD and serial port as disconnected: without this, no cloud-init seed.
            'ide1:0.startConnected'    = 'TRUE'
            'ide1:0.deviceType'        = 'cdrom-image'
            'ide1:0.fileName'          = 'seed.iso'
            # Boot log on the host: the first place to look when a node never answers SSH.
            'serial0.present'          = 'TRUE'
            'serial0.startConnected'   = 'TRUE'
            'serial0.fileType'         = 'file'
            'serial0.fileName'         = 'serial.log'
            'tools.syncTime'           = 'TRUE'
            # Hardware clock in UTC. VMware defaults to the host's local time (UTC+7 here): the guest boots 7 h in
            # the future, NTP then steps back, and service account tokens issued in between are rejected.
            'rtc.diffFromUTC'          = '0'
        }
        # A rebuilt VM has a new host key: forget the old one, or SSH refuses to connect.
        $knownHosts = Join-Path $env:USERPROFILE '.ssh\known_hosts'
        if (Test-Path $knownHosts) { & ssh-keygen.exe -R $ip -f $knownHosts | Out-Null }
        New-Item -ItemType File -Path $prepared | Out-Null
    }

    Write-Host "==> $($node.Name): power on (headless)"
    $running = Invoke-Vmrun list
    if (-not ($running -match [regex]::Escape($vmx))) { Invoke-Vmrun start $vmx nogui | Out-Null }
}

# 2. Wait for SSH on every node: cloud-init installs packages on first boot (several minutes).
# PowerShell 5.1 turns redirected stderr of ssh.exe into a terminating error under 'Stop'.
$ErrorActionPreference = 'Continue'
foreach ($node in $lab.Nodes) {
    $ip = "$($nat.Prefix).$($node.HostOctet)"
    Write-Host -NoNewline "==> waiting for SSH on $($node.Name) ($ip) "
    $deadline = (Get-Date).AddMinutes(15)
    do {
        Start-Sleep -Seconds 10
        Write-Host -NoNewline '.'
        & ssh.exe -i $lab.SshKey -o BatchMode=yes -o ConnectTimeout=5 -o StrictHostKeyChecking=accept-new `
            "$($lab.AdminUser)@$ip" 'cloud-init status --wait >/dev/null; hostname' 2>$null | Out-Null
        $ok = ($LASTEXITCODE -eq 0)
    } until ($ok -or (Get-Date) -gt $deadline)
    if (-not $ok) { throw "$($node.Name) not reachable over SSH. Check $($lab.VmRoot)\$($node.Name)\serial.log" }
    Write-Host ' ready'
}

Write-Host "`nAll nodes up. Next: bash infra/onprem/bootstrap-cluster.sh"
