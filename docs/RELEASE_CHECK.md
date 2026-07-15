# OiYield — Stage 8 finalization & release check

Pre-release audit: stability, optimization, modularity, bloat, and a compatibility map. The code-review
summary at the bottom is filled from the adversarial review pass.

---

## 1. What OiYield actually touches (its whole conflict surface)
This is deliberately tiny — it's why the mod is so compatible. The ESP **edits no vanilla records** (it only
*adds* two quests + a consequence), so it has **zero record-level conflicts** with any other mod. At runtime
it only ever:

**On the player**
- `Acheron.RescueActor / ReleaseActor / IsDefeated` — leaves bleedout but stays pacified, then releases (via Acheron).
- `Game.SetPlayerAIDriven(false)` + `Game.EnablePlayerControls()` — restores control at recovery.
- `PlayerRef.RestoreActorValue("Health"/"Stamina", …)` — optional heal on recovery (toggles, default on).
- `PlayerRef.SetGhost(true/false)` — optional invulnerability (experimental, default **off**).
- Reads only: `HasKeyword(AcheronDefeated)`, `IsOnMount/IsFlying/IsInKillMove/GetSitState/Is3DLoaded/IsInMenuMode`.

**On the aggressors**
- `Acheron.PacifyActor / ReleaseActor` — pacify for the scene, release after.
- Reads only: `IsDead/Is3DLoaded/IsHostileToActor/HasKeyword/IsPlayerTeammate/IsCommandedActor/IsEssential`, `Acheron.GetRaceType`.

**The scene**: built through OStim's public `OThreadBuilder` API. No cloaks, no polling, no faction edits of its
own, no perk injection. The quest **stops after every defeat**, so when idle the mod runs *zero* script code and
adds *zero* save bloat.

---

## 2. Compatibility map — mods that can interact, and how
Grouped by the game system a mod alters. "✅ handled / ⚠ caveat / ❌ real conflict."

### Damage-over-time & survival mods — ⚠ handled by an opt-in
*Examples:* Blood and OStim (bleed), Wildcat/Valravn injuries, Hunterborn, poison overhauls, Frostfall/Sunhelm/iNeed
(cold, hunger, disease ticks).
- **Interaction:** their DoT keeps ticking during a defeat scene; a bleed/poison/cold tick can **kill the player
  mid-scene** (this is the arrow-bleed death you hit in testing).
- **OiYield's answer:** **Recovery → Invulnerability** (enable *Experimental features* first). It makes the player
  take no damage for the scene + passive window, then removes it. Off by default so it never surprises hardcore setups.
- Also: **Restore health/stamina** (default on) means you're not left at 1 HP when hostility resumes.

### Other defeat / "alternate death" frameworks — ❌ don't stack them
*Examples:* SexLab Defeat, Death Alternative, Naked Dungeons, Yamete Kudasai, Shadow of Skyrim, "Simple Defeat".
- **Interaction:** OiYield depends on **Acheron** being *the* defeat manager. A second framework that also hooks
  player death/bleedout will fight Acheron for the defeat — double-triggers, or one suppresses the other.
- **Guidance:** run **Acheron as your only defeat framework**. (OSimpleDefeat can coexist because it's *also* an
  Acheron consequence — it just competes in Acheron's weight roll, which is fine and user-controllable.)

### Essential-player / death-intercept mods — ⚠ may pre-empt the defeat
*Examples:* mods that make the player essential, or that intercept death before bleedout.
- **Interaction:** if something stops the player ever reaching Acheron's defeat state, Acheron (and therefore
  OiYield) simply never fires. Not a crash — just no scene. Expected.

### Combat-AI overhauls — ⚠ pacify is Acheron's job
*Examples:* Wildcat, Valravn, Ultimate Combat, MCO/ADXP aggression tweaks.
- **Interaction:** aggressors are held out of combat by `Acheron.PacifyActor`. An AI overhaul that force-restarts
  combat could re-aggro them mid-scene. This is an **Acheron-layer** interaction, not OiYield-specific; Acheron's
  friend-faction handling covers most cases.

### Knockdown / stagger / ragdoll / paralysis mods — ⚠ can disturb the scene
*Examples:* Poise/stagger mods, TK Dodge knockdowns, paralysis effects, "hired thugs"-style forced sequences.
- **Interaction:** a forced ragdoll/teleport can yank the player out of the OStim animation (same class as the
  OTooTiredToMove fling). OStim locks actors during scenes, so this is uncommon, but a hard knockdown can still
  disturb it. Knockdown-immunity was intentionally **not** added (it needs an ESP magic-effect record for marginal
  gain); Invulnerability covers the "don't get killed while it happens" part.

### Player-control / camera mods — ⚠ minor, well-timed
*Examples:* Improved Camera, Alternate Conversation Camera, mods that script-disable controls.
- **Interaction:** at *recovery* OiYield calls `EnablePlayerControls()` (all controls) once. If another mod is
  mid-way through its own control-disable at that exact moment, OiYield could re-enable it early. This only fires at
  the end of a defeat, so the window is tiny. Camera conflicts during the scene itself are an OStim-vs-camera matter,
  not OiYield.

