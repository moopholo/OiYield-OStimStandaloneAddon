# OStim Defeat — Creation Kit setup guide (click-by-click)

You will do four things: **(A)** compile the scripts, **(B)** build a tiny plugin in the
Creation Kit, **(C)** verify the quest's FormID / set the ESL flag, **(D)** install and test.
Total CK time: about 10 minutes. No quest stages, no aliases, no fragments are needed —
this is one of the simplest possible CK sessions.

---

## A. Compile the scripts (one double-click)

1. Double-click **`build.bat`** in the project folder
   (`C:\skyrim claude mods\OStimDefeat2026`).
2. It should end with **SUCCESS**. If it says COMPILE FAILED, copy the error text to Claude.

What it did: compiled `OStimDefeat_Main.psc` and `OStimDefeat_MCM.psc` and copied them into
the game's `Data\Scripts` (compiled) and `Data\Source\Scripts` (source) folders so the CK can
find them. The SkyUI SDK it compiles against is already in the project (`SDK\SkyUI\`, fetched
from SkyUI's official GitHub).

---

## B. Creation Kit session

### B1. One-time CK setting
Open `C:\Program Files (x86)\Steam\steamapps\common\Skyrim Special Edition\CreationKit.ini`
in Notepad. Under the `[General]` section add this line if it isn't there (needed to load
more than one master at once):

```
bAllowMultipleMasterLoads=1
```

Save and close.

### Resuming a CK session (IMPORTANT if you close and reopen the CK)
If you already saved `OStimDefeat.esp` and are coming back to keep editing:
**File → Data… → tick `OStimDefeat.esp`, then highlight it and click `Set as Active File`,**
then OK. This loads your plugin (its masters auto-load) AND makes every future save go straight
into it with no "Select Target Plugin" prompt. If you skip this, your quests won't appear in the
list (they're inside the plugin you didn't load). Use the Object Window **Filter** box (type
`OStimDefeat`) to find your quests instantly — they sort under "O".

### B2. Load the masters
1. Start **CreationKit.exe** (game folder). Close any warning popups ("Yes to All" is fine —
   warning spam is normal for the CK).
2. **File → Data...** Double-click **Skyrim.esm** and **Acheron.esm** so both show an X.
   Do **not** set an active file. Click **OK** and wait for loading (a few minutes).
   More "Yes to All" on warnings is fine.

### B3. Create the MCM quest
1. In the **Object Window** expand **Character → Quest**. Right-click in the list → **New**.
2. Set **ID**: `OStimDefeatMCM` · **Quest Name**: `OStim Defeat`
3. Make sure **Start Game Enabled** is **CHECKED** and **Run Once** is **UNCHECKED**.
4. Click **OK** to close (a CK quirk: always save a new quest once before adding scripts).
5. Double-click `OStimDefeatMCM` to reopen → **Scripts** tab → **Add** →
   type `OStimDefeat_MCM` → select it → OK. No properties need filling.
6. Click **OK** to close the quest.

### B4. Create the main quest
1. Right-click → **New** again.
2. **ID**: `OStimDefeatMain` · Quest Name can stay empty.
3. **UNCHECK Start Game Enabled** (important — Acheron starts this quest, not the game).
   **Run Once UNCHECKED**.
4. **OK** to close, then reopen → **Scripts** tab → **Add** → `OStimDefeat_Main` → OK.
5. Select the script → **Properties** button. You'll see 4 properties, all showing
   `<<Default>>` in the **Value** column (the middle column is the property TYPE, not its
   value — `<<Default>>` means "not set yet").

   **The "Edit Value" button on the right is unreliable in this CK build. Do this instead:**

   a. Click **Auto-Fill All** (bottom-left). This fills two of them automatically:
      - **PlayerRef** → `PlayerRef 'Player'`
      - **AcheronDefeated** → `AcheronDefeated` keyword
   b. For **ConfigMenuQuest** (type `Quest`): **double-click the row** to open the picker,
      then choose the quest **`OStimDefeatMCM`**.
      (Earlier this property was typed as the MCM script and the CK refused to fill it — the
      script was changed so this is now a plain `Quest`, which the picker handles normally.
      Make sure `build.bat` has been re-run / the updated `.pex` is installed so the CK shows
      `ConfigMenuQuest`, not the old `Config`.)
   c. **AnimationTags** → **leave it as `<<Default>>`**. It has a built-in default of
      `forced,aggressive` in the script; that's intentional and correct.

   End state — the Value column should read:
   | Property | Value |
   |---|---|
   | ConfigMenuQuest | `OStimDefeatMCM` |
   | AcheronDefeated | `AcheronDefeated` |
   | PlayerRef | `PlayerRef 'Player'` |
   | AnimationTags | `<<Default>>` (leave it) |

   If double-clicking **ConfigMenuQuest** shows an empty picker, the `OStimDefeatMCM` quest
   wasn't saved yet: Cancel, confirm it exists in the Quest list, **File → Save**, reopen.
6. **OK**, **OK**.

### B5. Save the plugin
**File → Save**. Name it exactly: **`OStimDefeat.esp`**. Close the CK.

---

## C. FormID check + ESL flag

The Acheron config file (`SKSE\Acheron\Consequences\Hostile\OStimDefeat.yaml`) points to the
main quest by FormID. During your CK session the `OStimDefeatMain` quest was assigned FormID
`06005901`, so its plugin-local ID is **`0x5901`** — the YAML has already been updated to
`0x5901|OStimDefeat.esp` to match. If your CK showed a *different* number in the quest's title
bar, tell Claude and the YAML will be corrected.

**After you save the .esp, just say _"verify my esp"_** in chat. Claude will read
`OStimDefeat.esp` directly, confirm the real quest FormID, and correct the YAML if it differs —
no guessing.

### About the ESL flag (optional)
ESL-flagged plugins require every record's ID to sit in the range `0x800`–`0xFFF`. Your quest
is `0x5901`, which is **outside** that range, so it cannot simply be ESL-flagged as-is.

- **Recommended for now:** leave it as a normal full `.esp`. It works immediately and costs just
  one of your 254 regular plugin slots — negligible.
- **If you want it ESL later:** say *"make it ESL"* and Claude will renumber the quest into the
  ESL range (updating every reference and the YAML together) via a safe, backed-up edit. Do this
  only after the mod is confirmed working as a normal ESP.

---

## D. Install and test

### D1. Install the consequence file
Copy the project's `SKSE` folder into the game's `Data` folder, so this file exists:
```
Data\SKSE\Acheron\Consequences\Hostile\OStimDefeat.yaml
```
(The scripts were already installed by build.bat; the .esp was saved by the CK directly into Data.)
Enable `OStimDefeat.esp` in Vortex's Plugins tab (Vortex will detect it as a new plugin).

### D2. Turn on Papyrus logging (for testing only)
Open `Documents\My Games\Skyrim Special Edition\Skyrim.ini`, and under `[Papyrus]` make sure:
```
[Papyrus]
bEnableLogging=1
bEnableTrace=1
fPostLoadUpdateTimeMS=500.0
```
Logs land in `Documents\My Games\Skyrim Special Edition\Logs\Script\Papyrus.0.log`.

### D3. Make the test roll predictable
Acheron picks ONE consequence per defeat by weight. So our mod is reliably chosen while
testing, open Acheron's MCM → its consequence/event weights page → set **OStim Defeat**
high (e.g. 100) and **Acheron Default** low/0. (If "OStim Defeat" does not appear in that
list after the first game launch, tell Claude — the entry may need to be added to
`Data\SKSE\Acheron\Consequences\Weights.yaml` manually.)

### D4. Test checklist (use a THROWAWAY save)
1. Load a save, check MCM: **OStim Defeat** menu appears with all six options.
   Turn **Debug logging ON**.
2. Find 2-3 human bandits (e.g. coc to a bandit camp via console: `coc RobbersGorge01` -
   any bandit camp works). Let them beat you down (raise difficulty / unequip armor).
3. Expect: bleedout → brief pause → OStim scene with a bandit → scene ends →
   bandits stand around ignoring you for the passive window (default ~5 s) → they turn hostile
   again (a bandit may bark a taunt as they re-engage, if Enemy dialogue is on).
4. While enemies are passive, run away — that's the intended escape window.
5. Save DURING a scene, quit, reload: within ~60 seconds the mod should tidy itself up
   (passive window starts). This tests the watchdog.
6. Check `Papyrus.0.log` for `[OStimDefeat]` lines; send them to Claude if anything looked wrong.

### Troubleshooting quick table
| Symptom | Likely cause |
|---|---|
| MCM never appears | OStimDefeatMCM quest not Start-Game-Enabled, or script not attached |
| Defeat always robs/teleports instead | Weights (D3) — Acheron rolled its own consequence |
| Bleedout forever, nothing happens | YAML FormID mismatch (do step C), or plugin not enabled |
| Scene fails instantly, combat resumes after ~3 s | No matching animations — that's the neutral recovery working as designed; check OStim scene packs |
| CTD opening CK Data dialog | Forgot `bAllowMultipleMasterLoads=1` |
