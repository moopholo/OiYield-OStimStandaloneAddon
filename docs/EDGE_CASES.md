# OiYield — Edge cases & reliability audit (Stage 3)

> Goal: be reliable in real gameplay. Every "do not trigger" case below was checked against
> the **actual** Papyrus API in the install — if a check couldn't be done with a real function
> that also won't misfire on the normal defeat state, it is documented honestly rather than
> faked. No keyboard input is ever simulated.

Remember the architecture: OiYield is an **Acheron consequence**. It only runs *after* Acheron
has already put the player into a defeat (bleedout). So "do not trigger if X" means: when our
`Begin()` runs (0.5 s after the quest starts), if the player is in state X we **recover
neutrally** (rescue + release, no scene, no soft-lock) instead of forcing a broken scene.

---

## 1. "Do not trigger" conditions

Implemented as a single pre-flight guard, `UnsafeStateReason()` in `OStimDefeat_Main.psc`, run
before any actor is touched. It returns a short reason (shown as a notification) or `""`.

| Condition | Status | How |
|---|---|---|
| **Another OStim scene active** | ✅ Guarded | `OThread.IsRunning(0)` — the player thread is always id 0. |
| **Player mounted** | ✅ Guarded | `Actor.IsOnMount()`. |
| **Player flying** | ✅ Guarded | `Actor.IsFlying()` (real vanilla function — also catches a flying mount / dragon and flying-mod states). |
| **Player in killmove** | ✅ Guarded | `Actor.IsInKillMove()`. Acheron normally ignores killmoves, but this defends against **killmove-fix mods** (e.g. [Killmove Fixes](https://www.nexusmods.com/skyrimspecialedition/mods/140398)) where a killmove may not kill and the player survives into a defeat. |
| **Player already in an animation** (furniture / sitting) | ✅ Partly guarded | `Actor.GetSitState() != 0` catches furniture/sitting/sleeping. Arbitrary third-party paired animations have no universal detection in vanilla Papyrus; OStim's own actor validation + our watchdog catch the rest. |
| **Menu mode** | ✅ Guarded | `Utility.IsInMenuMode()`. |
| **Dialogue** | ✅ Best-effort | Covered by `IsInMenuMode()`. A dedicated `UI.IsMenuOpen("Dialogue Menu")` check was **not** used because the `UI` script source isn't present to compile against — and being in dialogue during a combat bleedout is extremely unlikely. |
| **Teleporting / mid-load** | ✅ Guarded | `ObjectReference.Is3DLoaded()` is false while the player is still loading in. |
| **Player swimming** | ⚠️ Not guarded (honest) | **There is no vanilla `IsSwimming()` function.** Rather than depend on a fragile animation-variable hack, we rely on the fact that a scene in deep water will fail to start → `-1` → neutral recovery. Being defeated mid-swim is a very rare combat situation. |
| **Player ragdolled unexpectedly** | ⚠️ Not separable (honest) | The defeat state **is** a controlled bleedout/ragdoll owned by Acheron, so `IsBleedingOut()` is *always* true here and can't distinguish "unexpected" ragdoll. If the player truly can't be posed, OStim fails the scene → neutral recovery. |
| **A scripted quest scene running** | ⚠️ Partial (honest) | No reliable global "is a quest scene playing" check exists. A movement-controls test (`Game.IsMovementControlsEnabled()`) was **rejected** because Acheron's bleedout may itself disable movement, which would make OiYield *never* trigger. Practically covered by the OStim-busy and menu guards. |

### Why some checks were deliberately left out
Two APIs would have *looked* thorough but would have broken the mod:
- `IsBleedingOut()` — true for every OiYield trigger (that's the defeat), so guarding on it = never trigger.
- `Game.IsMovementControlsEnabled()` — may be false during Acheron's own bleedout, same problem.

Being reliable means **not** adding a guard that misfires on the normal path. Those are documented
here instead of shipped.

---

## 2. After the scene — restoration audit

| Requirement | Status | How |
|---|---|---|
| **Controls restored** | ✅ | We never call `DisablePlayerControls` ourselves. `NoPlayerControl` is a per-thread OStim flag that OStim clears when its scene ends — nothing for us to restore. (This is also why we skipped custom fades: no black-screen state to get stuck in.) |
| **AI packages resume** | ✅ | Every participant is `Acheron.ReleaseActor`-ed on **every** completion/abort path, which returns them to normal AI/combat. |
| **Camera restored** | ✅ | OStim owns and restores the scene camera; we never touch it. |
| **Combat state restored** | ✅ | Pacify → Release with an intentional passive window (`PassiveDuration`), after which hostility resumes. This is by design, not a leak. |
| **Prevent instant retriggering** | ✅ New | Configurable **retrigger cooldown** (below). |

---

## 3. Retrigger cooldown (new configurable feature)

- **MCM:** *Retrigger cooldown* slider, 0–300 s (5 s steps), default **5 s** (0 = off).
- **Behaviour:** after a defeat scene **completes** (`FinishAndStop`), we stamp
  `LastDefeatRealTime`. If another defeat starts within the cooldown, `OnCooldown()` returns true
  and OiYield recovers neutrally instead of starting a second scene back-to-back.
- **Only completed scenes arm it** — a neutral recovery (no scene) does **not** start a cooldown,
  so a failed attempt never locks you out of a real one.
- **Save/reload clears it** — the real-time clock resets each session, so `now < last` is treated
  as "expired." Documented in the MCM tooltip; harmless.
- **Where it's stored:** on the always-running MCM quest (never stopped), so the value reliably
  survives between the Main quest's stop/start cycles.

*Alternative considered:* Acheron's YAML `Cooldown:` field would stop Acheron from even picking
OiYield for a period. We chose the in-script cooldown instead because it's **MCM-configurable at
runtime** and keeps a single source of truth. The YAML field remains `0`.

---

## 4. Cleanup-path audit (every abort verified)

Every path that can end a defeat leaves the game clean — player rescued **and** released, all
aggressors released, all OStim event registrations cleared, quest stopped. No soft-lock.

| Path | Player | Aggressors | Events | Quest |
|---|---|---|---|---|
| Normal end (`FinishAndStop`) | rescue-if-defeated + release | released | unregistered (in `OnSceneOver`) | Stop |
| Scene failed `-1` | via `Recover` | released (explicit + defensive) | unregistered | Stop |
| Any pre-flight bail (disabled / old OStim / unsafe state / cooldown / no aggressor) | via `Recover` | none pacified yet + defensive release | never registered | Stop |
| Scene lost to reload / never-ends | watchdog → `OnSceneOver` → `FinishAndStop` | released | unregistered | Stop |

**Hardening added in Stage 3:**
- `Recover()` now calls `ReleaseAggressors()` as a **defensive catch-all**, so even a future code
  path that pacified actors before aborting can't leave them stuck.
- `ReleaseAggressors()` is now **None-safe** (returns immediately if no aggressors were ever
  selected), so that catch-all is always safe to call.
- `OnInit()` still fully resets state and clears all scene-event registrations on every start.

---

## 5. New/changed API this stage
| Call | Source (verified) | Use |
|---|---|---|
| `Actor.IsOnMount()` | Actor.psc | mounted guard |
| `Actor.IsFlying()` | Actor.psc | flying guard |
| `Actor.IsInKillMove()` | Actor.psc | killmove guard |
| `Actor.GetSitState()` | Actor.psc | furniture guard (`!= 0`) |
| `ObjectReference.Is3DLoaded()` | ObjectReference.psc | mid-load guard |
| `Utility.IsInMenuMode()` | Utility.psc | menu guard |
| `Utility.GetCurrentRealTime()` | Utility.psc | cooldown timing |

*Confirmed absent (not used):* `Actor.IsSwimming` (does not exist), `UI.IsMenuOpen` (no source to
compile against). See §1 for how those cases are handled instead.

---

## 6. What to test in-game
1. **Cooldown:** get defeated → scene → recover; immediately provoke another defeat within the
   cooldown (default 5 s) → you should recover neutrally with "Still recovering from the last
   encounter." Wait past the cooldown → a real scene again.
2. **Mounted:** get defeated while on horseback (if you can arrange it) → neutral recovery with a
   "you were mounted" notice, no broken scene.
3. **MCM:** the new *Retrigger cooldown* slider appears (menu version bumped to 3).
4. Normal defeats still behave exactly as before when none of the guards apply.
