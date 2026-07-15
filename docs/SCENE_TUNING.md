# OiYield — Scene variety, pacing & endings

How OiYield controls scene size and how a defeat scene ends.

> **History note:** an experimental "rounds mode" (scene continues until the *player* orgasms,
> restarting with a new group on each attacker orgasm, with arousal carried across restarts) was
> built, tested, and then **removed by design** (2026-07-07). OStim has no "swap actors mid-scene"
> API, so every round was a full scene stop + restart — and testing showed each restart was a fresh
> chance for things to go wrong (failed restarts on some group sizes, arousal-carry anomalies, and
> error storms in *other* OStim addons reacting to the extra scene churn). A smaller, solid mod
> beats a bigger fragile one. The removal also let the MCM shrink back to one simple toggle.

---

## Aggressor count
- **Randomize aggressor count** (default on): "Max aggressors" is a **ceiling**; each defeat rolls
  `1..Max`. Off → aims for the maximum. Final count is still capped by nearby eligible enemies.

## "Scene ends on" (3-way, v14)
Replaces the old single "End at first orgasm" toggle. Choose which orgasm ends a defeat scene:
- **Player orgasm** (default): aggressor climaxes are **ignored**; the scene continues until *you*
  orgasm, then ends after the climax **linger** (below). This is the pre-Stage-4 stable behaviour,
  minus the removed rounds churn.
- **First orgasm (anyone):** ends at the first climax of anyone (+ linger). The former default.
- **OStim / manual (never force):** OiYield doesn't force an ending — OStim's own end-on-orgasm
  setting, or your `.` hotkey, ends the scene.

> In **Player orgasm** mode you can always force-end a scene yourself with OStim's `.` hotkey if you
> never climax (e.g. an arousal setup that stalls). (The old Scene-timeout cap was removed 2026-07-09.)

### Why keep OiYield's own ending at all, if OStim has "end scene on orgasm"?
Because OStim's setting is **global and permanent** — it changes how *all* your OStim scenes end,
including consensual ones. OiYield's setting affects **defeat scenes only** and never touches your
OStim settings (the project rule since Stage 2: temporary overrides, not permanent settings
changes). It also adds the linger, and — crucially — lets OiYield **own the scene teardown**.

### ⚠ Interaction with OStim's own setting (this is the CTD-relevant one)
If OStim's own "end scene on orgasm" is **on**, OStim hard-stops the thread the instant anyone
orgasms — before OiYield's linger can play, and while OStim may still be mid-animation-transition.
That teardown-mid-transition is exactly what trips OStim's **align-menu crash** (`AlignMenu::
LoadCurrentAlignment` → `Thread::getActorAlignment` on a freed thread — see the 2026-07-08 crash
analysis in PROJECT_STATE.md). OiYield's own ending is gentle: it **pauses auto mode → lingers →
then stops**, so nothing is mid-transition at teardown. **Recommendation (reinforced):** turn OStim's
own "end scene after … orgasm" **off** (OStim MCM → Orgasms) and let OiYield control defeat endings.

## Orgasm linger
- **Orgasm linger** slider (0–15 s, default 5), used in Player-orgasm and First-orgasm modes: lets the
  climax play before ending instead of cutting abruptly. (No effect if OStim's own end-on-orgasm
  is on — see above.)
- **Auto Mode is paused for the linger window.** In a hands-off (auto mode) defeat, OStim would
  otherwise keep navigating and could advance into a *fresh* animation right after the orgasm, which
  then gets chopped when the scene stops. So when the end condition fires, OiYield calls
  `OThread.StopAutoMode` to hold the climax animation in place for the linger, then stops the scene.
  Player-controlled scenes aren't auto-advancing, so nothing is paused there (gated on
  `OThread.IsInAutoMode`).

---

## Testing notes
1. Turn OStim's own "end scene after … orgasm" **off** (OStim MCM → Orgasms), OiYield "Scene ends on"
   = **Player orgasm** → the scene ignores aggressor climaxes and ends shortly after *your* orgasm,
   with the linger letting the climax finish. Watch for `[OStimDefeat] aggressor orgasm ignored -
   waiting for player orgasm` then `orgasm - ending after climax linger` in the Papyrus log.
2. Set **First orgasm** → ends at the first climax of anyone (+ linger).
3. Set **OStim / manual** → OiYield never forces an end; OStim's own end-on-orgasm or your `.` hotkey ends it.
4. Debug logging on for `[OStimDefeat]` traces. If a defeat reports "no attacker nearby", the new
   `sample …` diagnostic lines show why each nearby actor was rejected (hostile/race/combatState/…).
