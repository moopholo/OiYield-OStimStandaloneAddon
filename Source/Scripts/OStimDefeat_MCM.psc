Scriptname OStimDefeat_MCM extends SKI_ConfigBase
{OiYield - MCM. ("OStimDefeat" is the internal codename; "OiYield" is the public brand, set as
 ModName in OnConfigInit and shown in-game. Same mod - see the note atop OStimDefeat_Main.)
 Holds all user settings as plain properties;
 OStimDefeat_Main reads them through its ConfigMenuQuest property (cast to this script).
 Multi-page menu: one page per category (General / Aggressors / Scenes / Recovery),
 SkyUI state-option pattern.}

; ================================================= settings (saved with the game) ================
; --- General ---

bool Property ModEnabled = true Auto
{Master switch. When off, a selected defeat falls back to a neutral recovery.}

int Property CooldownAfterDefeat = 5 Auto
{Seconds after a completed defeat scene during which another defeat will NOT start a new
 scene - it recovers neutrally instead. Prevents instant back-to-back scenes. 0 = off.}

bool Property ShowNotifications = true Auto
{If on, shows a brief on-screen message when a defeat scene is skipped and you recover
 normally, so it is never a mystery why nothing happened.}

bool Property DebugLogging = false Auto
{Writes [OStimDefeat] lines to the Papyrus log.}

; --- Aggressors ---

int Property ScanRadius = 2048 Auto
{How far (in game units) OiYield looks for nearby enemies when a defeat starts. ~2048 is the
 default engine reach (~30 m). Lower it to only involve very close enemies; raise it to reach
 farther. The final count is still limited by how many valid enemies are actually in range.}

int Property MaxAggressors = 1 Auto
{How many aggressors may join the scene (1-3). More than 2 rarely has animations.}

bool Property RandomizeAggressors = true Auto
{If on, each defeat uses a random number of aggressors between 1 and Max aggressors,
 instead of always aiming for the maximum.}

bool Property FollowerParticipation = false Auto
{If on, one defeated human follower may be included in the scene.}

; --- Scenes ---

bool Property AutoMode = true Auto
{If on, the scene is forced into OStim Auto Mode via the API (no hotkey) and the player
 has no scene controls - a hands-off defeat. If off, normal OStim player controls apply.}

bool Property AggressiveAnimations = true Auto
{If on, OiYield picks the scene's STARTING animation from your aggressive/forced OStim animations,
 fitting a defeat. If off, OStim chooses the opening animation freely (any type). Either way, once
 the scene is running OStim's Auto Mode navigates your installed animations on its own - this only
 sets the opener. If you have no aggressive animations installed, OStim picks the start regardless.}

