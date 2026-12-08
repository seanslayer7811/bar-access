# Installs the mod sources into Beyond All Reason and the NVDA add-on folder, backing up anything replaced.
# Close BAR before running. Restart BAR and NVDA afterwards.
param(
  [string]$GameData = 'C:\Program Files\Beyond-All-Reason\data',
  [string]$NvdaAddons = "$env:APPDATA\nvda\addons",
  [string]$Label = 'manual',
  [switch]$DryRun
)
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$src = Join-Path $root 'src'
$targets = @(
  @{ from = 'game_access.lua';               to = Join-Path $GameData 'LuaUI\Widgets\game_access.lua' },
  @{ from = 'gui_options.lua';               to = Join-Path $GameData 'LuaUI\Widgets\gui_options.lua' },
  @{ from = 'bar_nvda_settings_ui.lua';      to = Join-Path $GameData 'LuaUI\Config\bar_nvda_settings_ui.lua' },
  @{ from = 'bar_nvda_game_settings.lua';    to = Join-Path $GameData 'LuaUI\Config\bar_nvda_game_settings.lua' },
  @{ from = 'menu_access.lua';               to = Join-Path $GameData 'LuaMenu\Widgets\menu_access.lua' },
  @{ from = 'bar_nvda_advanced_choices.lua'; to = Join-Path $GameData 'LuaMenu\Config\bar_nvda_advanced_choices.lua' },
  @{ from = 'bar_nvda_installed_maps.lua';   to = Join-Path $GameData 'LuaMenu\Config\bar_nvda_installed_maps.lua' },
  @{ from = 'nvda\barNvda\manifest.ini';     to = Join-Path $NvdaAddons 'barNvda\manifest.ini' },
  @{ from = 'nvda\barNvda\globalPlugins\barNvda.py'; to = Join-Path $NvdaAddons 'barNvda\globalPlugins\barNvda.py' }
)
if (Get-Process -Name 'spring','Beyond-All-Reason','recoil' -ErrorAction SilentlyContinue) {
  Write-Error 'Beyond All Reason is running. Close it before installing.'
  exit 1
}
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$backup = Join-Path $GameData ("BAR-NVDA-backups\{0}-{1}" -f $Label, $stamp)
$changed = @()
foreach ($t in $targets) {
  $source = Join-Path $src $t.from
  if (-not (Test-Path $source)) { Write-Warning "Missing source $source"; continue }
  $same = (Test-Path $t.to) -and ((Get-FileHash $source).Hash -eq (Get-FileHash $t.to).Hash)
  if ($same) { Write-Output ("unchanged  {0}" -f $t.to); continue }
  $changed += $t
  if ($DryRun) { Write-Output ("would copy {0} -> {1}" -f $t.from, $t.to); continue }
  if (Test-Path $t.to) {
    $dest = Join-Path $backup (Split-Path -Leaf $t.to)
    New-Item -ItemType Directory -Force (Split-Path -Parent $dest) | Out-Null
    Copy-Item $t.to $dest
  }
  New-Item -ItemType Directory -Force (Split-Path -Parent $t.to) | Out-Null
  Copy-Item $source $t.to
  Write-Output ("installed  {0}" -f $t.to)
}
if (-not $DryRun -and $changed.Count -gt 0) {
  @{ installed = ($changed | ForEach-Object { $_.to }); backup = $backup; label = $Label; when = $stamp } |
    ConvertTo-Json | Set-Content -Encoding utf8 (Join-Path $root 'install-log.json')
  Write-Output ("{0} file(s) installed; backups in {1}. Restart BAR and NVDA." -f $changed.Count, $backup)
} elseif ($changed.Count -eq 0) {
  Write-Output 'Everything is already up to date.'
}
