# The pixel art now lives in D:\DOCUMENTS\RetroTerm\shared\icon-grids.json and is built
# for every platform by D:\DOCUMENTS\RetroTerm\tools\build-icons.ps1.
# This wrapper rebuilds the Windows/Rainmeter icons only. (Old version: RetroTerm-icon-backups\old-icon-tools)
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot '..\..\..\..\..\RetroTerm\tools\build-icons.ps1') -Targets windows