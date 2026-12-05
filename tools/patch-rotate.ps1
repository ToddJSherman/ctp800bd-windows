<#
.SYNOPSIS
  Make the CTP800BD driver rotate each page from the print dialog's Portrait/Landscape choice.

.DESCRIPTION
  The vendor render plugin CTP800BDUNI.dll (driver 1.1.1) ignores the job's orientation
  (DEVMODE dmOrientation). It rotates every page by one printer-wide "Rotate" setting stored as printer
  data "VEVORDATA". This script patches a jump into the plugin so the 90-degree part of that setting
  comes from the job's orientation; the setting's 180-degree flip is kept. See docs/reverse-engineering.md.

  Only the original, unmodified 1.1.1 plugin is accepted (SHA-256 checked). No vendor code is shipped:
  the patch is applied to the copy already installed on this PC.

.PARAMETER Install
  Back up the installed plugin, swap in the patched copy (renaming the in-use file out of the way, so open
  apps don't block it), and reset the Rotate setting to Portrait / Portrait 180. Restarts the print spooler.
.PARAMETER Restore
  Put the backed-up original plugin back. Restarts the print spooler.
.EXAMPLE
  .\patch-rotate.ps1             # build and verify a patched copy only
  .\patch-rotate.ps1 -Install    # admin
  .\patch-rotate.ps1 -Restore    # admin
#>
param(
    [switch] $Install,
    [switch] $Restore,
    [string] $Printer = 'CTP800BD',
    [string] $WorkDir = (Join-Path $env:ProgramData 'ctp800bd-windows')
)
$ErrorActionPreference = 'Stop'
$OrigSha    = '7B93F80AEB1E787248181F8C41E09144F98F93593C6B6DCD20CEEE66142F0005'
$PatchedSha = 'FFA93A1C9A9ACEB95A45E32B1822A4D9D67C7C1200DA8FECF47E5A8BA58A580E'
$Live       = Join-Path $env:SystemRoot 'System32\spool\drivers\x64\3\CTP800BDUNI.dll'
$Backup     = Join-Path $WorkDir 'CTP800BDUNI.original.dll'
$Patched    = Join-Path $WorkDir 'CTP800BDUNI.patched.dll'
New-Item -ItemType Directory -Force $WorkDir | Out-Null

function Test-Admin { ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator) }

# Swap a file the spooler or an app may have mapped: rename the live one aside, copy the new one in.
function Set-LivePlugin([string] $From, [scriptblock] $WhileStopped) {
    if (-not (Test-Admin)) { throw 'Run from an elevated PowerShell.' }
    Get-ChildItem "$Live.old-*" -ErrorAction SilentlyContinue | ForEach-Object { try { Remove-Item $_.FullName -Force -ErrorAction Stop } catch {} }
    Stop-Service Spooler -Force
    try {
        Rename-Item $Live ("CTP800BDUNI.dll.old-{0:yyyyMMddHHmmss}" -f (Get-Date))
        Copy-Item $From $Live -Force
        if ($WhileStopped) { & $WhileStopped }
    } finally { Start-Service Spooler }
}

if ($Restore) {
    if ((Get-FileHash $Backup).Hash -ne $OrigSha) { throw "No valid backup at $Backup" }
    Set-LivePlugin $Backup $null
    "restored original plugin (sha256 $((Get-FileHash $Live).Hash))"
    return
}

if (-not (Test-Path $Live)) { throw "CTP800BD driver not installed ($Live missing)" }
$liveSha = (Get-FileHash $Live).Hash
if ($liveSha -eq $PatchedSha) { "installed plugin is already patched"; return }
if ($liveSha -ne $OrigSha) { throw "Installed plugin is not the known 1.1.1 file (sha256 $liveSha); not patching an unknown version" }
Copy-Item $Live $Backup -Force

