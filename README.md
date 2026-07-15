# OiYield — an OStim defeat consequence for Acheron

This mod was created using Claude's Opus 4.8 and Fable 5 models. I do not claim ownership of this
mod, so feel free to take it, upload it, or do whatever the fuck you want! This is just a personal
mod that I've decided to share with the community. OiYield is built to be **lightweight and
compatible**. Enjoy!

> - **Plugin file:** `OStimDefeat.esp`
> - **In-game MCM:** **OiYield**
> - **Human NPCs only** (creatures aren't compatible and never will be.)

> ℹ️ **Note for anyone poking at the files:** the internal codename is still `OStimDefeat` — that's
> the plugin name, the script names, and the `[OStimDefeat]` log prefix. **OiYield** is just the
> public name shown in the MCM. Same mod, two names — the internal name is kept unchanged so it
> doesn't break existing saves.

---
## ⚠️ How to know if OiYield is installed in your Skyrim game:
1. "OiYield" MCM is present.
2. "Oi Yield" is present in Acheron's MCM. Set it's weight to 100 so it always happens whenever you're defeated.

## ⚠️ Read this first — recommended OStim Standalone MCM settings

OiYield plays its scene through OStim, so a few of **OStim's own** MCM settings can fight OiYield's
control of the scene. None of these will crash anything, but for the intended hands-off defeat
experience, set them as below. (Open the **OStim** MCM, not the OiYield one.)

1. **"End scene after [actor] orgasm" → OFF.**
   These make OStim end the scene the instant someone climaxes. OiYield has its own **"Scene ends
   on"** setting. If OStim's are left on, OStim ends the scene first and OiYield's orgasm linger
   never plays. Turn them off to let OiYield control the ending.

2. **"Add actors at start" → OFF.**
   If on, every scene opens a prompt asking whether to add more actors. OiYield already chooses an actor amount by a randomized
   number of 1-3.

3. **Auto mode → no change needed.**
   OiYield forces Auto Mode per defeat scene through the API, so defeats run hands-off even if your
   global OStim auto mode is off. Leave it however you like.

4. **Undressing animation**
   During testing, turning on undressing animations at the *start* of a scene
   interrupts some animations. It doesn't break the defeat scene and will fix itself but removes some immersion.

5. **OStim NPC MCM → toggle OFF "no scenes in dungeons, inns etc."**
   Otherwise a defeat may silently refuse to start in those locations. (I turn this off for every
   playthrough anyway.)

6. **Archery Gameplay Overhaul**
   Just a mod I personally use. If you also use it, turn off the setting that adds bleed damage. It risks killing you
   mid-OStim scene which locks combat, needing a full game restart. Take note of this for any other mod that applies
   passive damage.
---

## Requirements
- **Acheron** (the defeat framework — OiYield is an Acheron *consequence*)
- **OStim Standalone** (tested on 7.4.0.3; needs 7.3.1+) and its own requirements
- **OStim Standalone Animation Packs** — OiYield uses any animation pack you have installed
- **SkyUI** (for the MCM)
- **SKSE64** and **Address Library for SKSE Plugins**

---

## Installation
1. Install with a mod manager (Vortex / MO2), the same as any other mod, and enable
   **OStimDefeat.esp**.
2. Launch, open the MCM — you should see the **OiYield** page.
3. **Tell Acheron to use it:** open **Acheron's** MCM and go to the very bottom tab. Give the
   **"OStim Defeat"** consequence a weight so Acheron can pick it when you're defeated. For example,
   setting the weight to 100 makes it trigger 100% of the time you're defeated. Otherwise Acheron's
   default consequence plays out.

**To uninstall:** it's a light, self-contained plugin. Because it goes dormant between defeats, you
can disable it mid-playthrough with minimal fuss, though a clean save is always the safest route for
any script mod.

---

## How it works / how to trigger it
Get defeated by hostile human NPCs while Acheron manages your defeat. If Acheron rolls into the
"OStim Defeat" consequence, OiYield selects one or more nearby attackers, plays the OStim scene,
keeps everyone passive for a short window so you can get up, then hostility resumes. Everything is
tunable in the MCM.

---

## The OiYield MCM (quick tour)
**Four pages.** Every option has an in-game tooltip, so this is just the map:

- **General** — enable mod, cooldown between defeats, on-screen notifications, debug logging.
- **Aggressors** — detection radius, max participants (1–3), randomize the count, whether a defeated
  follower can join.
- **Scenes** — auto mode, aggressive animations (sets the *opening* animation), "Scene ends on"
  (First orgasm / Player orgasm / OStim–manual), orgasm linger.
- **Recovery** — passive period, restore health, restore stamina.


---

## Compatibility (the short version)
OiYield **edits no vanilla records** and runs **no script code when you're not in a defeat**, so its
conflict surface is tiny:

- ✅ **No vanilla record edits / no script replacements** — it won't conflict with overhauls at the
  record level.
- ✅ **Most OStim addons work automatically** — they react to *any* OStim scene through OStim's own
  events, so a OiYield defeat is picked up for free (cum, arousal, etc.).
- ✅ **Custom races / creatures** — simply skipped (human-only by design), never a crash.
- ✅ **Other Acheron consequences** — coexist fine; they just compete in Acheron's weight roll.
- ❌ **Other defeat frameworks** (SexLab Defeat, Death Alternative, Naked Dungeons, Yamete Kudasai,
  Shadow of Skyrim…) — don't stack them. OiYield needs **Acheron to be your only defeat manager**.

---

## Known quirks (not incompatibilities)

- **Occasional opening-frame positioning wobble.** Very rarely, the *very start* of a defeat scene
  can look slightly off — an actor offset a bit, or facing the wrong way for a beat — if OStim aligns
  the scene before your character has fully finished getting up from the downed pose. OStim's own
  alignment normally slides everyone into place within about a second, and it doesn't break the
  scene. It's a brief cosmetic hitch, not a soft-lock. (OiYield already waits a short beat before
  starting the scene specifically to reduce this.)
