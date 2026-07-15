Scriptname OStimDefeat_Main extends Quest
{OiYield - core logic. (Naming note for anyone reading the source: "OStimDefeat" is the internal
 codename - it is the script name, the quest editor-IDs, the .esp, and the [OStimDefeat] log prefix,
 all kept unchanged so existing saves and the Creation Kit ESP stay valid. "OiYield" is the public
 brand: the MCM title and player-facing text. They are the same mod.)
 This quest is started by Acheron whenever the "OStim Defeat" consequence wins the
 roll for a player defeat (see SKSE\Acheron\Consequences\Hostile\OStimDefeat.yaml).
 It runs the whole flow - aggressor selection, OStim scene, passive window - and
 then stops itself, returning the mod to a fully cold state.}

; ------------------------------------------------------------------- properties

Quest Property ConfigMenuQuest Auto
{Fill in the Creation Kit with the OStimDefeatMCM quest.
 Typed as Quest (not OStimDefeat_MCM) on purpose: the CK property picker cannot assign a
 custom-script-typed property, but it can assign a plain Quest. We cast it to the script below.}

OStimDefeat_MCM _cfg   ; cached settings script, resolved from ConfigMenuQuest

OStimDefeat_MCM Function GetConfig()
    If !_cfg
        _cfg = ConfigMenuQuest as OStimDefeat_MCM
    EndIf
    return _cfg
EndFunction

Keyword Property AcheronDefeated Auto
{Fill with the AcheronDefeated keyword from Acheron.esm - carried by every defeated actor}

Actor Property PlayerRef Auto
{Fill with the vanilla Player reference (00000014)}

String Property AnimationTags = "forced,aggressive" Auto
{CSV of OStim scene tags used to pick the starting animation.
 If no installed animation matches, OStim picks one automatically instead.}

; ---------------------------------------------------------------- runtime state
; Phase: 0 = waiting to begin, 1 = scene running, 2 = passive window, 3 = neutral recovery
int Phase = 0
int ThreadID = -1
Actor[] Aggressors
Actor FollowerRef

; --------------------------------------------------------------------- lifecycle

Event OnInit()
    ; Fires every time Acheron starts this quest as the selected consequence.
    UnregisterSceneEvents()
    Phase = 0
    ThreadID = -1
    FollowerRef = None
    ; Detach from OnInit before doing real work so quest startup can finish cleanly.
    ; The 0.5s defer is also Acheron's documented best practice: it lets the defeat's
    ; combat events settle before we read hostility/keywords, dodging a start-time race.
    RegisterForSingleUpdate(0.5)
EndEvent

Event OnUpdate()
    ; Phase legend (see the declaration above): 0 begin - 1 scene running - 2 passive window - 3 recovery.
    If Phase == 0                                    ; Phase 0: kick off the flow
        Begin()
    ElseIf Phase == 1                                ; Phase 1: this tick is the scene watchdog
        ; Watchdog only: the normal end-of-scene path is the ostim_thread_end event.
        ; This catches a scene that died to a game reload or an OStim-side failure.
        If ThreadID >= 0 && OThread.IsRunning(ThreadID)
            ; Scene is still alive - re-arm and keep waiting. 60s here (vs the initial 120s arm in
            ; Begin) is an intentional tighter re-poll now that the scene is confirmed running.
            RegisterForSingleUpdate(60.0)
        Else
            OnSceneOver()
        EndIf
    ElseIf Phase == 2                                ; Phase 2: passive window has elapsed
        FinishAndStop()
    Else                                             ; Phase 3: neutral recovery delay elapsed
        ; (mirrors Acheron's default consequence)
        Acheron.ReleaseActor(PlayerRef)
        RestorePlayerControls()
        Stop()
    EndIf
EndEvent

Event OnOStimThreadEnd(string asEventName, string asJson, float afThreadID, Form akSender)
    If Phase == 1 && (afThreadID as int) == ThreadID
        OnSceneOver()
    EndIf
EndEvent

Event OnOStimThreadStart(string asEventName, string asStrArg, float afThreadID, Form akSender)
    ; The moment OUR scene is live: force Auto Mode through the API - no hotkey, no reliance
    ; on the player's global OStim setting (StartAutoMode needs the thread to exist, which
    ; this event guarantees). Only registered when the Auto Mode toggle is on; the toggle is
    ; re-checked below in case it was switched off between registration and the scene going live.
    If Phase != 1 || (afThreadID as int) != ThreadID
        return
    EndIf
    If GetConfig().AutoMode
        OThread.StartAutoMode(ThreadID)
        DLog("auto mode forced on via API")
    EndIf
    UnregisterForModEvent("ostim_thread_start")      ; one-shot: only our scene's start matters
