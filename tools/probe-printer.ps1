<#
.SYNOPSIS
  Ask a USB printer what it is, over a direct two-way USB connection. Sends status/ID queries only;
  nothing is printed.
.EXAMPLE
  .\probe-printer.ps1                  # first USB printer whose path matches VID 5958 (CTP800BD)
  .\probe-printer.ps1 -Match vid_0fe6
#>
param([string] $Match = 'vid_5958', [int] $TimeoutMs = 1200)
$ErrorActionPreference = 'Stop'
Add-Type -Path (Join-Path $PSScriptRoot 'UsbPrn.cs')

$paths = [UsbPrn]::Paths()
"USB printer interfaces:"; $paths | ForEach-Object { "  $_" }
$p = $paths | Where-Object { $_ -match $Match } | Select-Object -First 1
if (-not $p) { throw "no USB printer interface matches '$Match'" }

function Show-Reply([string] $label, [byte[]] $q) {
    $r = [UsbPrn]::Query($p, $q, $TimeoutMs)
    $hex = ($r | ForEach-Object { $_.ToString('X2') }) -join ' '
    $txt = -join ($r | ForEach-Object { if ($_ -ge 32 -and $_ -lt 127) { [char]$_ } else { '.' } })
    "{0,-26} [{1}] {2} | {3}" -f $label, $r.Length, $hex, $txt
}
"`nESC/POS queries:"
Show-Reply 'DLE EOT 1 (status)'      ([byte[]](0x10, 0x04, 0x01))
Show-Reply 'GS I 66 (maker)'         ([byte[]](0x1D, 0x49, 0x42))
Show-Reply 'GS I 67 (model)'         ([byte[]](0x1D, 0x49, 0x43))
Show-Reply 'GS I 68 (firmware date)' ([byte[]](0x1D, 0x49, 0x44))
"`nTSPL queries:"
Show-Reply '~!T (model)'             ([Text.Encoding]::ASCII.GetBytes("~!T`r`n"))
Show-Reply '~!I (code page)'         ([Text.Encoding]::ASCII.GetBytes("~!I`r`n"))
