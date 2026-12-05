<#
.SYNOPSIS
  Add "3x5 Label" and "4x6 Label" paper sizes to Windows and make one the printer's default.
.DESCRIPTION
  The CTP800BD driver supports custom sizes, so any Windows form that fits (max ~110 mm wide) shows up
  in every app's print dialog. Forms are machine-wide; re-running updates them in place.
.EXAMPLE
  .\add-label-forms.ps1                       # adds both, default 3x5
  .\add-label-forms.ps1 -Default '4x6 Label'
#>
#Requires -RunAsAdministrator
param(
    [string] $Printer = 'CTP800BD',
    [ValidateSet('3x5 Label', '4x6 Label', 'none')] [string] $Default = '3x5 Label'
)
$ErrorActionPreference = 'Stop'
Add-Type -Path (Join-Path $PSScriptRoot 'Forms.cs')

$forms = [ordered]@{ '3x5 Label' = @(76200, 127000); '4x6 Label' = @(101600, 152400) }   # micrometres
foreach ($name in $forms.Keys) { "{0}: {1}" -f $name, [Forms]::Add($Printer, $name, $forms[$name][0], $forms[$name][1]) }
if ($Default -eq 'none') { return }

# Find the driver's option name for the form, then write it into the queue's default print ticket.
Add-Type -AssemblyName ReachFramework, System.Printing
$q = (New-Object System.Printing.LocalPrintServer).GetPrintQueue($Printer)
$caps = [xml](New-Object IO.StreamReader($q.GetPrintCapabilitiesAsXml())).ReadToEnd()
$ns = New-Object Xml.XmlNamespaceManager $caps.NameTable
$ns.AddNamespace('psf', 'http://schemas.microsoft.com/windows/2003/08/printing/printschemaframework')
$opt = $caps.SelectNodes("//psf:Feature[@name='psk:PageMediaSize']/psf:Option", $ns) |
    Where-Object { ($_.Property | Where-Object name -eq 'psk:DisplayName').Value.'#text' -eq $Default } | Select-Object -First 1
if (-not $opt) { throw "'$Default' is not offered by '$Printer' (driver may not support custom sizes)" }

$ticket = [xml](Get-PrintConfiguration -PrinterName $Printer).PrintTicketXML
$tns = New-Object Xml.XmlNamespaceManager $ticket.NameTable
$tns.AddNamespace('psf', 'http://schemas.microsoft.com/windows/2003/08/printing/printschemaframework')
$cur = $ticket.SelectSingleNode("//psf:Feature[@name='psk:PageMediaSize']/psf:Option", $tns)
$prefix = $opt.name.Split(':')[0]
# The private namespace URI ends in a Windows build number that can differ between the two documents.
$stem = { param($u) $u -replace '/[\d.]+/?$', '' }
if ((& $stem $ticket.DocumentElement.GetNamespaceOfPrefix($prefix)) -ne (& $stem $caps.DocumentElement.GetNamespaceOfPrefix($prefix))) {
    throw "namespace prefix '$prefix' means different drivers in capabilities and ticket"
}
$cur.SetAttribute('name', $opt.name)
foreach ($sp in @($cur.SelectNodes('psf:ScoredProperty', $tns))) {
    $v = $sp.SelectSingleNode('psf:Value', $tns)
    if ($sp.name -eq 'psk:MediaSizeWidth') { $v.InnerText = [string]$forms[$Default][0] }
    elseif ($sp.name -eq 'psk:MediaSizeHeight') { $v.InnerText = [string]$forms[$Default][1] }
}
Set-PrintConfiguration -PrinterName $Printer -PrintTicketXml $ticket.OuterXml
"default paper for '$Printer': $Default"
