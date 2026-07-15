# OStim Defeat 2026 — Analysis Phase Deliverable
Date: 2026-07-05 · Status: analysis complete, awaiting user approval to implement
All API claims below were verified by reading the actual shipped `.psc` sources / config files
in the user's install (paths cited). Nothing is invented. Web docs (Acheron wiki) were
unreachable this session; the few points that still depend on them are marked **[WIKI-PENDING]**.

---

## 1. Architecture overview

### Chosen design: an **Acheron Consequence quest** (not a defeat-event listener)

Acheron has two extension surfaces:

| Surface | Mechanism | Suited for |
|---|---|---|
| Defeat callbacks | `Acheron.RegisterForActorDefeated(Form)` → `Event OnActorDefeated(Actor akVictim)` | *Monitoring* defeats (stats, effects) |
| **Consequence system** | YAML file in `Data\SKSE\Acheron\Consequences\<Category>\` pointing at a quest; Acheron rolls weighted selection among eligible consequences and **starts the quest** | *Owning* the post-defeat outcome — exactly our use case |

We use the consequence system. Reasons:
- Acheron guarantees **exactly one** consequence runs per defeat — no race against Acheron's own
  outcomes (robbery, teleport) or other defeat addons. A raw `OnActorDefeated` listener would fire
  *in addition to* whichever consequence Acheron rolls, causing double-outcomes.
- Selection conditions live in the YAML (`RaceType: Human` — solves "humans only" with zero code;
  `Requirements: [OStim.esp]` — auto-disables without OStim; `Cooldown`; per-category weighting the
  user already controls from Acheron's UI).
- Zero idle cost: our quest is stopped 99.9% of the time. No cloak, no polling, no persistent alias.

### Runtime flow (happy path)
1. Acheron defeats the player (bleedout, damage-immune, pacified — combat ignores the player).
2. Acheron rolls consequences for category `Hostile`; ours is selected; Acheron `Start()`s our quest.
3. Quest stage-0 fragment runs → our single main script takes over.
4. MCM "mod enabled" check — if off, do the neutral recovery (below) and `Stop()`.
5. Select 1–N living, hostile, non-defeated, human NPCs near the player (script scan; see §6).
6. `Acheron.PacifyActor()` each selected NPC; `Acheron.RescueActor(player, false)` — player exits
   bleedout but **stays pacified** (Acheron's own documented idiom, `QF_AcheronDefaultCommon` L67-75).
7. Build OStim scene: `OThreadBuilder.Create(actors)` → `SetDominantActors(aggressors)` →
   optional `NoPlayerControl` → `SetStartingAnimation(OLibrary.GetRandomSceneWithAnySceneTagCSV(actors, tags))`
   → `AddMetadata("OStimDefeat")` → `int threadID = OThreadBuilder.Start(builderID)`.
   Any failure (`-1`) → neutral recovery.
8. Wait — **event-driven** — for `ostim_thread_end` mod event; filter `ThreadID as int == threadID`.
   (Player thread is always ThreadID 0; `OThread.psc` header.)
9. On scene end: `Acheron.ReleaseActor()` each NPC participant; player remains pacified →
   **this is the configurable passive period** — one `RegisterForSingleUpdate(passiveSeconds)`.
10. `OnUpdate` → `Acheron.ReleaseActor(player)` → normal hostility resumes → quest `Stop()`
    (returns the quest to cold state; all state resets for next defeat).

Neutral recovery (any failure path): `RescueActor(player,false)` if still defeated → short wait →
`ReleaseActor(player)` → `Stop()`. Mirrors Acheron's default consequence exactly.

### Why this meets every technical requirement
- **Event-driven**: two events (Acheron quest start, `ostim_thread_end`) + one one-shot timer.
- **No polling**: unlike installed Simple Defeat, which loops `While OThread.IsRunning: Wait(2.0)`.
- **Minimal script load**: one quest script, running only between defeat and release.
- **No cloaks / heavy updates**: passivity = keeping the player Acheron-pacified; zero per-NPC work.
- **Save/load safe**: quest state, mod-event registrations, and `RegisterForSingleUpdate` all persist
  in saves; plus a watchdog timer (§6, E8) recovers from a scene that dies across a load.

---

## 2. Dependency analysis

### Hard runtime dependencies (masters / DLLs the mod needs in game)
| Dependency | Version verified in install | Why needed | Notes |
|---|---|---|---|
| Skyrim SE/AE | 1.6.1170.0 | target platform | |
| SKSE64 | 2.2.6 | Acheron/OStim/SkyUI all need it | |
| Acheron | 1.9.3 (Acheron.esm + Acheron.dll) | defeat framework, consequence host, pacify API | **currently UNINSTALLED in user's Data — must re-enable** |
| OStim Standalone | 7.4.0.3 (OStim.esp + OStim.dll) | scenes | minimum for our code: **7.3.1** (`0x07030010`) — first version where `ostim_thread_end` carries the JSON payload; gate at runtime with `SKSE.GetPluginVersion("OStim")` |
| SkyUI | SkyUI_SE.esp (installed) | MCM | OStim already hard-requires it → adds nothing new |

### Build-time only (never shipped, never a runtime requirement)
- Creation Kit (**now installed**) — author the .esp (quest + properties), compile scripts.
- SkyUI **SDK** (`SKI_ConfigBase.psc`) — free download; needed only to compile our MCM script.
  (Runtime `ski_configbase.pex` is inside SkyUI_SE.bsa — always present where SkyUI is.)
- Acheron's and OStim's `.psc` sources on the compiler import path (Acheron reinstall provides them;
  OStim's are in `Data\Scripts\Source`).

### Deliberately NOT dependencies
- **PapyrusUtil** — user's copy is a stale 2018 build; we need nothing from it.
- **JContainers, ConsoleUtil, powerofthree's Papyrus Extender** — Simple Defeat needed PO3; we don't.
- **MCM Helper** — considered and rejected for the MCM (see §5 compatibility rationale), though it
  remains a fine alternative if the user prefers.

---

## 3. Papyrus event flow diagram

```
 [Player HP → bleedout threshold]
            │
            ▼
 ┌─────────────────────────┐
 │ Acheron.dll (native)    │  defeat detection, bleedout, pacify,
 │                         │  consequence conditions+weights roll
 └───────────┬─────────────┘
             │ selected: "OStimDefeat" (Consequences\Hostile\OStimDefeat.yaml)
             ▼
 ┌─────────────────────────┐
 │ OStimDefeat quest       │  Quest.Start() by Acheron → stage 0 fragment
 │ OStimDefeat_Main.psc    │
 └───────────┬─────────────┘
             │ enabled? ──no──► neutral recovery ─► Stop()
             │ yes
             ▼
   select aggressors (scan; validate: hostile, alive,
   !AcheronDefeated keyword, RaceType=="Human", gender/follower filters)
             │ none found ──► neutral recovery ─► Stop()
             ▼
   Acheron.PacifyActor(each NPC)
   Acheron.RescueActor(player, false)      ; leave bleedout, stay pacified
             │
             ▼
   OThreadBuilder.Create ─ SetDominantActors ─ [NoPlayerControl]
   ─ SetStartingAnimation(tagged) ─ Start → threadID
             │ threadID == -1 ──► release NPCs ─► neutral recovery ─► Stop()
             ▼
   RegisterForModEvent("ostim_thread_end", ...)
   RegisterForSingleUpdate(watchdogSeconds)          ; safety net only
             │
             ▼           (OStim runs the scene; player control returns
             │            to OStim's standard scene-end handling)
   Event OStimThreadEnd(evn, Json, ThreadID, sender)
             │ ThreadID as int != ourThreadID → ignore
             ▼
   UnregisterForModEvent · Acheron.ReleaseActor(each NPC)
   RegisterForSingleUpdate(passiveSeconds)           ; ← MCM setting
             │
             ▼
   Event OnUpdate()
   Acheron.ReleaseActor(player)  → hostility resumes
   Quest.Stop()                  → everything cold again
```

Verified event contracts used:
- `Event OnActorDefeated(Actor)` etc. — *not used* (documented for completeness; Acheron.psc L31-58).
- `RegisterForModEvent("ostim_thread_end","OStimThreadEnd")` →
  `Event OStimThreadEnd(string EventName, string Json, float ThreadID, Form Sender)`;
  `OJSON.GetActors(Json)`, `OJSON.GetScene(Json)` — per OStim's shipped
  `Data\SKSE\Plugins\OStim\list of mod events.txt` and live consumer `BaO_Feeding_Events.psc`.

---

## 4. Required scripts and files

| File | Type | Est. size | Purpose |
|---|---|---|---|
| `OStimDefeat_Main.psc` | Quest script | ~250 lines | Entire runtime logic (flow above) |
| `OStimDefeat_MCM.psc` | Quest script (extends SKI_ConfigBase) | ~150 lines | MCM: enable toggle, passive-duration slider, max aggressors, follower toggle, player-control toggle, animation-tag field (advanced), debug-log toggle |
| `OStimDefeat.esp` (ESL-flagged) | Plugin | tiny | 2 quests (main: start-disabled, MCM: start-enabled), properties |
| `SKSE\Acheron\Consequences\Hostile\OStimDefeat.yaml` | Config | ~20 lines | Registers us as a Hostile consequence; `RaceType: Human`, `Requirements: [OStim.esp]`, `InCombat: false`, `Cooldown` |
| (optional) translation file | `Interface\Translations\OStimDefeat_ENGLISH.txt` | tiny | MCM strings |

No player alias, no cloak spell, no magic effects, no vanilla record edits. Settings storage:
plain properties on the MCM quest script (persist in saves automatically) — same pattern as OStim's own MCM.

Debug logging: a `Log(string)` helper gated by the MCM toggle writing `Debug.Trace("[OStimDefeat] ...")`
(Papyrus log), plus `Acheron.PrintConsole()` for the two or three user-visible failures.

---

## 5. Compatibility considerations

- **Other Acheron consequences** (including Acheron's defaults and, if reinstalled, Simple Defeat):
  perfectly coexistent by construction — Acheron picks exactly one per defeat, user balances via
  `Consequences\Weights.yaml` / Acheron's UI. This is the single biggest compatibility win of the design.
- **Non-Acheron defeat mods** (e.g. Yamete-family, Naked Defeat): the usual "one defeat framework at
  a time" advice applies; not something an addon can solve.
- **Other OStim addons** (OCum, OStim Lovers, Blood and OStim, arousal mods…): they subscribe to the
  same OStim events and simply see our scene as a normal player scene. We tag the thread with
  metadata `"OStimDefeat"` so context-aware addons can special-case defeat scenes if they wish.
- **MCM choice — SkyUI `SKI_ConfigBase` over MCM Helper**: the user requirement is *maximum modlist
  compatibility*. OStim already hard-requires SkyUI, so an SKI_ConfigBase MCM adds **zero** new
  runtime dependencies; MCM Helper would add one. (All three reference mods — Acheron, OStim,
  Simple Defeat — also use SKI_ConfigBase, giving us three proven templates in-install.)
  MCM Helper (1.6.2 installed) remains a documented alternative.
- **ESL-flagged plugin**: no load-order slot consumed; safe mid-save install. Mid-save *uninstall*
  carries the standard Papyrus caveats (document "finish any defeat scene, make a clean save").
- **Werewolf / Vampire Lord player**: OStim cannot animate transformed players; guard and use
  neutral recovery (see E7).
- **Load order**: none required beyond masters (Acheron.esm, OStim.esp + its masters).

---

## 6. Potential edge cases (E#) and handling

| # | Case | Handling |
|---|---|---|
| E1 | No eligible human aggressor at quest start (all dead/defeated/creatures despite YAML pre-filter) | Neutral recovery, Stop(). YAML `RaceType: Human` makes this rare; script still re-validates. |
| E2 | `OThreadBuilder.Create` or `.Start` returns -1 (no animations for combo, invalid actor) | Release pacified NPCs → neutral recovery. **Note: Simple Defeat has a real bug here — it checks `OThread.IsRunning(builderID)` instead of the threadID returned by `Start()`. We use the return value.** |
| E3 | Aggressor dies/unloads between selection and scene start | Re-validate (`!IsDead()`, `Is3DLoaded()`) immediately before `Create`. |
| E4 | Tag search returns "" (no `forced/aggressive` animations installed) | Pass empty StartingAnimation → OStim auto-picks; scene still plays. |
| E5 | Player defeated again during passive window | Impossible while pacified+processing normal; additionally quest-already-running acts as a natural lock (Acheron won't restart a running quest; verify in test). |
| E6 | Save→load during the scene | OStim tears down its own threads on load. Our watchdog `OnUpdate` (registered at scene start, e.g. 180 s) fires after load, sees no running scene via `OThread.IsRunning`, runs neutral recovery. Mod-event registrations + single-update registrations persist in saves, so no `OnPlayerLoadGame` alias is needed. |
| E7 | Player in Werewolf/Vampire Lord form when defeated | Detect (player race check) at quest start → neutral recovery. |
| E8 | `ostim_thread_end` never arrives (OStim crash/edge) | Same watchdog as E6. One timer, not polling. |
| E9 | Player attacks NPCs during passive window | Pacified actors ignore it until release; short default duration (e.g. 15–30 s) limits exploit window; documented behavior. |
| E10 | Defeat in water/while mounted | OStim validates actors; failure lands in E2 path. |
| E11 | Essential aggressor | Irrelevant — we never kill; scenes work with essential NPCs. |
| E12 | Follower also defeated when scene starts | v1: followers are simply left in Acheron's defeated state (Acheron/its options handle follower rescue). Follower *participation* is a Phase-2 feature behind the MCM toggle, default off. |

---

## 7. Risk analysis

| Risk | Severity | Mitigation |
|---|---|---|
| **[WIKI-PENDING]** Consequence-quest details not confirmable offline: does Acheron force-fill an aggressor alias? Are new YAMLs auto-added to `Weights.yaml`? Exact `InCombat` semantics? | Medium | Design does not *depend* on any of it: we self-select aggressors in script (proven pattern), ship sane YAML defaults, test in-game. Check https://github.com/Scrabx3/Acheron/wiki when web access is available. |
| Acheron currently uninstalled from user's Data (Vortex change on 2026-07-05) | Blocker for compile+test, not for coding | Re-enable Acheron 1.9.3 in Vortex before implementation testing; its `.psc` files are also needed to compile. |
| OStim API drift across versions | Low | Runtime gate: `SKSE.GetPluginVersion("OStim") >= 0x07030010`; graceful message + neutral recovery if older. |
| Starting a scene on a just-rescued player (animation state glitches) | Low-Med | Use Acheron's own sequencing (`RescueActor(player,false)` first); `Debug.SendAnimationEvent(..., "IdleForceDefaultState")` fallback exists (Hunter Pride precedent); tune in test. |
| Session usage limits interrupting development | Process risk | `PROJECT_STATE.md` protocol (already in place). |
| CK quest-authoring is the one step a non-programmer finds hardest | Med | I will provide exact click-by-click CK instructions; alternatively author the .esp records via xEdit script. |

---

## 8. Papyrus vs. SKSE C++ plugin — recommendation: **pure Papyrus**

What a C++ plugin buys in general: frame-level hooks, heavy computation, custom UI, new engine
functions. What this mod actually does: react to two events, call ~10 native functions that
**already live in other people's DLLs** (Acheron.dll, OStim.dll), and run one timer.

- Both integration surfaces are Papyrus-first. Acheron exposes **no documented C++ inter-plugin
  API** in its shipped files; its supported surface is `Acheron.psc` + consequence YAMLs. OStim's
  documented addon surface is likewise the Papyrus API + mod events (its shipped docs folder
  documents exactly that). A C++ addon would end up calling the same Papyrus-visible natives with
  extra indirection.
- Performance is a non-issue: our script executes for seconds per defeat, idle otherwise. The
  Papyrus VM overhead argument applies to per-frame/cloak workloads, which we have none of.
- C++ costs: CommonLibSSE-NG toolchain (Visual Studio, CMake, vcpkg), Address Library binding,
  a per-game-update re-verification burden, and crash-to-desktop as the failure mode instead of a
  log line. For a non-programmer maintainer this is decisively wrong.
- Version-independence: our Papyrus mod is immune to game-exe updates (only its dependencies need
  updating); a C++ plugin is the opposite.

C++ would only become worth revisiting if a future feature needed e.g. custom combat-hit hooks or
UI beyond MCM. Nothing in the requirements list does.

---

## Approval gate
Implementation starts on user approval and requires: (1) Acheron re-enabled in Vortex,
(2) SkyUI SDK downloaded (I will give the link/steps), (3) go-ahead on the MCM route (SKI_ConfigBase recommended).
