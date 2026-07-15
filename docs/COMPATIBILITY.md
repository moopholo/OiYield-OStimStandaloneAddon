# OiYield — Compatibility framework (Stage 6)

> ⚠ **REMOVED FROM THE CORE MOD (2026-07-09).** `OStimDefeat_Compat.psc`, the `AddonCompat` toggle, and all its
> Main hooks were deleted — the OTooTiredToMove control-restore was "finnicky, nearly random" in testing and
> introduced more problems than it fixed. This doc is kept as **reference for a future separate patch mod**;
> nothing described here ships in the core mod anymore. (Basic control-restore after a scene still happens via
> `RestorePlayerControls()` in Main; only the addon-specific animation-event handling is gone.)


A small, extensible layer that lets OiYield play nicely with other OStim addons — **without adding
compatibility one mod at a time, and without editing the core scripts** for each new addon.

## What it is
`Source/Scripts/OStimDefeat_Compat.psc` — a **global-function library**, exactly like the dialogue
manager: no quest, no Creation Kit attachment, no properties to fill (zero user setup). `OStimDefeat_Main`
calls three generic hooks; everything addon-specific lives in the one file.

```
each defeat                       hook Main already calls
-----------                       -----------------------
check installed plugins   ---->   LogStatus()          report what's installed (Debug log)
register integrations     ---->   IsInstalled() gates  each module self-enables if its plugin is there
enable compatible features --->   SceneMetadataCSV()   tag the scene so addons can recognise a defeat
                                  RestoreAfterScene()   fix up the player after the scene, per addon
```

## Why a framework instead of one-off patches
Most OStim addons already react to **any** OStim scene through OStim's own event system, so a OiYield
defeat scene is picked up by them **for free** — OCum applies cum, arousal systems update, and so on.
The framework only exists for the few cases where an addon needs a nudge to behave well during a
**defeat** specifically, or where the scene should be tagged so an addon can tell a defeat apart from a
consensual scene. Keeping all of that in one library means **future compatibility is a small module,
never a change to the scene logic.**

## Detection
By plugin name: `Game.GetModByName("Foo.esp") != 255` — the same idiom the OStim addons use on each
other. A missing plugin just fails the check, so **every module is a safe no-op when its addon isn't
installed.** Detection is stateless (re-checked when needed, not cached on a quest) — a cheap native
lookup, no extra CK records, nothing to leak in a save. The library imports **only base-game** scripts,
so it sidesteps the OStim "broken source closure" compile traps.

## How a defeat scene is marked (for scene-aware addons)
A defeat gives an addon three independent signals it can key off — no addon-specific code on our side:

| Signal | Set by | Read with |
|---|---|---|
| Aggressors are **dominant** | `OThreadBuilder.SetDominantActors` (already done) | OStim role APIs |
| Scene has **`forced,aggressive`** scene-tags | the chosen animation itself | `OMetadata.HasSceneTag(...)` |
| Thread metadata **`OStimDefeat,forced,aggressive,defeat`** | `SceneMetadataCSV()` here | `OThread.HasMetadata(id, ...)` |

## The one active module: OTooTiredToMove
This is the addon that actually needed handling (it's the "can't attack / HUD gone after a defeat" report).

**What OTTTM does** (read from its own scripts): after an actor climaxes enough times (`OTTTMClimaxNum`,
default **1**) it collapses them into a "too tired" pose. For the **player** it does this by calling
`Game.DisablePlayerControls()` **once**, then holding a re-sent idle for `OTTTMTiredTime` seconds
(default **15**), optionally teleporting them back to the climax spot (`OTTTMPosition`). Landing right as
a defeat ends, that's the reported control/HUD lock (and the "fling").

**Its defaults are player-safe.** Straight out of the box OTTTM's *affect-the-player* option
(`OTTTMPlayer`) is **off** and its teleport (`OTTTMPosition`) is **off** — so it never touches the
player and this module does nothing. The bug only appears if the user turned player-affecting on.

**What OiYield does about it — and pointedly does *not*:**
- It does **not** change any OTTTM setting. OiYield never mutates another mod's config (there's also no
  clean "just for this scene" switch OTTTM exposes, and flipping a global would risk leaving it changed).
- When the defeat is fully over (hostility resuming, or a neutral recovery), it **decisively restores the
  player**: clears the foot-IK lock, snaps them out of the tired idle (`IdleForceDefaultState`), clears
  AI-driven, and re-enables controls (which also brings the HUD back).
- This works because OTTTM disables controls only *once* (not inside its loop), so re-enabling them wins.
  **Honest limitation:** if OTTTM's timed loop is still running, its own idle can visually re-assert for
  the rest of `OTTTMTiredTime` — but movement, attacking and the HUD are back, which is the part that was
  actually broken. `EndAtFirstOrgasm` (on by default) already keeps most defeats to a single climax,
  which is usually below OTTTM's threshold anyway.

## The other examples from the stage brief
- **OCum** *(installed here)* — no action needed. It listens to OStim's orgasm events itself, so it
  already applies to defeat scenes automatically. Detector kept for the status log and future use.
- **OComfort / relationship addons** — a forced defeat should not build attraction. The installed
  relationship addon (OCR) does **not** react to scenes to change relationships (verified: it only hooks
  `ostim_end` to restore an unrelated setting), so nothing is needed. Any addon that *does* gate on scene
  classification is covered by the three signals in the table above.
- **OVirginity** *(not installed here)* — a reserved, documented slot. If a defeat should be reported to
  a virginity/consent tracker, wire it into `SceneMetadataCSV` (a tag) or a new start-time hook.

## Toggle
- **MCM → Troubleshooting → "Addon compatibility"** (default **on**). Off = the framework does nothing
  active (metadata tagging, which is harmless, still happens). A kill-switch for the rare case an addon
  interaction misbehaves. Turn on **Debug logging** to see the `compat scan:` line each defeat.

## Adding a new addon module (for maintainers)
This is the whole extension surface — you never touch `OStimDefeat_Main`, the MCM, or the scene logic:
1. Add a `PLUGIN_XXX()` name function (the registry entry).
2. Add a self-contained module block (a detector via `IsInstalled` + its handler function).
3. Call the handler from the hook it belongs to — `RestoreAfterScene()` for post-scene fixes, or
   `SceneMetadataCSV()` for a scene tag. That's it.

Everything is gated by `IsInstalled(...)`, so a module is inert unless its plugin is present.