EndEvent

Event OnOStimActorOrgasm(string asEventName, string asSceneID, float afThreadID, Form akSender)
    ; Registered whenever OiYield owns the ending (Scene ends on != OStim/timeout). Which orgasm ends
    ; the scene depends on the mode: 0 = first orgasm of ANYONE; 1 = only the PLAYER's orgasm (aggressor
    ; orgasms are ignored and the scene keeps going). The climax then plays out for the linger.
    ; OStim delivers the actor who just orgasmed as akSender, so the akSender == PlayerRef test below
    ; is how "the PLAYER climaxed" (vs an aggressor) is detected - the whole mode-1 branch keys off it.
    If Phase != 1 || (afThreadID as int) != ThreadID
        return
    EndIf
    int mode = GetConfig().SceneEndMode
    If mode == 2
        return    ; switched to OStim/timeout mid-scene - respect the live setting, don't force an end
    EndIf
    If mode == 1 && akSender != PlayerRef
        DLog("aggressor orgasm ignored - waiting for player orgasm")
        return    ; player-orgasm mode: keep listening until the PLAYER climaxes
    EndIf
    ; Stop listening up front so orgasms during the wind-down can't re-enter.
    UnregisterForModEvent("ostim_actor_orgasm")
    DLog("orgasm - ending after climax linger")
    EndAfterLinger()
EndEvent

; ------------------------------------------------------------------ main phases

