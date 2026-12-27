# Helpers for the VMware Workstation lab. Windows PowerShell 5.1 compatible.
# Used by New-LabVms.ps1 and Stop-LabVms.ps1; nothing here changes a VM by itself.

Set-StrictMode -Version Latest

function Get-VmwareTool {
    <# Full path of a VMware Workstation tool (vmrun.exe, ovftool.exe, vmware-vdiskmanager.exe). #>
    param([Parameter(Mandatory)] [string] $Name)

    $keys = @(
        'HKLM:\SOFTWARE\WOW6432Node\VMware, Inc.\VMware Workstation',
        'HKLM:\SOFTWARE\VMware, Inc.\VMware Workstation'
    )
    foreach ($key in $keys) {
        # Under StrictMode, reading .InstallPath of a missing key throws: test the key first.
        if (-not (Test-Path $key)) { continue }
        $install = (Get-ItemProperty -Path $key | Select-Object -Property InstallPath).InstallPath
        if (-not $install) { continue }
        foreach ($candidate in @((Join-Path $install $Name), (Join-Path $install "OVFTool\$Name"))) {
            if (Test-Path $candidate) { return $candidate }
        }
    }
    throw "VMware tool '$Name' not found. Is VMware Workstation installed?"
}

function Get-NatNetwork {
    <# Subnet of the VMware NAT network (vmnet8): picked at install time, so read it, never assume. #>
    $conf = Join-Path $env:ProgramData 'VMware\vmnetnat.conf'
    if (-not (Test-Path $conf)) { throw "Missing ${conf}: VMware NAT service not configured." }

    # Workstation 26H2 writes "ip = 192.168.77.2/24" (prefix length on the same line).
    $match = Select-String -Path $conf -Pattern '^\s*ip\s*=\s*([0-9.]+)/(\d+)' | Select-Object -First 1
    if (-not $match) { throw "No 'ip = <address>/<bits>' line in $conf" }
    $gateway = $match.Matches[0].Groups[1].Value
    $bits = $match.Matches[0].Groups[2].Value
    if ($bits -ne '24') { throw "Expected a /24 NAT network, found /$bits" }

    $octets = $gateway.Split('.')
    [pscustomobject]@{
        Prefix  = "$($octets[0]).$($octets[1]).$($octets[2])"   # e.g. 192.168.153
        Gateway = $gateway                                       # VMware NAT device, usually .2
        Bits    = 24
    }
}

$isoWriterSource = @'
using System.IO;
using System.Runtime.InteropServices.ComTypes;

public static class LabIsoWriter
{
    // Copies the IMAPI2 result stream (a COM IStream) into a file.
    public static void Write(string path, object comStream, int blockSize, int totalBlocks)
    {
        IStream stream = (IStream)comStream;
        byte[] buffer = new byte[blockSize];
        using (FileStream file = File.Create(path))
        {
            for (int i = 0; i < totalBlocks; i++)
            {
                stream.Read(buffer, blockSize, System.IntPtr.Zero);
                file.Write(buffer, 0, blockSize);
            }
        }
    }
}
'@

function New-SeedIso {
    <# cloud-init NoCloud seed: an ISO labelled "cidata" holding user-data, meta-data, network-config.
       Built with IMAPI2, which ships with Windows: no Docker or extra tools needed. #>
    param(
        [Parameter(Mandatory)] [string] $SourceDir,
        [Parameter(Mandatory)] [string] $IsoPath
    )
    if (-not ('LabIsoWriter' -as [type])) { Add-Type -TypeDefinition $isoWriterSource }

    $image = New-Object -ComObject IMAPI2FS.MsftFileSystemImage
    $image.FileSystemsToCreate = 3          # ISO9660 + Joliet: Joliet keeps names like "user-data"
    $image.VolumeName = 'cidata'            # the label cloud-init looks for
    $image.Root.AddTree($SourceDir, $false)
    $result = $image.CreateResultImage()
    [LabIsoWriter]::Write($IsoPath, $result.ImageStream, $result.BlockSize, $result.TotalBlocks)
}

function Set-VmxValue {
    <# Set (or add) key = "value" lines in a .vmx file. VMware must not be running the VM. #>
    param(
        [Parameter(Mandatory)] [string] $VmxPath,
        [Parameter(Mandatory)] [hashtable] $Values
    )
    $lines = [System.Collections.Generic.List[string]](Get-Content -Path $VmxPath)
    foreach ($key in $Values.Keys) {
        $pattern = '^\s*' + [regex]::Escape($key) + '\s*='
        $newLine = '{0} = "{1}"' -f $key, $Values[$key]
        $index = $lines.FindIndex([Predicate[string]] { param($l) $l -match $pattern })
        if ($index -ge 0) { $lines[$index] = $newLine } else { $lines.Add($newLine) }
    }
    # .vmx files are plain ASCII/UTF-8 without BOM; a BOM makes VMware reject the file.
    [System.IO.File]::WriteAllLines($VmxPath, $lines, (New-Object System.Text.UTF8Encoding($false)))
}

function Invoke-Vmrun {
    <# vmrun with the Workstation host type; throws when vmrun reports an error. #>
    param([Parameter(Mandatory, ValueFromRemainingArguments)] [string[]] $Arguments)
    $vmrun = Get-VmwareTool -Name 'vmrun.exe'
    $output = & $vmrun -T ws @Arguments 2>&1
    if ($LASTEXITCODE -ne 0) { throw "vmrun $($Arguments -join ' ') failed: $output" }
    $output
}

Export-ModuleMember -Function Get-VmwareTool, Get-NatNetwork, New-SeedIso, Set-VmxValue, Invoke-Vmrun
