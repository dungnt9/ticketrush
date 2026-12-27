<#
.SYNOPSIS
  Shut the lab VMs down cleanly (workers first). Start them again with New-LabVms.ps1.
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File infra\onprem\vmware\Stop-LabVms.ps1
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'VmwareLab.psm1') -Force
$lab = Import-PowerShellDataFile -Path (Join-Path $PSScriptRoot 'lab.psd1')

$nodes = @($lab.Nodes)
[array]::Reverse($nodes)
foreach ($node in $nodes) {
    $vmx = Join-Path $lab.VmRoot "$($node.Name)\$($node.Name).vmx"
    if (-not ((Invoke-Vmrun list) -match [regex]::Escape($vmx))) { continue }
    Write-Host "==> $($node.Name): shut down"
    Invoke-Vmrun stop $vmx soft | Out-Null
}
Invoke-Vmrun list