Function Begin()
    If !GetConfig() || !GetConfig().ModEnabled
        Recover()
        return
    EndIf

    ; ostim_thread_end only carries usable data from OStim API 7.3.1 (0x07030010) on
    If SKSE.GetPluginVersion("OStim") < 0x07030010
        Debug.Trace("[OStimDefeat] OStim Standalone 7.3.1 or newer is required - doing neutral recovery instead", 1)
        Notify("OStim update required for defeat scenes.")
        Recover()
        return
    EndIf

    If !PlayerRef.HasKeyword(AcheronDefeated)
        DLog("quest started but the player is not defeated - aborting")
        Recover()
        return
    EndIf

    ; Edge-case guard: only run a scene when the player is in a safe, ordinary state.
    ; Anything unusual - another scene already active, mounted, flying, using furniture,
    ; a killmove, a menu open, or still loading in - recovers neutrally instead of forcing
    ; a broken scene. See UnsafeStateReason() and docs/EDGE_CASES.md for the full rationale.
    string unsafe = UnsafeStateReason()
    If unsafe != ""
        DLog("aborting - " + unsafe)
        Notify("Recovering - " + unsafe + ".")
        Recover()
        return
    EndIf

    ; Cooldown: after a recent completed defeat scene, recover neutrally instead of
    ; starting another one back to back (configurable in the MCM; 0 = off).
    If OnCooldown()
        DLog("within the retrigger cooldown - neutral recovery")
        Notify("Still recovering from the last encounter.")
        Recover()
        return
    EndIf

    int count = SelectAggressors()
    If count == 0
        DLog("no eligible human aggressor found nearby")
        Notify("No valid attacker nearby - recovering.")
        Recover()
        return
    EndIf

    ; Take everyone we touch out of combat processing before OStim takes over
    int i = 0
    While i < count
        Acheron.PacifyActor(Aggressors[i])
        i += 1
    EndWhile

    FollowerRef = None
    If GetConfig().FollowerParticipation
        FollowerRef = FindDefeatedFollower()
    EndIf

    ; Acheron's own recovery idiom: leave the bleedout state but STAY pacified,
    ; so combat keeps ignoring the player during and after the scene.
    Acheron.RescueActor(PlayerRef, false)
    If FollowerRef
        Acheron.RescueActor(FollowerRef, false)
    EndIf
    ; Brief settle so actors leave the bleedout state before OStim repositions them;
    ; starting the scene on the same frame as the rescue can misplace the participants.
    Utility.Wait(0.4)

    ; Register before starting so a fast scene start/end/orgasm can never slip past us
    RegisterSceneEvents()

    ThreadID = StartScene(count, FollowerRef)
    If ThreadID == -1 && FollowerRef
        DLog("scene including the follower failed - retrying without the follower")
        ; Release the follower we rescued + pacified for the scene BEFORE dropping the reference.
        ; The with-follower scene isn't happening, so without this they'd be left permanently
        ; passive (the follower-less retry can't release them, and FinishAndStop's release is
        ; guarded by FollowerRef, which we're about to clear).
        Acheron.ReleaseActor(FollowerRef)
        FollowerRef = None
        ThreadID = StartScene(count, None)
    EndIf

    If ThreadID == -1
        Debug.Trace("[OStimDefeat] OStim could not start a scene for this actor combination - doing neutral recovery", 1)
        Notify("No compatible scene could start - recovering.")
        UnregisterSceneEvents()
        ReleaseAggressors()
        Recover()
        return
    EndIf

    DLog("scene started, thread " + ThreadID)
    Phase = 1
    ; Safety net only: if ostim_thread_end never fires (scene lost to a reload or an
    ; OStim-side failure), this re-checks in 120s and forces cleanup, so the player can
    ; never be left soft-locked. The mod event is the normal, immediate end-of-scene path.
    RegisterForSingleUpdate(120.0)
EndFunction

Function OnSceneOver()
    UnregisterSceneEvents()
    UnregisterForUpdate()
    ThreadID = -1
    ; Scene is over: make sure the player has full control back (fixes the common defeat-mod bug
    ; where you can sheathe/draw a weapon but not attack) - for the passive escape window and after.
    RestorePlayerControls()
    ; Optionally patch the player back up so they are not left near death when hostility resumes.
    RestoreVitals()

    float duration = GetConfig().PassiveDuration
    If duration < 1.0
        duration = 1.0
    EndIf
    DLog("scene over - passive window of " + duration + " seconds")

    Phase = 2
    RegisterForSingleUpdate(duration)
EndFunction

Function FinishAndStop()
    ReleaseAggressors()
    If FollowerRef
        Acheron.ReleaseActor(FollowerRef)
        FollowerRef = None
    EndIf
    If Acheron.IsDefeated(PlayerRef)
        Acheron.RescueActor(PlayerRef, false)
    EndIf
    Acheron.ReleaseActor(PlayerRef)
    ; Hostility is resuming, so make sure the player has full control back.
    RestorePlayerControls()
    ; Stamp the retrigger cooldown - a completed defeat scene just ended.
    GetConfig().LastDefeatRealTime = Utility.GetCurrentRealTime()
    DLog("finished - hostility restored")
    Phase = 0
    Stop()
EndFunction

Function Recover()
    ; Neutral outcome, mirroring QF_AcheronDefaultCommon: rescue without releasing,
    ; short delay, then release and shut down (Phase 3 branch of OnUpdate).
    ; Defensive catch-all: release any aggressors OR a rescued follower we may have touched before
    ; aborting. Both releases are safe no-ops when nothing was selected, so this can never hurt.
    ReleaseAggressors()
    If FollowerRef
        Acheron.ReleaseActor(FollowerRef)
        FollowerRef = None
    EndIf
    If Acheron.IsDefeated(PlayerRef)
        Acheron.RescueActor(PlayerRef, false)
    EndIf
    Phase = 3
    RegisterForSingleUpdate(3.0)
EndFunction

; ------------------------------------------------------------- edge-case guards
; Pre-flight validation run in Begin() before we commit to a scene. UnsafeStateReason
; returns a short reason when the player is NOT in a safe state, or "" when all is well;
; only checks that cannot false-positive on the normal defeat (bleedout) state are used.

string Function UnsafeStateReason()
    If OThread.IsRunning(0)
        return "another scene is already active"     ; the player thread is always id 0
    ElseIf PlayerRef.IsOnMount()
        return "you were mounted"
    ElseIf PlayerRef.IsFlying()
        return "you were flying"
    ElseIf PlayerRef.IsInKillMove()
        return "a killmove was playing"
    ElseIf PlayerRef.GetSitState() != 0
        return "you were using furniture"
    ElseIf Utility.IsInMenuMode()
        return "a menu was open"
    ElseIf !PlayerRef.Is3DLoaded()
        return "you were still loading in"
    EndIf
    return ""
EndFunction

bool Function OnCooldown()
    int cd = GetConfig().CooldownAfterDefeat
    If cd <= 0
        return false                                 ; cooldown disabled
    EndIf
    float last = GetConfig().LastDefeatRealTime
    If last <= 0.0
        return false                                 ; no defeat recorded yet
    EndIf
    ; The real-time clock resets every game session, so now < last means the game was
    ; reloaded since the last defeat - treat the cooldown as expired in that case.
    float now = Utility.GetCurrentRealTime()
    return now >= last && (now - last) < (cd as float)
EndFunction

; ---------------------------------------------------------- aggressor detection
; Finds the hostile human NPC(s) who take part in the scene, plus an optional
; defeated follower. Pure selection - no Acheron/OStim state is changed here.

int Function SelectAggressors()
    Aggressors = new Actor[3]
    ; MaxAggressors is the ceiling (1-3). With randomization on, each defeat rolls an actual
    ; target of 1..ceiling; otherwise it aims for the ceiling. Either way the final count is
    ; still limited by how many valid enemies are actually nearby.
    int ceiling = GetConfig().MaxAggressors
    If ceiling < 1
        ceiling = 1
    ElseIf ceiling > 3
        ceiling = 3
    EndIf
    int wanted = ceiling
    If GetConfig().RandomizeAggressors
        wanted = Utility.RandomInt(1, ceiling)
    EndIf

    ; FindRandomActorFromRef returns ONE random actor within the scan radius per call, so we
    ; sample repeatedly. Cap the misses so a defeat with few valid targets can't loop forever.
    float radius = GetConfig().ScanRadius as float
    int found = 0
    int misses = 0
    While misses < 12 && found < wanted
        Actor candidate = Game.FindRandomActorFromRef(PlayerRef, radius)
        If candidate && Aggressors.Find(candidate) < 0 && IsValidAggressor(candidate)
            Aggressors[found] = candidate
            found += 1
        Else
            misses += 1
        EndIf
    EndWhile
    If found == 0
        DiagnoseNoAggressor()      ; debug aid: log WHY nothing qualified (only runs with Debug logging on)
    EndIf
    return found
EndFunction

Function DiagnoseNoAggressor()
    ; Debug aid for "no attacker nearby" reports: sample nearby actors and log why each is rejected,
    ; so the failing filter (hostile / race / combat-state / loaded / ...) can be pinned exactly. Runs
    ; only with Debug logging on; it is pure read-only sampling and changes no state.
    If !GetConfig() || !GetConfig().DebugLogging
        return
    EndIf
    float radius = GetConfig().ScanRadius as float
    int seen = 0
    int tries = 0
    While tries < 12
        Actor a = Game.FindRandomActorFromRef(PlayerRef, radius)
        If a && a != PlayerRef
            seen += 1
            string s = "  sample " + a.GetDisplayName()
            s = s + ": hostile=" + a.IsHostileToActor(PlayerRef)
            s = s + " combatState=" + a.GetCombatState()
            s = s + " dead=" + a.IsDead() + " loaded=" + a.Is3DLoaded()
            s = s + " defeated=" + a.HasKeyword(AcheronDefeated)
            s = s + " teammate=" + a.IsPlayerTeammate() + " commanded=" + a.IsCommandedActor()
            s = s + " race=" + Acheron.GetRaceType(a)
            DLog(s)
        EndIf
        tries += 1
    EndWhile
    DLog("no-aggressor diagnostic: sampled " + seen + " distinct-ish actors in radius " + (radius as int))
EndFunction

bool Function IsValidAggressor(Actor akActor)
    If akActor == PlayerRef || akActor.IsDead() || !akActor.Is3DLoaded()
        return false
    EndIf
    If !akActor.IsHostileToActor(PlayerRef)
        return false
    EndIf
    ; Never pull the player's own followers or an already-defeated actor into the scene.
    If akActor.HasKeyword(AcheronDefeated) || akActor.IsPlayerTeammate()
        return false
    EndIf
    ; Skip summoned / reanimated / commanded actors: a conjured thrall or a Dead-Thrall zombie
    ; is a Human race type and would otherwise pass the check below and end up in the scene.
    If akActor.IsCommandedActor()
        return false
    EndIf
    ; Skip essential (plot-critical) NPCs. Skyrim has no reliable "boss" flag, so essential is the
    ; closest honest proxy for "an NPC you should not drag into a defeat scene" (quest-givers etc.).
    ActorBase base = akActor.GetActorBase()
    If base && base.IsEssential()
        return false
    EndIf
    ; Most expensive / external check last: Acheron's race classification must be Human.
    return Acheron.GetRaceType(akActor) == "Human"
EndFunction

Actor Function FindDefeatedFollower()
    Actor[] followers = Acheron.GetFollowers()
    int i = 0
    While i < followers.Length
        Actor f = followers[i]
        If f && f != PlayerRef && Acheron.IsDefeated(f) && f.Is3DLoaded() && Acheron.GetRaceType(f) == "Human"
            return f
        EndIf
        i += 1
    EndWhile
    return None
EndFunction

; ------------------------------------------------------------ scene management
; Assembles the actor list and hands it to OStim's thread builder. Returns the
; running ThreadID, or -1 if OStim could not start a scene for this combination.

int Function StartScene(int aiCount, Actor akFollower)
    ; Build the exact-size scene array by hand. OStim rejects a thread that
    ; contains a None actor, so we must not pad. Papyrus requires a literal
    ; array size, hence the branch on the total actor count.
    int total = aiCount + 1                 ; aggressors + player
    If akFollower
        total += 1
    EndIf

    Actor[] sceneActors
    If total <= 2
        sceneActors = new Actor[2]
    ElseIf total == 3
        sceneActors = new Actor[3]
    ElseIf total == 4
        sceneActors = new Actor[4]
    Else
        sceneActors = new Actor[5]
    EndIf

    int idx = 0
    int a = 0
    While a < aiCount
        sceneActors[idx] = Aggressors[a]
        idx += 1
        a += 1
    EndWhile
    If akFollower
        sceneActors[idx] = akFollower
        idx += 1
    EndIf
    sceneActors[idx] = PlayerRef

    int builder = OThreadBuilder.Create(sceneActors)
    If builder == -1
        return -1
    EndIf

    OThreadBuilder.SetDominantActors(builder, MakeDominantArray(aiCount))
    If GetConfig().AutoMode
        OThreadBuilder.NoPlayerControl(builder)
    EndIf

    ; Only constrain the OPENING animation to aggressive/forced tags when the toggle is on. When off
    ; (or when no matching animation is installed) anim stays "" and OStim picks the start freely.
    ; Either way OStim's auto mode navigates the rest of the scene across all installed animations.
    String anim = ""
    If GetConfig().AggressiveAnimations
        anim = OLibrary.GetRandomSceneWithAnySceneTagCSV(sceneActors, AnimationTags)
    EndIf
    If anim != ""
        OThreadBuilder.SetStartingAnimation(builder, anim)
    EndIf

    return OThreadBuilder.Start(builder)
EndFunction

Actor[] Function MakeDominantArray(int aiCount)
    ; Exact-size array of just the aggressors (the dominant side of the scene). Same literal-size
    ; constraint explained in StartScene above: Papyrus has no `new Actor[n]` with a variable n, so
    ; the size must be branched on by hand - this is intentional, not a helper that was overlooked.
    Actor[] doms
    If aiCount <= 1
        doms = new Actor[1]
    ElseIf aiCount == 2
        doms = new Actor[2]
    Else
        doms = new Actor[3]
    EndIf
    int d = 0
    While d < aiCount && d < doms.Length
        doms[d] = Aggressors[d]
        d += 1
    EndWhile
    return doms
EndFunction

; --------------------------------------------------------------- scene ending
; EndAfterLinger lets the climax play, then stops the scene (the normal end path, which
; routes through ostim_thread_end -> OnSceneOver).

Function EndAfterLinger()
    ; Freeze auto-mode progression first: without this, a hands-off (auto mode) scene keeps
    ; navigating during the linger and can advance into a FRESH animation right after the orgasm,
    ; which then gets cut off when we stop the scene below. Pausing auto mode holds the climax
    ; animation in place for the linger instead - the immersive read. Only touches auto-driven
    ; scenes; a player-controlled scene isn't advancing on its own, so there's nothing to pause.
    If OThread.IsRunning(ThreadID) && OThread.IsInAutoMode(ThreadID)
        OThread.StopAutoMode(ThreadID)
        DLog("linger - auto mode paused to hold the climax")
    EndIf
    Utility.Wait(GetConfig().OrgasmLinger as float)
    ; The scene may have ended on its own during the linger - only stop it if it's still up.
    If Phase == 1 && OThread.IsRunning(ThreadID)
        OThread.Stop(ThreadID)
    EndIf
EndFunction

; --------------------------------------------------------------- scene events
; Central register/unregister for every OStim mod event we listen to, so no path can
; leave a stale registration behind. thread_start/actor_orgasm are only requested when
; their MCM feature is on; unregistering an event we never registered is harmless.

Function RegisterSceneEvents()
    RegisterForModEvent("ostim_thread_end", "OnOStimThreadEnd")
    ; thread_start drives forced Auto Mode.
    If GetConfig().AutoMode
        RegisterForModEvent("ostim_thread_start", "OnOStimThreadStart")
    EndIf
    ; The orgasm event drives OiYield's own ending. In "OStim / timeout" mode (2) OiYield never ends on
    ; orgasm, so we don't listen at all; otherwise we listen and the mode decides which orgasm ends it.
    If GetConfig().SceneEndMode != 2
        RegisterForModEvent("ostim_actor_orgasm", "OnOStimActorOrgasm")
    EndIf
EndFunction

Function UnregisterSceneEvents()
    UnregisterForModEvent("ostim_thread_end")
    UnregisterForModEvent("ostim_thread_start")
    UnregisterForModEvent("ostim_actor_orgasm")
EndFunction

; ------------------------------------------------------------- cleanup & debug
; Returns aggressors to normal combat, shows optional player notifications, and writes
; optional (MCM-gated) debug traces.

Function ReleaseAggressors()
    If !Aggressors
        return                                       ; nothing was ever selected - safe no-op
    EndIf
    int i = 0
    While i < Aggressors.Length
        If Aggressors[i]
            Acheron.ReleaseActor(Aggressors[i])
            Aggressors[i] = None
        EndIf
        i += 1
    EndWhile
EndFunction

Function DLog(string asMsg)
    If GetConfig() && GetConfig().DebugLogging
        Debug.Trace("[OStimDefeat] " + asMsg)
    EndIf
EndFunction

Function RestorePlayerControls()
    ; Safety net for the common defeat-mod bug where a finished scene leaves the player able to
    ; sheathe/draw (R) but not attack (M1). Force controls back on and clear AI-driven at the end
    ; of our sequence. Both are harmless no-ops when nothing was actually disabled.
    Game.SetPlayerAIDriven(false)
    Game.EnablePlayerControls()
EndFunction

Function RestoreVitals()
    ; Recovery aid: top the player back up when the scene ends, so they aren't left near death the
    ; moment enemies turn hostile again. RestoreActorValue is capped at the current max, so passing
    ; the max value is a clean full heal. Each is independent and only runs when its toggle is on.
    If GetConfig().RestoreHealth
        PlayerRef.RestoreActorValue("Health", PlayerRef.GetActorValueMax("Health"))
    EndIf
    If GetConfig().RestoreStamina
        PlayerRef.RestoreActorValue("Stamina", PlayerRef.GetActorValueMax("Stamina"))
    EndIf
EndFunction

Function Notify(string asMsg)
    ; Brief on-screen message for the player, only for graceful-cancel outcomes so a
    ; skipped defeat is never a silent mystery. Gated by the MCM "Show notifications" toggle.
    If GetConfig() && GetConfig().ShowNotifications
        Debug.Notification(asMsg)
    EndIf
EndFunction
