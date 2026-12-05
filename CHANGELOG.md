# Changelog

All notable changes to this project are documented here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

## [2026.12.04] - 2026-12-04

### Added
- `tools/add-label-forms.ps1`: adds "3x5 Label" and "4x6 Label" Windows forms and sets the default paper size.
- `tools/print-image.ps1`: prints an image fit and centred on a label through the driver.
- `tools/probe-printer.ps1`: identifies a USB printer with ESC/POS and TSPL queries over a direct two-way USB connection.
- README with the printer's identity, setup steps and tool list.

### Fixed
- Landscape in the print dialog was ignored by the vendor driver. `tools/patch-rotate.ps1` patches the
  1.1.1 render plugin so each job's orientation sets the 90-degree rotation; `-Restore` undoes it.
  Findings in `docs/reverse-engineering.md`.

[Unreleased]: https://github.com/ToddJSherman/ctp800bd-windows/compare/v2026.12.04...HEAD
[2026.12.04]: https://github.com/ToddJSherman/ctp800bd-windows/releases/tag/v2026.12.04
