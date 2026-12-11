# QuietMount

A lightweight, zero-dependency World of Warcraft: Forever (`Interface: 16001`) addon that silences mount hoofbeats and movement sounds using WoW's native `MuteSoundFile` / `UnmuteSoundFile` API.

> **Upstream credit:** Sound FileDataID mappings in `addon/QuietMount/SoundData.lua` were cataloged from the community sound listfile authored by the **WoWDev** contributors in **[wowdev/wow-listfile](https://github.com/wowdev/wow-listfile)**.

## Features

- **Zero dependencies** — pure Lua, no external libraries or other addons required.
- **Zero combat bloat** — dynamically unregisters `UNIT_AURA` when mount-dependent categories are off, and skips redundant `MuteSoundFile` calls on zone changes and unchanged auras.
- **Native Blizzard Settings panel** (`Esc → Options → AddOns → QuietMount`) plus full `/qm` slash commands.
- **Custom FileDataID support** — mute, unmute, list, and live-test any extra WoW sound ID in-game.

## What It Silences

1. **Horse & Undead Skeletal Horse Hooves** (`229` sounds, **ON by default**):
   - Classic horse footsteps across dirt, grass, snow, stone, and wood (Undead Skeletal Horses, Human Horses, Felsteed/Dreadsteed, Warhorses, Rams).
   - Horse metal surface footsteps and jump-land hoof thuds.
   - Modern quadruped hooved footsteps.
   - Never touches bipedal player footsteps (including Tauren/Draenei bipedal hooved sounds).

2. **Other Ground Mount Movement Footsteps** (`536` sounds, **ON by default, active ONLY while mounted**):
   - Automatically mutes when `IsMounted()` becomes true and immediately unmutes on dismount so your on-foot footsteps are untouched.
   - Covers Wolves, Kodos, Raptors, Tigers, Galestriders, flying-mount ground steps, mud footsteps, and the Mechanostrider engine loop.

3. **Mount Vocals / Rearing / Idle** (`49` sounds, **OFF by default**):
   - Optional toggle for Undead Horse, Horse, Warhorse, Dreadsteed, Kodo, Tiger, and Wolf stand/rearing/mount-special vocalizations.

## Installation

### Option 1: WoWForge (or another GitHub-capable addon manager)
Paste `https://github.com/aronlabs/quiet-mount` into your addon manager and install for **WoW: Forever**.

### Option 2: Manual Install
1. Download or clone this repository.
2. Copy the `addon/QuietMount` folder into your WoW: Forever AddOns directory:
   `<WoW Install>/_forever_/Interface/AddOns/QuietMount`
3. Restart WoW (if it was running when adding a new addon folder) or `/reload`.

## Slash Commands

Use `/qm` or `/quietmount`:

| Command | Action |
|---|---|
| `/qm` or `/qm status` | Show enabled state, mount state, and active muted count |
| `/qm on` \| `/qm off` \| `/qm toggle` | Master mute toggle |
| `/qm hooves` | Toggle horse & skeletal horse hoof sounds |
| `/qm mounts` | Toggle other ground mount footsteps (active while mounted) |
| `/qm vocals` | Toggle mount neigh/rearing/idle vocals |
| `/qm mountedonly` | Toggle muting hooves/vocals only while you are mounted |
| `/qm add <fileDataID>` | Mute an extra custom sound FileDataID |
| `/qm remove <fileDataID>` | Remove a custom sound FileDataID |
| `/qm list` | List saved custom FileDataIDs |
| `/qm test <fileDataID>` | Play a sound ID once (temporarily unmuting if muted) |
| `/qm options` | Open the native AddOn Settings panel |

## Testing

```bash
luac5.1 -p addon/QuietMount/SoundData.lua addon/QuietMount/QuietMount.lua
lua5.1 tests/test_addon.lua
```

## Credits

- **[wowdev/wow-listfile](https://github.com/wowdev/wow-listfile)** contributors — authors of the community WoW FileDataID listfile used to verify all 814 sound FileDataIDs in `SoundData.lua`.

## License

MIT — see [LICENSE](LICENSE).
