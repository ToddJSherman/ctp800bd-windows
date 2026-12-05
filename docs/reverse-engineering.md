# Why Landscape doesn't work with the CTP800BD driver, and the patch

## Symptom

Choosing **Landscape** in any print dialog (Photos, browsers, Word) prints a portrait page: the app lays
the page out 5 x 3, the driver sends it to the printer unrotated, and the label shows the middle 3 in of
a 5 in-wide picture. The only thing that rotates output is **Printing Preferences > Page Setup > Rotate**
(Portrait / Landscape / Portrait 180 / Landscape 180), and it applies to every job on the printer.

## Driver layout

Driver 1.1.1 is a Unidrv (GPD) driver with OEM plugins:

| File | Role |
|---|---|
| `CTP800BDPrinter.GPD` | Paper sizes, resolution; standard `Orientation` feature (`PORTRAIT`, `LANDSCAPE_CC270`) |
| `CTP800BDUI.DLL` | Property-sheet plugin: the Page Setup tab (speed, density, paper name, Rotate, gap) |
| `CTP800BDUNI.dll` | Render plugin: rasterises each page itself and emits TSPL (`SIZE`, `GAP`, `DIRECTION 0`, `BITMAP`, `PRINT 1,1`) |

The render plugin's PDB path is `...\sishun-vevor-driver\labelprinterdriver\qyuni\` (`VEVORUNI.pdb`):
it is a rebadged VEVOR label-printer driver.

## Finding (static analysis, Ghidra 12.1.4, plugin SHA-256 `7b93f80a...142f0005`)

Everything happens in one per-page routine at `0x70008B90` (about 10.8 KB):

1. It calls `GetPrinterDataW(hPrinter, L"VEVORDATA", ...)` into an 80-byte block of `int`s (defaults are
   used if it is missing). This is **printer data**, i.e. one value for the whole printer, not part of
   the job's DEVMODE.
2. `int[5]` is Rotate. The four branches show its encoding:

   | Value | Plugin action | UI label |
   |---|---|---|
   | 0 | no transform | Portrait 180 |
   | 1 | rotate 180 | Portrait (the head's native direction is upside down) |
   | 2 | rotate 90, swap width/height | Landscape 180 |
   | 3 | rotate 90 the other way, swap width/height | Landscape |

   So bit 1 means "rotate 90" and bit 0 means "flip 180".
3. The `SIZE` and `BITMAP` commands are built later in the same routine from the post-rotation width
   and height, so the rotate value is the only input that has to change.
4. The routine never reads `DEVMODE.dmOrientation`. Unidrv hands it a landscape-shaped bitmap when the
   job is Landscape, but nothing rotates that bitmap unless Rotate happens to be 2 or 3 as well.

All 63 references to the VEVORDATA buffer are inside this routine, and it re-reads the setting for
every page.

## Patch

At `0x70008E57`, right after the settings are loaded, a 5-byte `jmp` goes to a 70-byte stub placed
in unused slack at the end of `.text` (`0x7000EA30`; `.text` VirtualSize is grown to map it):

```
rot = VEVORDATA[5] & 1                      ; keep the user's 180-degree flip
if (pdevobj->pPublicDM->dmOrientation == DMORIENT_LANDSCAPE) rot |= 2
VEVORDATA[5] = rot
<the two displaced instructions>
jmp 0x70008E66
```

`pdevobj` is the routine's first argument (spilled at `[rsp+2A0h]`); `pPublicDM` is `DEVOBJ+0x28`;
`dmOrientation` is `DEVMODEW+0x4C`. The surrounding code is unoptimised and reloads everything from
the stack, so the stub can use RAX/RCX/RDX freely. All memory references are RIP-relative, so no
relocations are added.

Result: Portrait/Landscape in any print dialog now works per job, and Rotate in Printing Preferences
only selects the 180-degree flip.

## Verification

- Ghidra on the patched file: the site decodes as `jmp 0x7000EA30` and the stub decodes exactly as
  above, with `mov rcx,[0x70010000]` resolving to the VEVORDATA pointer.
- Printed on a 3x5 label with Windows orientation Landscape and the driver's Rotate on Portrait (the
  combination that failed before): output rotated and filled the label.
- `patch-rotate.ps1` round trip: detects an already-patched plugin, `-Restore` returns the vendor hash,
  `-Install` reproduces patched SHA-256 `ffa93a1c...a58a580e`.

## Caveats

- The patched DLL's Authenticode signature no longer matches. The spooler does not check plugin
  signatures when loading a v3 driver, but some security tools may flag it.
- Reinstalling or updating the vendor driver restores the original plugin; run the script again.
- Only driver 1.1.1's plugin is accepted (hash checked). Other versions need their own offsets.
