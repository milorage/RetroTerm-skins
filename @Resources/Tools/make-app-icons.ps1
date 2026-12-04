# The pixel art now lives in RetroTerm\shared\icon-grids.json (the RetroTerm repo, next to
# this skins repo in the git folder) and is built for every platform by RetroTerm\tools\build-icons.ps1.
# This wrapper rebuilds the Windows/Rainmeter icons only (green, amber and neon), into this repo.
# Extra arguments pass through, e.g. -NeonNoGlow or -NeonNoTiles. (Old version: RetroTerm-icon-backups\old-icon-tools)
$skins = Split-Path (Split-Path $PSScriptRoot)
# When run through the Rainmeter Skins junction, follow it back to the repo.
$item = Get-Item -LiteralPath $skins
if ($item.LinkType -eq 'Junction') { $skins = @($item.Target)[0] }
$builder = Join-Path (Split-Path $skins) 'RetroTerm\tools\build-icons.ps1'
& powershell -NoProfile -ExecutionPolicy Bypass -File $builder -Targets windows -RainmeterResources (Join-Path $skins '@Resources') @args