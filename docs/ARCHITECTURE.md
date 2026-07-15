# OiYield — Architecture & Script Audit

> Formerly **OStimDefeat2026**. This document maps every script's responsibility so the
> project is easy to maintain and ready for an eventual open-source release.
> It describes the code **as it runs today** — nothing here changes gameplay.

OiYield is an [Acheron](https://github.com/KrisV-777/Acheron) *consequence* addon: when the
player is defeated, Acheron can pick OiYield as the outcome, and OiYield plays an
[OStim Standalone](https://github.com/VersuchDrei/OStimNG) scene with nearby hostile humans,
then grants a short passive-recovery window before hostility resumes.

The whole mod is **two Papyrus scripts + one Acheron YAML + a tiny ESP** (two quests, no
stages, no aliases, no dialogue, no fragments). It is deliberately small and event-driven —
there is no polling, no cloak, and no per-frame work.

---

## 1. File map

| File | Role | Ships to players? |
|---|---|---|
| `Source/Scripts/OStimDefeat_Main.psc` | **Core logic** — the whole defeat→scene→recovery flow | Yes (as `.pex`) |
| `Source/Scripts/OStimDefeat_MCM.psc` | **Settings menu** — holds all user options, draws the MCM page | Yes (as `.pex`) |
| `SKSE/Acheron/Consequences/Hostile/OStimDefeat.yaml` | **Registration** — tells Acheron this consequence exists, its conditions, and which quest to start | Yes |
| `OStimDefeat.esp` | **Plugin** — two quests the scripts attach to (built in the Creation Kit) | Yes |
| `SDK/SkyUI/*.psc` | Third-party **compile-time** dependency (SkyUI's MCM base classes). Not ours, never edit. | No (SkyUI provides these at runtime) |
| `build.bat` | One-click compile + install for development | No |
| `tools/parse_esp.py` | Developer utility to inspect the ESP binary | No |
| `docs/`, `PROJECT_STATE.md`, `TODO.md`, `*.bak` | Working notes / dev artifacts | No |

> **Note on script identifiers:** the internal names (`OStimDefeat_Main`, `OStimDefeat_MCM`,
> quest editor-IDs `OStimDefeatMain`/`OStimDefeatMCM`) are **not visible to players** — Skyrim
> and Acheron reference them by form-ID and attachment, never by their text names. The only
> place the old brand is player-visible is the MCM page title and the Acheron consequence name.
> See *"Renaming to OiYield"* at the bottom for why the internal names are intentionally left
> unchanged.

---

## 2. `OStimDefeat_Main.psc` — core logic

This is a **Quest script**. Acheron starts the quest when OiYield wins the defeat roll; the
script runs the whole flow and then stops the quest, returning the mod to a cold state.

It is organized into labelled sections that map one-to-one onto the responsibilities you would,
in a larger codebase, split into separate files (Core, Aggressor Detection, Scene Manager, etc.).
For a two-script mod, **section banners are the correct, low-risk form of that separation** —
see §5.

### 2.1 Properties (filled once in the Creation Kit)
| Property | Type | Purpose |
|---|---|---|
| `ConfigMenuQuest` | Quest | The MCM quest. Cast to `OStimDefeat_MCM` in code to read settings. Typed as `Quest` (not the script type) because the CK cannot fill a custom-script-typed property. |
| `AcheronDefeated` | Keyword | Acheron's "this actor is defeated" keyword. Used to confirm the player is defeated and to skip already-defeated NPCs. |
| `PlayerRef` | Actor | The vanilla Player (`0x14`). |
| `AnimationTags` | String | CSV of OStim scene tags used to pick a starting animation. Default `"forced,aggressive"`. |

### 2.2 Runtime state (persists inside the save while the quest runs)
| Variable | Purpose |
|---|---|
| `Phase` | Which stage of the flow we're in: `0` begin · `1` scene running · `2` passive window · `3` neutral recovery. This is the mod's state machine. |
| `ThreadID` | The OStim scene thread we started (`-1` when none). |
| `Aggressors` | The selected hostile NPC(s). |
| `FollowerRef` | An optional defeated follower participant. |
| `_cfg` | Cached settings script (resolved lazily via `GetConfig()`). |

### 2.3 Responsibility groups (functions)

**Lifecycle** — engine callbacks that drive the state machine
- `OnInit()` — fires when Acheron starts the quest; resets state, defers 0.5s (best-practice, dodges the start-time combat race).
- `OnUpdate()` — the state-machine tick; branches on `Phase`.
- `OnOStimThreadEnd(...)` — OStim's "scene ended" mod event; the normal end-of-scene trigger.

**Core flow** — the four phases
- `Begin()` — gate checks → select aggressors → pacify → rescue player → start scene → enter Phase 1.
- `OnSceneOver()` — scene finished → open the passive window (Phase 2).
- `FinishAndStop()` — passive window elapsed → release everyone, restore hostility, stop the quest.
- `Recover()` — any failure/ineligible path → neutral rescue + release, no scene (Phase 3).

**Aggressor detection** — *who* takes part (pure selection, changes no framework state)
- `SelectAggressors()` — samples nearby actors, keeps the valid ones (count-limited by the MCM slider).
- `IsValidAggressor(akActor)` — the eligibility filter: alive, loaded, hostile, human, not defeated, not a teammate.
- `FindDefeatedFollower()` — optional defeated human follower, if the follower toggle is on.

**Scene management** — handing the actors to OStim
- `StartScene(aiCount, akFollower)` — builds the exact-size actor array (OStim rejects `None` entries), configures the OThreadBuilder, returns the running `ThreadID` or `-1`.
- `MakeDominantArray(aiCount)` — the aggressor-only array marked as the dominant side.

**Cleanup & debug**
- `ReleaseAggressors()` — returns aggressors to normal combat.
- `DLog(asMsg)` — writes `[OStimDefeat]` traces **only when** the MCM "Debug logging" toggle is on.

**Config access**
- `GetConfig()` — lazily resolves and caches `ConfigMenuQuest as OStimDefeat_MCM`.

---

## 3. `OStimDefeat_MCM.psc` — settings menu

Extends **`SKI_ConfigBase`** (SkyUI's classic MCM). It has two jobs:

1. **Store the settings** as plain `Auto` properties — these persist in the save, and the Main
   script reads them through `GetConfig()`.
2. **Draw the page** (`OnPageReset`) and **handle clicks** (one `State … EndState` block per option).

| Setting | Type / range | Default | Meaning |
|---|---|---|---|
| `ModEnabled` | bool | true | Master switch; off → neutral recovery instead of a scene. |
| `PassiveDuration` | 5–300 s | 30 | How long enemies ignore the player after the scene. |
| `MaxAggressors` | 1–3 | 1 | Upper limit of NPCs in the scene. |
| `FollowerParticipation` | bool | false | A defeated human follower may join. |
| `AutoMode` | bool | true | Scene plays itself; player has no scene controls. |
| `DebugLogging` | bool | false | Enables `[OStimDefeat]` Papyrus traces. |

The menu title (`ModName`) and per-option help text (`SetInfoText`) are the **only player-visible
strings** in the scripts.

---

## 4. How a defeat flows (end-to-end)

```
Player defeated
   │
   ▼
Acheron rolls its consequences ── OiYield's YAML wins ──► Acheron starts OStimDefeatMain quest
   │
   ▼
OnInit  →  (0.5s defer)  →  OnUpdate [Phase 0]  →  Begin()
   │
   ├─ not eligible / disabled / OStim too old / no aggressor / scene failed ──► Recover() [Phase 3]
   │                                                                              └─ neutral rescue+release, Stop()
   ▼
Begin(): pacify aggressors → rescue player (stay pacified) → start OStim scene → [Phase 1] + watchdog
   │
   ▼
Scene ends → ostim_thread_end → OnSceneOver() → [Phase 2] passive window (PassiveDuration seconds)
   │
   ▼
OnUpdate [Phase 2] → FinishAndStop(): release everyone, restore hostility, Stop()
```

Two safety nets guarantee the player can never soft-lock:
- **Watchdog** (`RegisterForSingleUpdate` in Phase 1) forces cleanup if the scene-end event never
  arrives (e.g. the scene was lost to a save reload).
- **Every exit path** rescues *and* releases the player before stopping — a hard requirement from
  Acheron's documentation.

---

## 5. Why the code is two scripts, not many (design rationale)

A common refactor instinct is to split a "core" script into Core / SceneManager /
AggressorDetection / Compatibility / Utility files. **In Papyrus that would make this mod harder
to maintain, not easier**, for concrete engine reasons:

- **Every script must be attached to a game form in the Creation Kit**, and its properties
  re-filled by hand. Splitting one quest script into five means five attachments and repeated
  property wiring — CK work the mod author must redo, and a new failure surface.
- **The flow shares tight mutable state** (`Phase`, `ThreadID`, `Aggressors`). Splitting it means
  passing that state across script objects through properties — more plumbing, no clarity gain.
- **Changing a script's name or splitting it can break existing saves** (the save stores attached
  script instances by name).
- At **~480 lines across a cohesive flow**, the maintainability win of more files is zero.

The Papyrus-idiomatic way to express "separation of concerns" at this size is **one script per
game form, organized internally by labelled responsibility sections** — which is exactly what
`OStimDefeat_Main.psc` does (see the banners in §2.3). The settings genuinely *are* a separate
concern attached to a separate quest, so they genuinely *are* a separate script (`_MCM`).

**Compatibility** and **dialogue** are also handled without extra scripts by design:
- *Compatibility* lives in the YAML (`Requirements:` auto-hides the mod when OStim is absent) and
  in leaning on Acheron's native APIs rather than editing vanilla records.
- The mod has *no dialogue* — the defeat trigger is entirely Acheron's.

---

## 6. Renaming to OiYield

The player-facing brand becomes **OiYield**. The cheap, safe parts of that rename are the
player-visible strings — the MCM title and the Acheron consequence name. The **internal**
identifiers (script names, quest editor-IDs, property names) are intentionally **left as
`OStimDefeat*`** because:

- players never see them;
- renaming them requires redoing the Creation Kit attachments and can invalidate existing saves;
- it buys nothing but risk.

The full player-facing rebrand is best done as one coordinated step alongside packaging (it
touches the MCM title, the YAML `Name`, Acheron's weight entry, and the Nexus page together),
not folded into an "keep everything identical" refactor. See `PROJECT_STATE.md` for status.