$b = [IO.File]::ReadAllBytes($Backup)
$pe = [BitConverter]::ToInt32($b, 0x3C)
$sec = $pe + 24 + [BitConverter]::ToUInt16($b, $pe + 20)          # first section header = .text
if ([Text.Encoding]::ASCII.GetString($b, $sec, 5) -ne '.text') { throw 'unexpected section layout' }
$textVA = [BitConverter]::ToUInt32($b, $sec + 12); $textRaw = [BitConverter]::ToUInt32($b, $sec + 20)
function Get-Off([uint32] $va) { [int]($va - 0x70000000 - $textVA + $textRaw) }
function Set-Bytes([int] $off, [byte[]] $data) { [Array]::Copy($data, 0, $b, $off, $data.Length) }

$site = Get-Off 0x70008E57   # in the per-page render routine, right after VEVORDATA is loaded
$cave = Get-Off 0x7000EA30   # unused slack at the end of .text
$stub = [byte[]](
    0x48,0x8B,0x84,0x24,0xA0,0x02,0x00,0x00,   # EA30 mov rax,[rsp+2A0h]       ; PDEVOBJ
    0x48,0x8B,0x40,0x28,                       # EA38 mov rax,[rax+28h]        ; pdevobj->pPublicDM
    0x48,0x85,0xC0,                            # EA3C test rax,rax
    0x74,0x21,                                 # EA3F jz EA62
    0x0F,0xB7,0x40,0x4C,                       # EA41 movzx eax,word [rax+4Ch] ; dmOrientation
    0x48,0x8B,0x0D,0xB4,0x15,0x00,0x00,        # EA45 mov rcx,[70010000h]      ; VEVORDATA buffer
    0x48,0x85,0xC9,                            # EA4C test rcx,rcx
    0x74,0x11,                                 # EA4F jz EA62
    0x8B,0x51,0x14,                            # EA51 mov edx,[rcx+14h]        ; Rotate
    0x83,0xE2,0x01,                            # EA54 and edx,1                ; keep the 180 flip bit
    0x83,0xF8,0x02,                            # EA57 cmp eax,2                ; DMORIENT_LANDSCAPE
    0x75,0x03,                                 # EA5A jne EA5F
    0x83,0xCA,0x02,                            # EA5C or edx,2                 ; set the 90-degree bit
    0x89,0x51,0x14,                            # EA5F mov [rcx+14h],edx
    0x48,0x8B,0x84,0x24,0xA8,0x02,0x00,0x00,   # EA62 mov rax,[rsp+2A8h]       ; displaced instruction
    0x0F,0xB7,0x80,0x12,0x01,0x00,0x00,        # EA6A movzx eax,word [rax+112h]; displaced instruction
    0xE9,0xF0,0xA3,0xFF,0xFF                   # EA71 jmp 70008E66
)
Set-Bytes $cave $stub
Set-Bytes $site ([byte[]](0xE9,0xD4,0x5B,0x00,0x00, 0x90,0x90,0x90,0x90,0x90,0x90,0x90,0x90,0x90,0x90))
Set-Bytes ($sec + 8) ([BitConverter]::GetBytes([uint32](0xEA30 + $stub.Length - $textVA)))   # map the stub
[IO.File]::WriteAllBytes($Patched, $b)
if ((Get-FileHash $Patched).Hash -ne $PatchedSha) { Remove-Item $Patched; throw 'patched output hash mismatch' }
"patched copy verified: $Patched"
if (-not $Install) { return }

$key = "HKLM:\SYSTEM\CurrentControlSet\Control\Print\Printers\$Printer\PrinterDriverData"
Set-LivePlugin $Patched {
    # Rotate now only means "flip 180"; drop its landscape bit so Printing Preferences doesn't mislead.
    $v = (Get-ItemProperty $key -ErrorAction SilentlyContinue).VEVORDATA
    if ($v -and $v.Length -eq 80) {
        [BitConverter]::GetBytes([int]([BitConverter]::ToInt32($v, 20) -band 1)).CopyTo($v, 20)
        Set-ItemProperty $key -Name VEVORDATA -Value ([byte[]]$v) -Type Binary
    }
}
"installed patched plugin; original backed up to $Backup"
"apps that already had the driver loaded (e.g. an open Photos window) need restarting"
