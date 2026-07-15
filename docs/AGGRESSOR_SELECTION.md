# OiYield — Aggressor selection (Stage 4)

How OiYield picks the NPC(s) for a defeat scene. Selection is intentionally **filter-based**, not
score-based (see "Why not a scoring system?" at the end).

## The pipeline
On defeat, `SelectAggressors()` samples nearby actors and keeps the valid ones:

1. **How many** — `Max aggressors` (1–3) is the ceiling. With `Randomize aggressor count` on, each
   defeat rolls `1..ceiling`; off → aims for the ceiling. The final number is always capped by how
   many *valid* enemies are actually in range.
2. **Where** — `Game.FindRandomActorFromRef(player, ScanRadius)` returns one random actor within the
   **scan radius** per call; OiYield samples repeatedly (bounded by a 12-miss cap so a sparse area
   can't loop forever) until it has enough or runs out.
3. **Validity** — each candidate must pass every check in `IsValidAggressor()` below.

## Validity filters (`IsValidAggressor`)
A candidate is rejected if **any** of these is true:

| Rejected when… | Why |
|---|---|
| It is the player, dead, or not 3D-loaded | Can't be an attacker |
| Not hostile to the player | Only actual enemies join |
| Already Acheron-defeated, or a player teammate/follower | Don't grab allies or the already-downed |
| **Summoned / reanimated / commanded** (`IsCommandedActor()`) | *New in Stage 4.* A conjured thrall or a Dead-Thrall zombie is a "Human" race type and would otherwise slip in |
| **Essential / plot-critical** (`ActorBase.IsEssential()`) | *New in Stage 4.* Skyrim has no reliable "boss" flag; essential is the closest honest proxy for "an NPC you shouldn't drag into a defeat scene" (quest-givers, etc.) |
| Not Acheron race type `"Human"` | Excludes creatures/undead/automatons (checked last — it's the most expensive, external call) |

If nothing valid is found, OiYield recovers neutrally (no scene) — the same safe fallback as every
other guard.

## Setting: Aggressor scan radius (MCM, General)
- Range **512–4096** game units, default **2048** (~30 m, the engine's default reach).
- Lower → only very close enemies are eligible. Higher → reaches farther across the fight.
- Does **not** change the count — that's still `Max aggressors` + `Randomize` + who's actually valid.

## Deliberately NOT implemented in Stage 4 (and why)
Stage 4's brief listed several ranking ideas. Kept lean:
- **Prefer last attacker** — needs real hit-tracking infrastructure (an `OnHit` alias/script) to be
  reliable, and the user flagged it as buggy; selection already works well. Deferred.
- **Prefer strongest enemy** — low value ("might be useless"); "strongest" is ill-defined.
- **Ignore bosses** — no reliable engine flag exists; the essential + human-race filters cover the
  honest, script-visible cases.
- **Ignore NPCs already animating** — our candidates are *hostile combatants*, who by definition
  aren't sitting/in furniture/in an OStim scene, so this would add an (unverified) API call for
  near-zero benefit.

### Why not a scoring system?
A scoring/ranking system's entire payoff is *ranking* — preferring some candidates over others. The
only two "prefer" rules on the table (last attacker, strongest) are the ones deliberately dropped
above, so ranking currently buys nothing, while random-among-valid gives welcome **variety**.
Selection stays a set of cheap, independently-readable **filters**. If a concrete "prefer X" need
appears later, `IsValidAggressor` is a clean seam to grow into a scored `ScoreAggressor` then —
without paying for the machinery now.

*API note: `IsCommandedActor` (Actor), `GetActorBase` (Actor→ActorBase), and `IsEssential`
(ActorBase) were verified against the game's own `Actor.psc` / `ActorBase.psc` before use.*
