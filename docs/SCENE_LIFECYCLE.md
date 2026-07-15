# OiYield — Scene lifecycle, seamlessness & API reference (Stage 2)

> Goal of this stage: make the defeat → OStim → gameplay transition as hands-off and
> reliable as possible, using **only** OStim's real API (verified by reading its Papyrus
> sources in the install), and **temporary per-scene overrides** — never permanent changes
> to the player's OStim settings, and never simulated key presses.

---

## 1. The lifecycle, step by step (audit)

| Step | What happens in OiYield | Delay / input audit |
|---|---|---|
| **Player defeated** | Acheron rolls consequences; OiYield's YAML wins; Acheron starts our quest. | None we control. |
| **Validation** | `OnInit` resets state and defers **0.5 s** (Acheron best-practice — lets the defeat's combat events settle). Then `Begin()` runs the gates: mod enabled → OStim version → **OStim-busy check** → player-is-defeated → aggressor found. | The 0.5 s is required, not padding. Each gate can cancel gracefully (see §3). |
| **Fade out** | *None added on purpose* — see §4. | — |
| **Scene initialization** | Pacify aggressors → `RescueActor(player, false)` (leave bleedout, stay pacified) → **0.4 s settle** → register scene events → build & start the OStim thread. | The 0.4 s prevents actors being repositioned mid-bleedout. Everything else is immediate. |
| **Scene execution** | On `ostim_thread_start`, **force Auto Mode via the API** (`OThread.StartAutoMode`). `NoPlayerControl` (set at build) removes player scene input. No key press, no reliance on the player's global OStim auto setting. | Zero player input required. |
| **Scene ending** | Ends the instant an actor orgasms (if enabled) via `OThread.Stop`, **or** OStim's own end, **or** the watchdog. All routes converge on `OnSceneOver`. | Automatic. No waiting on the player. |
| **Fade in** | Handled by OStim's own scene teardown. | — |
| **Return control** | Passive window (`PassiveDuration`) → `FinishAndStop` releases everyone, restores hostility, stops the quest. Every exit path rescues **and** releases the player (no soft-lock). | — |

### What changed in Stage 2
- **Auto Mode is now genuinely automatic.** Previously the mod only called `NoPlayerControl` and silently depended on the *player's global* OStim auto-mode setting — if that was off, a defeat scene could lock input **without advancing**. Now we call `OThread.StartAutoMode(ThreadID)` for our thread, so it advances regardless.
- **Scenes end themselves at orgasm** (toggle, default on) — deterministic "automatic scene cleanup" without changing OStim's end-of-scene setting.
- **New `OStim-busy` guard** so we never hijack another mod's active scene.
- **On-screen notifications** on every graceful-cancel path (toggle, default on).
- **Centralized event register/unregister** so no failure path can leak a stale registration.

---

## 2. The four Stage-2 questions, answered from the real API

**Can Auto Mode be enabled entirely through the API, no hotkey?**
✅ **Yes.** `OThread.StartAutoMode(int ThreadID)` (OThread.psc:307). We call it the moment our
thread starts (via the `ostim_thread_start` event, which guarantees the thread exists). No key
is pressed or simulated.

**Can scenes exit automatically after actor orgasm?**
✅ **Yes.** We subscribe to `ostim_actor_orgasm` (thread-scoped) and call `OThread.Stop(ThreadID)`
on the first orgasm in our thread. This is a per-scene behavior; OStim's own "end on climax"
MCM setting is left untouched.

**Can the "." default hotkey (and other scene control) be disabled during a defeat scene?**
✅ **As far as the API allows.** `OThreadBuilder.NoPlayerControl(BuilderID)` disables player
control **for our thread only** — the maximal, per-scene input suppression OStim exposes to
Papyrus. Combined with forced Auto Mode, the scene is fully hands-off.
⚠️ *Honest caveat:* whether a specific hardware key is still swallowed is enforced inside
`OStim.dll`, not in Papyrus. There is **no** Papyrus API to individually unbind one key for one
scene, and per your instruction we do **not** simulate/intercept keyboard input. `NoPlayerControl`
is the correct and complete API-level answer.

**Can temporary overrides be used instead of permanently changing the user's OStim settings?**
✅ **Yes — and that's exactly what we do.** Auto Mode (`StartAutoMode`), input lock
(`NoPlayerControl`), and end-at-orgasm (`Stop` on the orgasm event) are all **per-thread**. We
deliberately **avoid `OSettings.psc`**, which its own header marks *"internal script, not meant
for external use"* and which mutates the player's global settings.

---

## 3. Failure handling matrix

Every failure resolves to a **graceful cancel**: rescue + release the player, stop the quest, no
soft-lock. User-facing cases also fire a short notification (MCM-toggleable).

| Failure | How it's handled | Notifies? |
|---|---|---|
| **OStim busy** (player already in a scene) | `OThread.IsRunning(0)` pre-check → cancel before doing anything. | ✅ "Another scene is already active — recovering." |
| **OStim too old** | Version gate `SKSE.GetPluginVersion("OStim") < 7.3.1`. | ✅ "OStim update required for defeat scenes." |
| **No compatible animation** | `OThreadBuilder.Start` returns `-1` (after a follower-included retry). | ✅ "No compatible scene could start — recovering." |
| **No valid aggressor nearby** | `SelectAggressors()` returns 0. | ✅ "No valid attacker nearby — recovering." |
| **NPC becomes invalid / NPC dies** (mid-scene) | Pre-scene, `IsValidAggressor` excludes dead/unloaded. Mid-scene, OStim ends the thread on an invalid actor → `ostim_thread_end` → normal cleanup; the **watchdog** is the backstop. *No polling added — by design.* | Silent (scene simply ends into the passive window). |
| **Player recovers unexpectedly / scene lost to reload** | `ostim_thread_end` (normal) or the 60 s/120 s **watchdog** forces cleanup. | Silent. |
| **Combat "ends"** | Not a failure for us — we pacify every participant, so combat ending is the intended state, not an error. | N/A |

Design note: we intentionally do **not** poll actor state during the scene. OStim owns the actors
once the thread runs; it tears the thread down on invalid actors, and our event + watchdog catch
that. Adding polling would contradict the mod's event-driven design and add load for no benefit.

---

## 4. Why no custom fade-to-black (recommendation)

A custom fade was considered and **deliberately not added**:
- The defeat scene starts **in place** (aggressors are already next to the downed player), so
  there is very little "pop" to hide — the 0.4 s settle already smooths it.
- A custom fade introduces a real **black-screen-on-failure** risk: if scene init stalls, the
  screen could stay black — directly conflicting with the "never soft-lock" priority.
- OStim performs its own scene-entry/exit transitions.

If you later want a fade, the safe route is the game's `FadeToBlackImod` image-space modifier with
a **guaranteed** fade-back tied to `ostim_thread_start`, exposed as an **opt-in** MCM toggle
(default off). It's a clean follow-up, not a Stage-2 necessity.

---

## 5. Full API reference (every external call OiYield makes)

Verified by reading the actual `.psc` in the install. `[S2]` marks calls added in Stage 2.

### OStim — `OThread` (Data/Scripts/Source/OThread.psc)
| Call | Signature | Why we use it |
|---|---|---|
| `IsRunning` | `bool IsRunning(int ThreadID)` | Watchdog liveness check; **[S2]** `IsRunning(0)` = "is the player already in a scene". |
| `StartAutoMode` `[S2]` | `Function StartAutoMode(int ThreadID)` | Force Auto Mode for our thread via API — no hotkey, no global-setting dependency. |
| `Stop` `[S2]` | `Function Stop(int ThreadID)` | End the scene at orgasm; fires `ostim_thread_end` → normal cleanup. |

### OStim — `OThreadBuilder` (OThreadBuilder.psc)
| Call | Signature | Why |
|---|---|---|
| `Create` | `int Create(Actor[] Actors)` | Start a thread build; `-1` if any actor invalid. |
| `SetDominantActors` | `Function SetDominantActors(int, Actor[])` | Mark the aggressors as the dominant side. |
| `NoPlayerControl` | `Function NoPlayerControl(int)` | Per-scene input lock (the "." answer). |
| `SetStartingAnimation` | `Function SetStartingAnimation(int, string)` | Use a tag-matched starting animation. |
| `SetMetadataCSV` | `Function SetMetadataCSV(int, string)` | Tag the thread as ours (`OStimDefeat`). |
| `Start` | `int Start(int BuilderID)` | Start the thread; returns ThreadID or `-1`. |

### OStim — `OLibrary`
| Call | Signature | Why |
|---|---|---|
| `GetRandomSceneWithAnySceneTagCSV` | `string GetRandomSceneWithAnySceneTagCSV(Actor[], string)` | Pick a starting animation from our tags; `""` = let OStim choose. |

### OStim — mod events (Data/SKSE/Plugins/OStim/list of mod events.txt)
| Event | Handler signature | Why |
|---|---|---|
| `ostim_thread_end` | `(string, string Json, float ThreadID, Form)` | Normal end-of-scene → passive window. |
| `ostim_thread_start` `[S2]` | `(string, string StrArg, float ThreadID, Form)` | Fire `StartAutoMode` once the thread is live. |
| `ostim_actor_orgasm` `[S2]` | `(string, string SceneID, float ThreadID, Form Sender)` | End the scene at orgasm. |

### Acheron (Data/Source/Scripts/Acheron.psc)
| Call | Why |
|---|---|
| `PacifyActor(Actor)` / `ReleaseActor(Actor)` | Take aggressors out of / back into combat. |
| `RescueActor(Actor, bool)` | Leave bleedout while staying pacified (`false` = don't release). |
| `IsDefeated(Actor)` | Confirm/repair player state on exit paths. |
| `GetRaceType(Actor)` | Human filter (free creature exclusion). |
| `GetFollowers()` | Optional defeated-follower participant. |

### Vanilla / SKSE
| Call | Why |
|---|---|
| `SKSE.GetPluginVersion("OStim")` | Version gate (needs 7.3.1+ / `0x07030010`). |
| `Game.FindRandomActorFromRef(ObjectReference, float)` | Sample nearby actors for aggressor selection. |
| `Actor.IsHostileToActor / HasKeyword / IsDead / Is3DLoaded / IsPlayerTeammate` | Aggressor eligibility filter. |
| `Debug.Notification(string)` `[S2]` | Player-facing graceful-cancel notices (toggle-gated). |
| `Debug.Trace(string [,int])` | Papyrus log (debug toggle-gated, plus two always-on warnings). |
| `RegisterForSingleUpdate / RegisterForModEvent / UnregisterForModEvent` | Event-driven timing & subscriptions. |

### Deliberately NOT used
- **`OSettings.psc`** — internal, mutates global user settings. We use per-thread overrides instead.
- **Any simulated key input** — per your instruction; `NoPlayerControl` + `StartAutoMode` replace it.

---

## 6. What to test in-game (throwaway save)
1. Set OStim's **global** auto-mode **OFF**, then trigger a defeat with OiYield's "Scene plays
   automatically" **ON** → the scene should still advance by itself (proves the API force works).
2. With "End scene at orgasm" **ON** → the scene should end shortly after the first orgasm, then
   the passive window begins.
3. Force a cancel (e.g. no valid target) → you should see a brief notification and recover
   normally, no soft-lock.
4. Toggle "Show notifications" **OFF** → cancels are silent.
5. Confirm the two new options appear in the MCM (the menu version bumped to 2, so it refreshes).
