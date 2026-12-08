# BAR NVDA accessibility mod

Keyboard and speech access to Beyond All Reason for NVDA users on Windows. Current version: 0.3.25.

## What is in here

| Source | Installed to |
| --- | --- |
| `src/game_access.lua` | `data/LuaUI/Widgets/game_access.lua` (in-match navigation, scanner, building, alerts) |
| `src/gui_options.lua` | `data/LuaUI/Widgets/gui_options.lua` (guarded adapter over the native options widget) |
| `src/bar_nvda_settings_ui.lua` | `data/LuaUI/Config/` (F1 accessibility settings, shared by menu and match) |
| `src/bar_nvda_game_settings.lua` | `data/LuaUI/Config/` (F1 then G: spoken native game settings) |
| `src/menu_access.lua` | `data/LuaMenu/Widgets/menu_access.lua` (lobby and skirmish setup speech) |
| `src/bar_nvda_advanced_choices.lua`, `src/bar_nvda_installed_maps.lua` | `data/LuaMenu/Config/` |
| `src/nvda/barNvda/` | `%APPDATA%\nvda\addons\barNvda\` (NVDA bridge that speaks the widget output) |

The widgets write speech to `data/LuaUI/Config/bar_nvda_speech.txt`; the NVDA add-on tails that file.
Settings live in `data/LuaUI/Config/bar_nvda_accessibility.ini`.

## In-match keys

- Arrows move the map cursor and describe terrain or the object under it. Plus and minus change step size.
- Page Up/Down cycles scanner results; Ctrl+Page Up/Down changes category (Metal, Buildings, Units, Other). Home focuses the result, Enter selects it or orders an extractor on a deposit.
- Building uses the game's grid keys: Z economy, X combat, C utility, V production. Each key opens its own fixed list; Up/Down choose an item (Left/Right only repeat it), Enter selects and finds a site. B is left to the game (next build page, on/off toggle).
- In placement: arrows move, J jumps to the nearest legal site, `[` and `]` rotate (F also rotates), Enter builds, Shift+Enter toggles queue mode, Escape cancels. Z X C V go back to that category list.
- Tab selects the commander (game default); period and comma cycle your units; S describes the selection; L selects units near the cursor; N counts visible enemies near the cursor.
- M move, A attack ground, G stop (game default).
- R full resources; F2 metal and energy amounts; T game time; I repeats the last alert.
- F1 accessibility settings (A jumps to audio sliders, G opens native game settings). H help. F12 still takes screenshots.

Key priority: BAR runs widget-bound actions before widget key callbacks, so the gameplay widget claims the game actions that sit on its keys (grid menu categories, commander select, unit cycling, volume keys, camera anchors and a few state handlers) and passes anything it does not use straight through. See docs/RELEASE-0.3.23.txt.

Background alerts (each can be switched off in F1 settings): construction start and completion, under attack and losses, newly sighted enemies with distance from your base, metal or energy stalling and full storage, idle builders, and chat or map markers from other players.

## Install

Close BAR, then run `install.ps1` from this folder. It backs up every file it replaces into `data/BAR-NVDA-backups/` and writes `install-log.json`. Restart BAR and NVDA afterwards. `-DryRun` shows what would change.

## Tests

`run-tests.ps1` runs every script in `tests/` with the user-installed Python 3.12 and the `lupa` package (Lua 5.1 in-process, Spring API mocked). They do not launch the game or NVDA, so live play remains the final check.

## History

Release notes for earlier versions are in `docs/`.