- **"." hotkey still ends scenes.** OStim's default force-end key is enforced inside OStim itself,
  below what a script can block. OiYield catches it and starts the passive recovery window correctly,
  so it's graceful — just be aware the key still works during a defeat.

---

## For addon authors

OiYield ships its **Papyrus sources** (`Source/Scripts/*.psc`) so you can read the exact API surface.
Here's the honest state of what you can hook **today**:

- **Detect an active defeat (hard dependency).** Master `OStimDefeat.esp` and grab the consequence
  quest `Game.GetFormFromFile(0x5901, "OStimDefeat.esp") as Quest`; `IsRunning()` is true for the
  whole flow (scene **and** the passive recovery window). This is the most reliable "a OiYield defeat
  is happening" signal available right now.
- **Read the settings.** Every MCM option is a public `Auto` property on the `OStimDefeat_MCM` quest
  script — cast the config quest to `OStimDefeat_MCM` and read `PassiveDuration`, `SceneEndMode`,
  etc.
- **Scene role heuristic.** Aggressors are set as the OStim thread's **dominant** actors, and (when
  *Aggressive animations* is on) the opener is picked from `forced,aggressive` scene tags — so an
  aggressive/dominant scene is recognizable, though that isn't unique to OiYield.

**Honest limitation (so you don't chase something that isn't there):** OiYield does **not** currently
send its own mod event, and it does **not** tag the OStim thread with a custom metadata string. So a
*zero-dependency* addon can't cleanly tell an OiYield defeat apart from any other aggressive OStim
scene — you need the hard-dependency quest check above. If there's demand, a `OiYield_SceneStart` /
`OiYield_SceneEnd` mod event plus a thread metadata tag are the natural, cheap additions; open an
issue/comment if you'd use them. *(Any older docs that mention a shipped "OStimDefeat" metadata tag
or a built-in "compatibility framework" are stale — neither is in the current build.)*

---


## Credits & thanks
- **Acheron** by KrisV-777 — the defeat framework this is built on.
- **OStim Standalone** and the OStim community — the scene framework.
- **SkyUI / MCM** and **SKSE** teams.
