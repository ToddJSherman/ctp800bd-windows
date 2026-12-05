<#
.SYNOPSIS
  Print an image through a Windows printer driver, fit and centred on the chosen paper size.
.EXAMPLE
  .\print-image.ps1 -Image "$env:USERPROFILE\Downloads\label.png" -Landscape
  .\print-image.ps1 -Image .\shipping.png -Paper '4x6 Label'
#>
param(
    [Parameter(Mandatory)] [string] $Image,
    [string] $Printer = 'CTP800BD',
    [string] $Paper = '3x5 Label',
    [switch] $Landscape,
    [double] $MarginIn = 0.1
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$img = [Drawing.Image]::FromFile((Resolve-Path $Image).Path)
try {
    $doc = New-Object Drawing.Printing.PrintDocument
    $doc.PrinterSettings.PrinterName = $Printer
    if (-not $doc.PrinterSettings.IsValid) { throw "Printer '$Printer' not found" }
    $ps = $doc.PrinterSettings.PaperSizes | Where-Object PaperName -eq $Paper | Select-Object -First 1
    if (-not $ps) { throw "Paper '$Paper' not offered by '$Printer'" }
    $doc.DefaultPageSettings.PaperSize = $ps
    $doc.DefaultPageSettings.Landscape = [bool]$Landscape
    $doc.DefaultPageSettings.Margins = New-Object Drawing.Printing.Margins 0, 0, 0, 0
    $doc.OriginAtMargins = $false
    $doc.DocumentName = [IO.Path]::GetFileName($Image)
    $doc.add_PrintPage({
        param($s, $e)
        # Page bounds in 1/100 inch, relative to the physical page corner.
        $pw = $e.PageBounds.Width; $ph = $e.PageBounds.Height
        $hx = $e.PageSettings.HardMarginX; $hy = $e.PageSettings.HardMarginY
        if ($e.PageSettings.Landscape) { $t = $hx; $hx = $hy; $hy = $t }
        $m = $MarginIn * 100
        $bw = $pw - 2 * $m; $bh = $ph - 2 * $m
        $scale = [math]::Min($bw / $img.Width, $bh / $img.Height)
        $w = $img.Width * $scale; $h = $img.Height * $scale
        $x = ($pw - $w) / 2 - $hx; $y = ($ph - $h) / 2 - $hy
        $e.Graphics.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $e.Graphics.DrawImage($img, [single]$x, [single]$y, [single]$w, [single]$h)
        $e.HasMorePages = $false
    })
    $doc.Print()
    "printed '{0}' on '{1}', {2}, {3}" -f $doc.DocumentName, $Printer, $Paper, $(if ($Landscape) { 'landscape' } else { 'portrait' })
} finally { $img.Dispose() }
