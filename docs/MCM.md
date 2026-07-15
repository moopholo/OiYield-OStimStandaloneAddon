# OiYield — MCM reference

The menu is **multi-page**: each category is its own page in the left-hand list. `OStimDefeat_MCM.psc` sets
`Pages = [General, Aggressors, Scenes, Recovery]` and `OnPageReset(page)` renders the matching category.
Menu version is **15** (older saves upgrade automatically — `OnVersionUpdate` re-asserts the page list and mod name).

> **2026-07-09 lean strip-down:** the addon-compatibility framework, invulnerability, experimental-features gate,
> enemy dialogue, and the scene-timeout cap were **removed** to return the mod to a lean, solid core. The mod is now
> two scripts: `OStimDefeat_Main` + `OStimDefeat_MCM`. Removed-feature docs (`COMPATIBILITY.md`, `DIALOGUE.md`) are
> kept for reference / possible future **separate** patch mods, but none of it ships in the core mod.

## Category map

### General
| Option | Setting | Default | Notes |
|---|---|---|---|
| Enable mod | `ModEnabled` | on | Master switch; off = neutral recovery only. |
| Cooldown | `CooldownAfterDefeat` | 5 s | No new scene within this window after one finishes. 0 = off. |
| Notifications | `ShowNotifications` | on | Brief message when a defeat is skipped. |
| Debug mode | `DebugLogging` | off | `[OStimDefeat]` Papyrus-log traces (incl. the no-attacker diagnostic). |

### Aggressors
| Option | Setting | Default | Notes |
|---|---|---|---|
| Detection radius | `ScanRadius` | 2048 | How far to look for enemies (512–4096). |
| Max participants | `MaxAggressors` | 1 | Ceiling of aggressors (1–3). |
| Participant randomization | `RandomizeAggressors` | on | Roll 1..Max each defeat. |
| Defeated follower may join | `FollowerParticipation` | off | A downed human follower can be added. |

### Scenes
| Option | Setting | Default | Notes |
|---|---|---|---|
| Auto mode | `AutoMode` | on | Hands-off, forced OStim Auto Mode. |
| Aggressive animations | `AggressiveAnimations` | on | Picks the **opening** animation from `forced,aggressive` tags. Off = OStim chooses the start freely. Auto mode navigates all animations after that regardless; falls back to OStim's choice if no aggressive animation is installed. |
| Scene ends on | `SceneEndMode` | Player orgasm | How OiYield ends the scene: `1` **Player orgasm** (default — aggressor climaxes ignored, scene runs until *you* climax), `0` **First orgasm** (anyone), `2` **OStim / manual** (OiYield never forces the end; OStim's own end-on-orgasm or your `.` hotkey ends it). Modes 0/1 use the linger. **For OiYield to control the ending, turn OStim's own "end scene on orgasm" OFF.** |
| Orgasm linger | `OrgasmLinger` | 5 s | Hold the climax before ending (modes 0/1). |

### Recovery
| Option | Setting | Default | Notes |
|---|---|---|---|
| Passive period | `PassiveDuration` | 5 s | Enemies stay passive this long after the scene, before hostility resumes. |
| Restore health | `RestoreHealth` | on | Full-heal Health when the scene ends, so you aren't near death when enemies re-engage. |
| Restore stamina | `RestoreStamina` | on | Full-restore Stamina when the scene ends. |

## Ending behaviour (in `OStimDefeat_Main`)
- **Scene ends on** — `OnOStimActorOrgasm` branches on `SceneEndMode`: mode 2 ignores all orgasms; mode 1 ends
  only when `akSender == PlayerRef` (aggressor orgasms are logged-and-ignored, scene continues); mode 0 ends on
  the first orgasm of anyone. On the ending orgasm it runs `EndAfterLinger()` — pause Auto Mode → wait the linger
  → `OThread.Stop`. That gentle "pause then stop" (no animation mid-transition at teardown) is what avoids OStim's
  align-menu crash, and it only works when OStim's own end-on-orgasm is off (else OStim hard-stops first).
- **Restore health / stamina** — `RestoreVitals()` runs in `OnSceneOver` (scene end), full-healing via
  `RestoreActorValue(av, GetActorValueMax(av))`. Each independent, gated by its toggle.

## History
- Removed 2026-07-09 (lean strip-down): `EnemyDialogue`, `SceneTimeout`, `Invulnerable`, `ExperimentalFeatures`,
  `AddonCompat`, and the Compatibility page. See `PROJECT_STATE.md` change log for the full rationale.
- The `SceneEndMode` menu (v14) replaced the old `EndAtFirstOrgasm` bool as part of the crash fix.
