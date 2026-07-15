# OiYield — Enemy dialogue (Stage 5)

> ⚠ **REMOVED FROM THE CORE MOD (2026-07-09).** `OStimDefeat_Dialogue.psc` and the `EnemyDialogue` toggle were
> deleted in the lean strip-down. Kept as reference in case dialogue is revisited later (e.g. as an optional
> add-on). Nothing described here ships in the core mod anymore.


Short enemy "barks" at defeat moments, for immersion. Text only, faction-flavoured, randomised.

## What it is
A tiny **dialogue manager** — `Source/Scripts/OStimDefeat_Dialogue.psc` — kept out of the main
flow so lines aren't hardcoded all over. It's a **global-function library**: no quest, no Creation
Kit attachment, no properties to fill. `OStimDefeat_Main` just calls
`OStimDefeat_Dialogue.SayFailure(speaker)` / `.SayRecovery(speaker)`.

## The two moments (only)
Before/after-**scene** dialogue was intentionally left out — it read as creepy. Only combat barks:

| Situation | When it fires | Example |
|---|---|---|
| **Failure** | A defeat that does **not** lead to a scene — the enemy lets you off. Fires on the **retrigger cooldown** and on **"no compatible scene could start."** | *"You're lucky this time."* |
| **Recovery** | Hostility **resuming** after a scene (end of the passive window) — the enemy re-engages. | *"Get back up! The fight isn't over."* |

Nothing fires on the technical aborts (menu open, mid-load, mod disabled, etc.) — only when an enemy
plausibly *chose* to let you go.

## Delivery: text, not voiced
Lines show as on-screen messages (`Debug.Notification`), prefixed with the speaker's name, e.g.
`Bandit: Get out of my sight.` Real spoken dialogue would need CK dialogue-topic records **plus voice
+ lip files per line per faction** — a large CK/ESP burden for a nicety. Text barks are zero-CK and
reliable. (Easy to swap to voiced later if ever wanted; the line pools would carry over.)

## Faction groups
The speaker's faction picks the flavour; a random line from that pool is shown (variety / less
repetition). Groups shipped, with the vanilla faction they key off (all FormIDs verified vs
Skyrim.esm):

| Group | Faction | FormID |
|---|---|---|
| Bandit | BanditFaction | `0001BCC0` |
| Forsworn | ForswornFaction | `00043599` |
| Thalmor | ThalmorFaction | `00039F26` |
| Civil War | CWSonsFaction **or** CWImperialFaction | `0002BF9B` / `0002BF9A` |
| **Generic** | *(fallback — see below)* | — |

**Graceful fallback:** anything not matched — including **vampires, necromancers, warlocks, and
guards** — uses the **Generic** pool. Those four have no single clean vanilla faction to key off, so
they're Generic for now. A missing or renamed faction simply fails to match and falls back to
Generic; it can never break anything.

## Toggle
- **MCM → Scene → "Enemy dialogue"** (default **on**). Off = fully silent.

## Adding a faction later (for maintainers)
1. Give it a new index in `GroupOf()` and match it (`InFac(actor, 0x...)`).
2. Add a case to `FailureLines()` and `RecoveryLines()` for that index.
That's the whole extension surface — the manager is deliberately just group-detect + two line tables.

## Randomisation note
Lines are picked with `Utility.RandomInt` from each pool (5–6 lines). Pools are sized so back-to-back
repeats are uncommon; since a defeat produces at most one bark and `OStimDefeat_Main` resets each
defeat, there's no persistent "last line" tracking (kept stateless/lean). If strict no-immediate-
repeat is ever wanted, it'd need a persistent last-index (e.g. on the always-running MCM quest).
