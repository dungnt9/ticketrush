<#
.SYNOPSIS
  Verify and silently install VMware Workstation Pro (free for personal use).

.DESCRIPTION
  The installer is the official Broadcom build, taken from the Internet Archive mirror of
  the VMware CDN because Broadcom's portal requires a login. It is installed ONLY if:
    - its MD5 matches the archive's published value, and
    - its Authenticode signature is valid and signed by "Broadcom Inc".
  Exit code 3010 means "done, reboot required" (the bundled VC++ runtime asks for it):
  reboot, then run this script again to finish the VMware part.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File infra\onprem\vmware\Install-Workstation.ps1
#>
[CmdletBinding()]
param(
    [string] $Installer = "$env:USERPROFILE\Downloads\vmware-installer\VMware-Workstation-Full-26H2-25993741.exe",
    [string] $ExpectedMd5 = '2d7e008a91be2e0f6f015fc550c6d84c'
)
$ErrorActionPreference = 'Stop'

$url = 'https://archive.org/download/vmwareworkstationarchive/26H2/VMware-Workstation-Full-26H2-25993741.exe'
if (-not (Test-Path $Installer)) {
    New-Item -ItemType Directory -Force -Path (Split-Path $Installer) | Out-Null
    Write-Host "Downloading $url"
    # The archive is sometimes unreachable: retry, and continue a partial file on the next run.
    & curl.exe -fL --ssl-revoke-best-effort --retry 10 --retry-all-errors --retry-delay 5 -C - -o "$Installer.part" $url
    if ($LASTEXITCODE -ne 0) {
        throw "Download failed (curl exit $LASTEXITCODE). Run this script again to continue, or download $(Split-Path $Installer -Leaf) from https://support.broadcom.com (free account) and save it as $Installer"
    }
    Move-Item "$Installer.part" $Installer
}

$md5 = (Get-FileHash $Installer -Algorithm MD5).Hash.ToLower()
if ($md5 -ne $ExpectedMd5) { throw "MD5 mismatch: $md5 (expected $ExpectedMd5). Delete the file and retry." }

$signature = Get-AuthenticodeSignature $Installer
if ($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Subject -notmatch 'CN=Broadcom Inc') {
    throw "Signature check failed: $($signature.Status) / $($signature.SignerCertificate.Subject)"
}
Write-Host "Verified: MD5 ok, signed by $($signature.SignerCertificate.Subject.Split(',')[0])"

$log = Join-Path (Split-Path $Installer) 'vmware-msi.log'
$arguments = '/s /v"/qn EULAS_AGREED=1 AUTOSOFTWAREUPDATE=0 DATACOLLECTION=0 ADDLOCAL=ALL REBOOT=ReallySuppress /l*v ""{0}"""' -f $log
$process = Start-Process -FilePath $Installer -ArgumentList $arguments -Verb RunAs -Wait -PassThru

# 26H2 registers under the 64-bit key; older versions under WOW6432Node.
$installed = Get-ItemProperty 'HKLM:\SOFTWARE\VMware, Inc.\VMware Workstation', 'HKLM:\SOFTWARE\WOW6432Node\VMware, Inc.\VMware Workstation' -ErrorAction SilentlyContinue |
    Select-Object -First 1
if ($installed) {
    Write-Host "VMware Workstation $($installed.ProductVersion) installed at $($installed.InstallPath)"
} elseif ($process.ExitCode -eq 3010) {
    Write-Host 'Prerequisites installed; Windows must restart. Reboot, then run this script again.'
} else {
    throw "Installer exit code $($process.ExitCode). See $log and $env:TEMP\vminst.log"
}
