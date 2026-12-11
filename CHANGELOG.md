# Changelog

## v1.0.0 — 2026-12-11

Initial public release of **QuietMount** for World of Warcraft: Forever (`Interface: 16001`).

### Highlights
- **Horse & Undead Skeletal Horse Hooves (229 sounds, ON by default):** Mutes classic and modern quadruped horse hoof footsteps, metal footsteps, and jump-land hoof thuds without touching bipedal player footsteps.
- **Other Ground Mount Footsteps (536 sounds, ON by default while mounted):** Automatically mutes Wolf, Kodo, Raptor, Tiger, Galestrider, flying-mount ground steps, and Mechanostrider loop only while `IsMounted()` is true, restoring on-foot footsteps immediately on dismount.
- **Mount Vocals / Rearing / Idle (49 sounds, OFF by default):** Optional mute toggle for mount idle, neigh, and rearing vocalizations.
- **Native Blizzard Settings panel** (`Esc → Options → AddOns → QuietMount`) and full `/qm` / `/quietmount` slash commands, including custom FileDataID mute/unmute/list/test.
- **Lightweight runtime:** Dynamically unregisters `UNIT_AURA` when mount-state tracking isn't needed, caches DB state, avoids redundant zone-change re-mutes, and passes 38 Lua 5.1 unit tests with zero accidental global leaks.
