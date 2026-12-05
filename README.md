# CTP800BD thermal label printer on Windows

Setup notes and tools for the **Core Innovations CTP800BD** Bluetooth/USB 4x6 thermal label printer
on Windows 11, including a fix that makes its driver honour the Portrait/Landscape choice in the
print dialog.

Not affiliated with Core Innovations, VEVOR or the printer's maker. No vendor files are included.

## The printer

| | |
|---|---|
| Sold as | Core Innovations CTP800BD "Bluetooth Thermal Printer" (4x6 shipping label printer) |
| USB ID | `VID_5958 PID_0130`, reports itself as `YXWL CTP800BD` |
| Inside | Firmware maker string `HAOYIN`, firmware date Aug 1 2025 |
| Print head | 4.01 in (about 800 dots) at 203 dpi |
| Language | The Windows driver sends TSPL (`SIZE`, `GAP`, `DIRECTION`, `BITMAP`); the printer also answers ESC/POS status queries |

Plugged in without a driver, Windows only binds a placeholder "Generic printer device" and creates no
print queue, so the printer "doesn't show up".

## Setup

1. Install the vendor driver from <https://www.coreinnovationsinc.com/drivers/>
   (`CTP800BD-Windows-Driver-Latest_Ver1.1.1`, signed by Xiamen Print Future Technology). It is an Inno
   Setup installer, so `/VERYSILENT /SUPPRESSMSGBOXES /NORESTART` works. It creates a queue named
   `CTP800BD` on the printer's USB port.
2. Add real label sizes (admin PowerShell):
   ```powershell
   .\tools\add-label-forms.ps1                    # adds "3x5 Label" + "4x6 Label", default 3x5
   ```
   The driver's own list has odd sizes (76 x 130 mm, courier presets); it accepts custom sizes, so any
   Windows form up to about 110 mm wide appears in every app's print dialog.
3. Optional: apply the rotation fix below so Landscape in the print dialog works.

## Rotation fix: make Landscape work

Out of the box the driver ignores Portrait/Landscape in the print dialog. Its render plugin rotates every
page by a single printer-wide "Rotate" setting (Printing Preferences > Page Setup), so landscape pages
print unrotated and cropped. `tools/patch-rotate.ps1` patches the installed plugin so rotation follows
each job's orientation, and Rotate only chooses the 180-degree flip. Details:
[docs/reverse-engineering.md](docs/reverse-engineering.md).

```powershell
.\tools\patch-rotate.ps1 -Install     # admin; restarts the print spooler
.\tools\patch-rotate.ps1 -Restore     # put the vendor plugin back
```

It only patches the known driver 1.1.1 plugin (SHA-256 checked), keeps a backup in
`%ProgramData%\ctp800bd-windows`, and must be re-run after reinstalling the vendor driver.

## Tools

| Script | What it does |
|---|---|
| `tools/add-label-forms.ps1` | Adds the 3x5 and 4x6 label forms and sets the queue's default paper size |
| `tools/print-image.ps1` | Prints an image through the driver, fit and centred: `-Image x.png -Landscape -Paper '3x5 Label'` |
| `tools/probe-printer.ps1` | Asks the printer over USB who it is (ESC/POS and TSPL queries); prints nothing |
| `tools/patch-rotate.ps1` | Patches the driver so Portrait/Landscape in the print dialog works (see above) |