### OStim addons — ✅ covered by the Stage 6 framework
*Examples on this system:* OTooTiredToMove (post-scene control lock — **fixed** via the compat framework), OCum
(auto), OSLAroused (auto), OCR/relationship (doesn't build attraction from scenes — safe), Blood and OStim (auto).
See `docs/COMPATIBILITY.md`. New addons only need a small module there, never a core edit.

### OStim's own settings — ⚠ user configuration, not a mod conflict
- **"No scenes in dungeon"** (OStim MCM) will silently block a defeat scene in a dungeon — this was the original
  "no scene" report. **"End scene on orgasm"** overlaps OiYield's *End at first orgasm*. **"Add actors at start"** /
  furniture prompts are OStim's, not OiYield's. All documented in `docs/SCENE_TUNING.md`.

### Custom races / creature mods — ✅ excluded by design
- Aggressors must be `Acheron.GetRaceType == "Human"`, so custom-race or creature NPCs are simply skipped (never a
  crash). Creature support is out of scope by design.

### Script-replacer mods — ✅ no conflict
- OiYield overrides **no** vanilla script. It calls engine/SKSE natives that bind at runtime, so a mod shipping its
  own copy of a vanilla script can't collide with OiYield's compiled calls.

**Bottom line for the mod page:** *Requires Acheron + OStim (SA) + SkyUI + SKSE + Address Library. Compatible with
virtually everything else — it edits no vanilla records and is dormant when not in a defeat. If you use damage-over-
time or survival mods, enable Recovery → Invulnerability so a stray tick can't kill you mid-scene. Do not run a
second defeat framework alongside Acheron.*

---

## 3. Packaging checklist (before upload)
- [ ] **Rebrand pass (coordinated):** flip only the *player-visible* strings to "OiYield" — MCM `ModName`, the YAML
      `Name`, the Acheron Weights entry, the Nexus page. Leave internal script/quest/property names as-is (renaming
      compiled classes breaks saves + the CK ESP).
- [ ] **Trim unused masters** from `OStimDefeat.esp`: it currently masters Update/Dawnguard/HearthFires/Dragonborn but
      uses **only Skyrim.esm + Acheron.esm**. Remove the 4 DLC masters (xEdit → "Clean Masters", keep a .bak).
- [ ] **(Optional) ESL:** FormIDs are `0x5900/0x5901` (outside the ESL range). Either ship as a normal ESP (1 load slot)
      or renumber the quests into `0x800–0xFFF` and set the ESL flag — then update the YAML `Quest:` id to match.
- [ ] **Do NOT ship dev-only folders:** `SDK/`, `tools/`, `docs/` (optional as readme material), `*.esp.bak`,
      `PROJECT_STATE.md`, `TODO.md`, `build.bat`. Ship: `OStimDefeat.esp`, `Scripts/*.pex` (4), `Source/Scripts/*.psc`
      (optional, nice for open-source), `SKSE/Acheron/Consequences/Hostile/OStimDefeat.yaml`, and **`README.md`**
      (user instructions — its "recommended OStim MCM settings" section is also good Nexus-description material).
- [ ] **Requirements list:** Acheron 1.9.3+, OStim Standalone 7.3.1+ (tested 7.4.0.3), SkyUI, SKSE64, Address Library.
- [ ] **Weights:** users set the "OStim Defeat" weight in Acheron's MCM (or add it under `Hostile:` in Weights.yaml).

---

## 4. Code-review summary
An adversarial finalization review ran three lenses (stability/soft-lock, cleanup/leaks, bloat/modularity)
over the four scripts, each finding then independently verified. Result:

- **Stability:** no soft-lock or stuck-player paths. Every abort recovers; the 120 s watchdog backstops a
  lost `ostim_thread_end`; event-vs-watchdog can't double-fire; the linger/orgasm re-entrancy is guarded;
  save/load mid-scene is handled; the new `InvulnApplied` flag means a ghost is only ever cleared by the run
  that set it, on every terminal path.
- **Bloat/modularity:** clean — no dead code in the shipped scripts, module boundaries intact (Main stays
  addon-agnostic). The only unused item is the dev-only `SDK/OStim/OActor.psc` compile stub (never shipped).

- **One real bug found and FIXED — follower state-leak (medium).** With *Defeated follower may join* ON and a
  co-defeated follower, if the with-follower scene failed to start, the retry branch cleared `FollowerRef`
  **without releasing** the follower first — leaving them permanently Acheron-pacified (won't fight, enemies
  ignore them) after a follower-less scene, violating the mod's own "release every participant on every path"
  invariant. **Fix:** `Acheron.ReleaseActor(FollowerRef)` before clearing it on retry, plus a defensive
  follower release in `Recover()` (mirroring its existing defensive `ReleaseAggressors()`). Recompiled 0/0.
  Edge case (default-off feature + a follower-inclusive animation set that OStim can't build), but a genuine
  leak — worth fixing before release.

Verdict: **release-ready** after the packaging checklist in §3.