int Property SceneEndMode = 1 Auto
{How OiYield ends a defeat scene:
 0 = at the first orgasm of ANYONE; 1 = only when the PLAYER orgasms (aggressor orgasms are ignored
 and the scene continues); 2 = OiYield never forces the end (OStim's own end-on-orgasm, or your "." hotkey, decides).
 Modes 0 and 1 use the "Orgasm linger" below. Only affects defeat scenes; your global OStim settings are untouched.
 For OiYield to control the ending (and for linger to work) turn OFF OStim's own "end scene on orgasm" settings.}

int Property OrgasmLinger = 5 Auto
{Used when "Scene ends on" is First orgasm or Player orgasm: seconds to let the climax play before the
 scene ends, so it does not cut off abruptly. NOTE: OStim's OWN "end scene on orgasm" setting, if on, ends
 the scene first - turn it off in OStim's MCM if you want OiYield to control the ending.}

; --- Recovery ---

float Property PassiveDuration = 5.0 Auto
{Seconds enemies stay passive after the scene before hostility resumes.}

bool Property RestoreHealth = true Auto
{If on, fully restores your Health when a defeat scene ends, so you are not left near death
 when the enemies turn hostile again.}

bool Property RestoreStamina = true Auto
{If on, fully restores your Stamina when a defeat scene ends.}

; --- internal (not a user setting) ---

float Property LastDefeatRealTime = 0.0 Auto Hidden
{Internal - NOT a user setting. Real-time stamp of the last completed defeat scene, used by
 the retrigger cooldown. Kept on this menu quest because it is always running (never stopped),
 so the value survives between defeats reliably.}

; ================================================================= config =========================

int Function GetVersion()
    return 15
EndFunction

Event OnConfigInit()
    ModName = "OiYield"
    SetupPages()
EndEvent

Event OnVersionUpdate(int aiNewVersion)
    ; Re-assert the menu name and the category page list on every upgrade (older saves had a single page).
    OnConfigInit()
    If aiNewVersion == 14
        ; v14 replaced the old "End at first orgasm" toggle with the 3-way "Scene ends on" mode.
        ; Default upgrading saves to "Player orgasm" - the requested, most stable ending path.
        SceneEndMode = 1
    EndIf
EndEvent

Function SetupPages()
    Pages = new String[4]
    Pages[0] = "General"
    Pages[1] = "Aggressors"
    Pages[2] = "Scenes"
    Pages[3] = "Recovery"
EndFunction

Event OnPageReset(string page)
    SetCursorFillMode(TOP_TO_BOTTOM)

    If page == "Aggressors"
        AddHeaderOption("Aggressors")
        AddSliderOptionST("ST_SCANRADIUS", "Detection radius", ScanRadius as float, "{0}")
        AddSliderOptionST("ST_MAXAGG", "Max participants", MaxAggressors as float, "{0}")
        AddToggleOptionST("ST_RANDAGG", "Participant randomization", RandomizeAggressors)
        AddToggleOptionST("ST_FOLLOWER", "Defeated follower may join", FollowerParticipation)

    ElseIf page == "Scenes"
        AddHeaderOption("Scenes")
        AddToggleOptionST("ST_AUTOMODE", "Auto mode", AutoMode)
        AddToggleOptionST("ST_AGGRANIM", "Aggressive animations", AggressiveAnimations)
        AddMenuOptionST("ST_ENDMODE", "Scene ends on", EndModeLabel())
        AddSliderOptionST("ST_LINGER", "Orgasm linger", OrgasmLinger as float, "{0} s")

    ElseIf page == "Recovery"
        AddHeaderOption("Recovery")
        AddSliderOptionST("ST_PASSIVE", "Passive period", PassiveDuration, "{0} s")
        AddToggleOptionST("ST_HEALTH", "Restore health", RestoreHealth)
        AddToggleOptionST("ST_STAMINA", "Restore stamina", RestoreStamina)

    Else
        ; "" (first open) or "General"
        AddHeaderOption("General")
        AddToggleOptionST("ST_ENABLED", "Enable mod", ModEnabled)
        AddSliderOptionST("ST_COOLDOWN", "Cooldown", CooldownAfterDefeat as float, "{0} s")
        AddToggleOptionST("ST_NOTIFY", "Notifications", ShowNotifications)
        AddToggleOptionST("ST_DEBUG", "Debug mode", DebugLogging)
    EndIf
EndEvent

string Function EndModeLabel()
    ; Short value shown next to "Scene ends on". Defaults to Player orgasm for mode 1 or anything unexpected.
    If SceneEndMode == 0
        return "First orgasm"
    ElseIf SceneEndMode == 2
        return "OStim / manual"
    EndIf
    return "Player orgasm"
EndFunction

string[] Function EndModeOptions()
    string[] opts = new String[3]
    opts[0] = "First orgasm (anyone)"
    opts[1] = "Player orgasm"
    opts[2] = "OStim / manual (never force)"
    return opts
EndFunction

; ================================================================= states =========================
; ----- General -----

State ST_ENABLED
    Event OnSelectST()
        ModEnabled = !ModEnabled
        SetToggleOptionValueST(ModEnabled)
    EndEvent
    Event OnDefaultST()
        ModEnabled = true
        SetToggleOptionValueST(ModEnabled)
    EndEvent
    Event OnHighlightST()
        SetInfoText("Master switch. When off, Acheron may still pick this consequence but it will only do a neutral recovery. You can also lower its weight in Acheron's own settings.")
    EndEvent
EndState

State ST_COOLDOWN
    Event OnSliderOpenST()
        SetSliderDialogStartValue(CooldownAfterDefeat as float)
        SetSliderDialogDefaultValue(5.0)
        SetSliderDialogRange(0.0, 300.0)
        SetSliderDialogInterval(5.0)
    EndEvent
    Event OnSliderAcceptST(float value)
        CooldownAfterDefeat = value as int
        SetSliderOptionValueST(value, "{0} s")
    EndEvent
    Event OnDefaultST()
        CooldownAfterDefeat = 5
        SetSliderOptionValueST(CooldownAfterDefeat as float, "{0} s")
    EndEvent
    Event OnHighlightST()
        SetInfoText("After a defeat scene finishes, another defeat within this many seconds will recover you neutrally instead of starting a new scene - preventing instant back-to-back scenes. Set to 0 to disable. A save/reload also clears the cooldown.")
    EndEvent
EndState

State ST_NOTIFY
    Event OnSelectST()
        ShowNotifications = !ShowNotifications
        SetToggleOptionValueST(ShowNotifications)
    EndEvent
    Event OnDefaultST()
        ShowNotifications = true
        SetToggleOptionValueST(ShowNotifications)
    EndEvent
    Event OnHighlightST()
        SetInfoText("On: shows a brief on-screen message when a defeat scene is skipped (for example no compatible animation, or OStim already busy) and you recover normally, so the reason is never a mystery. Off: silent recovery.")
    EndEvent
EndState

State ST_DEBUG
    Event OnSelectST()
        DebugLogging = !DebugLogging
        SetToggleOptionValueST(DebugLogging)
    EndEvent
    Event OnDefaultST()
        DebugLogging = false
        SetToggleOptionValueST(DebugLogging)
    EndEvent
    Event OnHighlightST()
        SetInfoText("Writes detailed [OStimDefeat] messages to the Papyrus log (Documents\\My Games\\Skyrim Special Edition\\Logs\\Script\\Papyrus.0.log).")
    EndEvent
EndState

; ----- Aggressors -----

State ST_SCANRADIUS
    Event OnSliderOpenST()
        SetSliderDialogStartValue(ScanRadius as float)
        SetSliderDialogDefaultValue(2048.0)
        SetSliderDialogRange(512.0, 4096.0)
        SetSliderDialogInterval(256.0)
    EndEvent
    Event OnSliderAcceptST(float value)
        ScanRadius = value as int
        SetSliderOptionValueST(value, "{0}")
    EndEvent
    Event OnDefaultST()
        ScanRadius = 2048
        SetSliderOptionValueST(ScanRadius as float, "{0}")
    EndEvent
    Event OnHighlightST()
        SetInfoText("How far (in game units) OiYield looks for nearby enemies to pull into a defeat scene. ~2048 is the default engine reach (about 30 metres). Lower it to only involve very close enemies; raise it to reach farther. The final number of aggressors is still limited by how many valid enemies are actually in range.")
    EndEvent
EndState

State ST_MAXAGG
    Event OnSliderOpenST()
        SetSliderDialogStartValue(MaxAggressors as float)
        SetSliderDialogDefaultValue(1.0)
        SetSliderDialogRange(1.0, 3.0)
        SetSliderDialogInterval(1.0)
    EndEvent
    Event OnSliderAcceptST(float value)
        MaxAggressors = value as int
        SetSliderOptionValueST(value, "{0}")
    EndEvent
    Event OnDefaultST()
        MaxAggressors = 1
        SetSliderOptionValueST(MaxAggressors as float, "{0}")
    EndEvent
    Event OnHighlightST()
        SetInfoText("Upper limit of aggressors in the scene. The actual number depends on nearby eligible enemies and installed animations.")
    EndEvent
EndState

State ST_RANDAGG
    Event OnSelectST()
        RandomizeAggressors = !RandomizeAggressors
        SetToggleOptionValueST(RandomizeAggressors)
    EndEvent
    Event OnDefaultST()
        RandomizeAggressors = true
        SetToggleOptionValueST(RandomizeAggressors)
    EndEvent
    Event OnHighlightST()
        SetInfoText("On: each defeat picks a random number of aggressors between 1 and 'Max participants'. Off: it always aims for the maximum. The final count is still limited by nearby eligible enemies and installed animations.")
    EndEvent
EndState

State ST_FOLLOWER
    Event OnSelectST()
        FollowerParticipation = !FollowerParticipation
        SetToggleOptionValueST(FollowerParticipation)
    EndEvent
    Event OnDefaultST()
        FollowerParticipation = false
        SetToggleOptionValueST(FollowerParticipation)
    EndEvent
    Event OnHighlightST()
        SetInfoText("If a human follower was also defeated, they may be added to the scene. If no scene can start with the follower included, it retries without them.")
    EndEvent
EndState

; ----- Scenes -----

State ST_AUTOMODE
    Event OnSelectST()
        AutoMode = !AutoMode
        SetToggleOptionValueST(AutoMode)
    EndEvent
    Event OnDefaultST()
        AutoMode = true
        SetToggleOptionValueST(AutoMode)
    EndEvent
    Event OnHighlightST()
        SetInfoText("On: the scene is forced into OStim Auto Mode through the API (no key press needed) and the player has no control, fitting a defeat. Off: normal OStim player controls. This only affects defeat scenes; your global OStim settings are untouched.")
    EndEvent
EndState

State ST_AGGRANIM
    Event OnSelectST()
        AggressiveAnimations = !AggressiveAnimations
        SetToggleOptionValueST(AggressiveAnimations)
    EndEvent
    Event OnDefaultST()
        AggressiveAnimations = true
        SetToggleOptionValueST(AggressiveAnimations)
    EndEvent
    Event OnHighlightST()
        SetInfoText("On: OiYield picks the scene's STARTING animation from your aggressive/forced OStim animations, fitting a defeat. Off: OStim chooses the opening animation freely (any type). Either way, once the scene is running OStim's Auto Mode navigates your installed animations on its own - this only sets the opener. If you have no aggressive animations installed, OStim picks the start regardless.")
    EndEvent
EndState

State ST_ENDMODE
    Event OnMenuOpenST()
        SetMenuDialogStartIndex(SceneEndMode)
        SetMenuDialogDefaultIndex(1)
        SetMenuDialogOptions(EndModeOptions())
    EndEvent
    Event OnMenuAcceptST(int index)
        SceneEndMode = index
        SetMenuOptionValueST(EndModeLabel())
    EndEvent
    Event OnDefaultST()
        SceneEndMode = 1
        SetMenuOptionValueST(EndModeLabel())
    EndEvent
    Event OnHighlightST()
        SetInfoText("When OiYield ends a defeat scene. 'Player orgasm' (recommended): the scene continues until YOU orgasm - aggressor orgasms are ignored - then ends after the linger. 'First orgasm': ends at the first orgasm of anyone. 'OStim / manual': OiYield never forces the end; OStim's own end-on-orgasm setting or your '.' hotkey ends it. IMPORTANT: for OiYield to control the ending and for the linger to work, turn OFF OStim's own 'end scene on orgasm' settings in the OStim MCM. Tip: in 'Player orgasm' mode you can always force-end a scene yourself with OStim's '.' hotkey.")
    EndEvent
EndState

State ST_LINGER
    Event OnSliderOpenST()
        SetSliderDialogStartValue(OrgasmLinger as float)
        SetSliderDialogDefaultValue(5.0)
        SetSliderDialogRange(0.0, 15.0)
        SetSliderDialogInterval(1.0)
    EndEvent
    Event OnSliderAcceptST(float value)
        OrgasmLinger = value as int
        SetSliderOptionValueST(value, "{0} s")
    EndEvent
    Event OnDefaultST()
        OrgasmLinger = 5
        SetSliderOptionValueST(OrgasmLinger as float, "{0} s")
    EndEvent
    Event OnHighlightST()
        SetInfoText("Used when 'Scene ends on' is First orgasm or Player orgasm: how long the climax plays before the scene ends, so it does not cut off abruptly. During this window Auto Mode is paused so the climax animation holds, instead of the scene advancing into a new animation that would then be cut off. NOTE: if OStim's own 'end scene on orgasm' setting is on, OStim ends the scene first and this has no effect - turn that OStim setting off to let OiYield control it.")
    EndEvent
EndState

; ----- Recovery -----

State ST_PASSIVE
    Event OnSliderOpenST()
        SetSliderDialogStartValue(PassiveDuration)
        SetSliderDialogDefaultValue(5.0)
        SetSliderDialogRange(5.0, 300.0)
        SetSliderDialogInterval(5.0)
    EndEvent
    Event OnSliderAcceptST(float value)
        PassiveDuration = value
        SetSliderOptionValueST(value, "{0} s")
    EndEvent
    Event OnDefaultST()
        PassiveDuration = 5.0
        SetSliderOptionValueST(PassiveDuration, "{0} s")
    EndEvent
    Event OnHighlightST()
        SetInfoText("How long enemies keep ignoring you after the scene ends, before normal hostility returns.")
    EndEvent
EndState

State ST_HEALTH
    Event OnSelectST()
        RestoreHealth = !RestoreHealth
        SetToggleOptionValueST(RestoreHealth)
    EndEvent
    Event OnDefaultST()
        RestoreHealth = true
        SetToggleOptionValueST(RestoreHealth)
    EndEvent
    Event OnHighlightST()
        SetInfoText("On: fully restores your Health when a defeat scene ends, so you are not left near death when the enemies turn hostile again. Off: your Health is left as it is.")
    EndEvent
EndState

State ST_STAMINA
    Event OnSelectST()
        RestoreStamina = !RestoreStamina
        SetToggleOptionValueST(RestoreStamina)
    EndEvent
    Event OnDefaultST()
        RestoreStamina = true
        SetToggleOptionValueST(RestoreStamina)
    EndEvent
    Event OnHighlightST()
        SetInfoText("On: fully restores your Stamina when a defeat scene ends. Off: your Stamina is left as it is.")
    EndEvent
EndState

