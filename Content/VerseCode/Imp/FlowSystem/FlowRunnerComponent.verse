using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { Library.PlayerSystem }
using { Library.SceneGraphSystem }
using { Library.CharacterSystem }
using { Library.CharacterSystem.SurfaceKit }
using { Library.WidgetSystem }
using { Library.WidgetSystem.HudKit }
using { Library.PickupSystem }
using { Library.PickupSystem.HudKit }
using { CoreSystem }
using { CourseSystem }
using { GimmickSystem }
using { UiSystem }
using { AvatarSystem }
using { FlowSystem.TooltipKit }

# What it does: this game's "runner". Attached to one player's custom character (the body of the loadout prefab PF_Character), it handles the following
#   - Timer: from BeginRun to FinishRun (difference of GetSimulationElapsedTime). During a run the time is shown by flow_timer_hud_component on the same entity (visual only; created at start if missing)
#   - Respawn point: the map start on BeginRun, updated by core_respawn_point_request_event (checkpoints, orb effects). Respawns on core_respawn_request_event (hazards) and on falling below the map's fall height. A screen-cover transition (UiSystem's ui_screen_transition_component, random pattern) wraps the respawn
#   - Hold: while the owner has core_in_lobby_tag / core_clearing_tag / core_result_tag, holds the body in place (where PlaceAt put it): zero velocity, zero gravity, moved back if it drifts
#   - Pickup effect HUD: sets ThemePickupHudStyle from FlowTheme.verse on the pickup_effect_hud_component on the same entity (HudKit of the Library's PickupSystem. Place it in PF_Character; if added at runtime, effect events do not reach it). Shows the pickup toast ("Got (name)!" and a description) and the slots of ongoing effects (bottom center) on the owner's screen (effect events arrive from the owner's slot, so this component does not relay them)
#   - Surface touch: narrows the search root of character_touch_component (SurfaceKit of CharacterSystem) on the same entity to the root of the map being played. Riding moving platforms is handled by character_ride_component on the same entity
#   - Keys: the key count is held by gimmick_key_holder_component on the same entity (GimmickSystem; created at start if missing). Keys last for one run only, so BeginRun / FinishRun / LeaveMap set the count to 0 (a respawn alone does not clear them; a stage reset does)
#     During a run, if at least one is held, the count is shown on the owner's screen (provisional. The visual is GimmickSystem's gimmick_key_hud_component, created at runtime; it uses no scene events and calls SetText / Activate / Deactivate directly)
# Placement: the body entity of the loadout prefab (PF_Character), the same entity as character_motor_component, character_touch_component and character_ride_component
# When: from when the loadout is applied until it is removed. The flow calls (BeginRun / FinishRun / PlaceAt) come from flow_game_component
# Listens to: core_respawn_request_event (respawn), core_respawn_point_request_event (update the respawn point), core_time_bonus_request_event (shorten the time). None is consumed here (OnReceive always returns false)
# Events: RespawnedEvent (respawn position), CheckpointEvent (updated position)
# Tags: reads the owner's core_playing_tag (timer, falling) and core_in_lobby_tag / core_clearing_tag / core_result_tag (hold). Adds none
# From outside: BeginRun / FinishRun / PlaceAt / Respawn / SetRespawnPoint / AddTimeBonus / GetElapsedSeconds / IsRunning / FindCurrentMap / FindOwner
flow_runner_component<public> := class<final_super>(component):

    RunningChangedEventInternal<private><final>:event(logic) = event(logic){}

    # Fires each time the run starts (true; BeginRun) or stops (false; FinishRun / LeaveMap) (Await / Subscribe; cannot be Signaled from outside)
    #   Listened to by the visual side, such as the timer display (flow_timer_hud_component)
    RunningChangedEvent<public><final>:listenable(logic) = MakeProxyListenable(RunningChangedEventInternal)

    RespawnedEventInternal<private><final>:event(vector3) = event(vector3){}
    CheckpointEventInternal<private><final>:event(vector3) = event(vector3){}

    # Fires each time the body is returned to the checkpoint (or the start), with that position (Await / Subscribe; cannot be Signaled from outside)
    RespawnedEvent<public><final>:listenable(vector3) = MakeProxyListenable(RespawnedEventInternal)

    # Fires each time the respawn point is updated, with the new position
    CheckpointEvent<public><final>:listenable(vector3) = MakeProxyListenable(CheckpointEventInternal)

    var<private> Motor:?character_motor_component = false
    var<private> Touch:?character_touch_component = false
    var<private> Owner:?player = false
    # In the middle of the spawn intro at run start (the time is held at 0)
    var<private> WaitingForIntro:logic = false
    # The missing spawn / defeat effect component was already reported
    var<private> SpawnFxReported:logic = false
    # Reset the stage on respawn (gimmicks, orbs and keys back to initial, effects cleared and the map's DefaultEffects granted again). Default on
    @editable:
        ToolTip := RunnerResetOnRespawnToolTip
        Categories := array{FlowCategory}
    ResetStageOnRespawn<public>:logic = true
    # Seconds to wait before the spawn intro (small boxes gathering) starts (waits for the screen cover to reveal; the body is hidden meanwhile). Default 0.35
    @editable_number(float):
        ToolTip := RunnerSpawnIntroDelayToolTip
        Categories := array{FlowCategory}
        MinValue := option{0.0}
        MaxValue := option{3.0}
    SpawnIntroDelaySeconds<public>:float = 0.35
    var<private> Subscription:?cancelable = false
    var<private> CurrentMap:?course_map_component = false
    var<private> Running:logic = false
    var<private> RunStartSeconds:float = 0.0
    # Counted from BeginRun, for missions (GetRunStats)
    var<private> RespawnCount:int = 0
    var<private> ItemCount:int = 0
    var<private> RespawnPosition:vector3 = vector3{}
    var<private> RespawnYawDegrees:float = 0.0
    var<private> FallHeightCm:float = -1000000.0
    var<private> Holding:logic = false
    # True during the respawn sequence (cover -> move back -> reveal). Holds the body in place and ignores further respawns
    var<private> Respawning:logic = false
    # Input lock while held (the motor's LockInput; Cancel to release)
    var<private> InputLock:?cancelable = false
    # No gravity while held (a modifier on the motor with GravityMultiplier 0; Cancel to release). Whatever gravity scale others set stays theirs
    var<private> GravityHold:?cancelable = false
    var<private> Transition:?ui_screen_transition_component = false
    var<private> PickupHud:?pickup_effect_hud_component = false
    var<private> HoldPosition:vector3 = vector3{}
    # Key count owner (gimmick_key_holder_component on the same entity; set to 0 on run start and stage reset)
    var<private> Keys:?gimmick_key_holder_component = false

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        if (Found := Entity.FindCharacterMotorAbove[]):
            set Motor = option{Found}
            set Subscription = option{Found.PostMoveEvent.Subscribe(OnPostMove)}
            if (Player := Found.FindOwner[]):
                set Owner = option{Player}
                GameLog("runner ready (custom character spawned with owner)")
            else:
                Print("[flow_runner_component] No owner (place it inside the loadout prefab)")
            if (FoundTouch := Found.Entity.GetComponent[character_touch_component]):
                set Touch = option{FoundTouch}
            else:
                Print("[flow_runner_component] No character_touch_component on the same entity (touching gimmicks and goals will not be detected)")
        else:
            Print("[flow_runner_component] character_motor_component not found (put it on the same entity as the custom character body)")
        # Hide all of Fortnite's standard HUD (WidgetSystem's hud_hide_component, HideAll; for the owner only). Created if not on the same entity
        if (not Entity.GetComponent[hud_hide_component]):
            Entity.AddComponents(array{hud_hide_component{Entity := Entity, ActiveOnBegin := true, HideAll := true}})
        # Retire (quit mid-run; FlowSystem's flow_retire_component). Created if not on the same entity
        if (not Entity.GetComponent[flow_retire_component]):
            Entity.AddComponents(array{flow_retire_component{Entity := Entity}})
        # Screen-cover transition for respawn (UiSystem's ui_screen_transition_component). Created if not on the same entity (shown to the owner only)
        if (Found := Entity.GetComponent[ui_screen_transition_component]):
            set Transition = option{Found}
        else:
            MadeTransition := ui_screen_transition_component{Entity := Entity}
            Entity.AddComponents(array{MadeTransition})
            set Transition = option{MadeTransition}
        # Pickup effect HUD (PickupSystem's HudKit). Created if not on the same entity (shown to the owner only; active from the start, waiting for effect events). Styled in FlowTheme.verse
        if (FoundPickupHud := Entity.GetComponent[pickup_effect_hud_component]):
            set FoundPickupHud.Style = ThemePickupHudStyle()
            set PickupHud = option{FoundPickupHud}
        else:
            # Components added at runtime do not receive effect events (scene events) (v43.00). Place it in PF_Character
            Print("[flow_runner_component] No pickup_effect_hud_component on the body. Adding one, but pickup toasts will not show (place it in PF_Character)")
            MadePickupHud := pickup_effect_hud_component{Entity := Entity, Style := ThemePickupHudStyle()}
            Entity.AddComponents(array{MadePickupHud})
            set PickupHud = option{MadePickupHud}
        # The time is drawn by flow_timer_hud_component (visual only). Created if not on the same entity
        if (not Entity.GetComponent[flow_timer_hud_component]):
            Entity.AddComponents(array{flow_timer_hud_component{Entity := Entity}})
        SetUpKeys()

    OnEndSimulation<override>():void =
        Subscription.CancelIfSet()
        set Subscription = false
        InputLock.CancelIfSet()
        set InputLock = false
        GravityHold.CancelIfSet()
        set GravityHold = false
        set Holding = false
        set Running = false
        # When the body disappears mid-run (leaving, loadout reapplied): do not leave the owner in the map's group
        if (Map := CurrentMap?, Player := Owner?):
            Map.LeavePlayer(Player)
        set CurrentMap = false
        set Keys = false
        (super:)OnEndSimulation()

    OnReceive<override>(SceneEvent:scene_event):logic =
        # Visual components on the same entity also receive these requests, so do not consume them (always false)
        if (Request := core_respawn_request_event[SceneEvent]):
            if (IsMine[Request.Agent]):
                Respawn()
        else if (Point := core_respawn_point_request_event[SceneEvent]):
            if (IsMine[Point.Agent], Running?):
                SetRespawnPoint(Point.RespawnPosition, Point.RespawnYawDegrees)
        else if (Bonus := core_time_bonus_request_event[SceneEvent]):
            if (IsMine[Bonus.Agent]):
                AddTimeBonus(Bonus.Seconds)
        else if (Notice := pickup_effect_owner_event[SceneEvent]):
            # An item picked up during the run (it has a source; effects the map gives from the start have none)
            if (Running?, Notice.Notice = pickup_effect_notice.Started, IsMine[Notice.Agent], Notice.Picked.FindSource[]):
                set ItemCount += 1
        false

    # The screen-cover transition (respawn, entering a map). Fails if missing
    FindTransition<public>()<decides><transacts>:ui_screen_transition_component =
        Transition?

    # The owner (the player controlling this character). Fails where there is no owner
    FindOwner<public>()<decides><transacts>:player =
        Owner?

    # Starts running Map: places at the start, sets the respawn point to the start, runs the timer from 0, and narrows the surface search to this map
    # Holding the body depends on the owner's tag, so flow_game_component adds core_playing_tag before calling this
    BeginRun<public>(Map:course_map_component):void =
        set CurrentMap = option{Map}
        set RespawnPosition = Map.GetSpawnPosition()
        set RespawnYawDegrees = Map.GetSpawnYawDegrees()
        set FallHeightCm = Map.GetFallHeightCm()
        ClearKeys()
        if (FoundTouch := Touch?):
            FoundTouch.SetSearchRoot(option{Map.Entity})
        PlaceAt(RespawnPosition, RespawnYawDegrees)
        # Every run starts with a view down the course, slightly from above (whatever way the owner looked before)
        if (Turner := Entity.FindViewTurner[]):
            Turner.TurnViewTo(MakeRotationFromYawPitchRollDegrees(RespawnYawDegrees, RunStartViewPitchDegrees(), 0.0).GetForwardAxis())
        set RunStartSeconds = GetSimulationElapsedTime()
        set RespawnCount = 0
        set ItemCount = 0
        SetRunning(true)
        # Also make sure the pickup effect HUD is shown at run start (no-op if ActiveOnBegin already showed it)
        if (Found := PickupHud?):
            Found.Activate()
        GrantDefaultEffects(Map)
        spawn{PlaySpawnIntro(true)}

    # Spawn intro (AvatarSystem's avatar_spawn_fx_component.PlaySpawnGather): holds the body until the small boxes finish gathering, then lets it move
    #   With ResetTimer, the time starts counting the moment they come together (run start). On respawn it keeps counting
    #   Without the effect component there is no intro: the body is simply there and can move at once (reported once)
    PlaySpawnIntro<private>(ResetTimer:logic)<suspends>:void =
        if (Found := Motor?, Fx := FindSpawnFx[]):
            Lock := Found.LockInput()
            if (ResetTimer?):
                set WaitingForIntro = true
            Fx.PlaySpawnGather(SpawnIntroDelaySeconds)
            Lock.Cancel()
            if (ResetTimer?):
                set WaitingForIntro = false
                if (Running?):
                    set RunStartSeconds = GetSimulationElapsedTime()
        else if (Motor?, not SpawnFxReported?):
            set SpawnFxReported = true
            Print("[flow_runner_component] No avatar_spawn_fx_component under the body (the spawn and defeat effects will not play; put it on the entity of avatar_move_fx_component)")

    # The body's spawn / defeat effects (AvatarSystem's avatar_spawn_fx_component; a descendant of the body). Fails if missing
    FindSpawnFx<private>()<decides><transacts>:avatar_spawn_fx_component =
        Found := Motor?
        var MaybeFx:?avatar_spawn_fx_component = false
        for (Each : Found.Entity.FindDescendantComponents(avatar_spawn_fx_component), not MaybeFx?):
            set MaybeFx = option{Each}
        MaybeFx?

    # Grants Map's DefaultEffects to the owner (Persistent: regardless of the effect's duration, lasts until clear, retire or a respawn reset)
    GrantDefaultEffects<private>(Map:course_map_component):void =
        if (Player := Owner?, Found := Motor?):
            Origin := Found.Entity.GetGlobalTransform()
            # There is no granting source (passing false directly does not type-check, so pass a typed variable)
            NoSource:?entity = false
            for (Prefab : Map.DefaultEffects):
                Entity.GrantPersistentPickupEffect(Player, Prefab, Origin, NoSource)

    # Resets the stage: map gimmicks, orbs and keys back to initial (if no one else is running), clears all effects and grants DefaultEffects again, sets keys to 0
    ResetStage<private>():void =
        if (Map := CurrentMap?, Player := Owner?):
            if (Map.GetPlayerCount() <= 1):
                Map.ResetGimmicks()
            Entity.EndPickupEffectsFor(Player)
            ClearKeys()
            GrantDefaultEffects(Map)

    # What happened since BeginRun, for missions (Seconds is the time so far; after FinishRun pass the clear's own seconds instead)
    GetRunStats<public>()<transacts>:course_run_stats =
        course_run_stats{Seconds := GetElapsedSeconds(), Respawns := RespawnCount, Items := ItemCount}

    # Finishes the run: stops the timer and returns the seconds taken (0 if not running). Hides the timer display
    FinishRun<public>():float =
        Seconds := GetElapsedSeconds()
        SetRunning(false)
        ClearKeys()
        Seconds

    # Stops running (leaves the map). Hides the timer display and restores the surface search to the world
    LeaveMap<public>():void =
        SetRunning(false)
        set CurrentMap = false
        ClearKeys()
        if (FoundTouch := Touch?):
            FoundTouch.SetSearchRoot(false)

    # Moves the body to Position (feet; world, cm), sets the horizontal facing to YawDegrees and clears velocity. While held, the body is held here
    PlaceAt<public>(Position:vector3, YawDegrees:float):void =
        if (Found := Motor?):
            Found.SetVelocity(vector3{})
            Found.TeleportTo(Position)
            Current := Found.Entity.GetGlobalTransform()
            Found.Entity.SetGlobalTransform(transform{Translation := Current.Translation, Rotation := MakeRotationFromYawPitchRollDegrees(YawDegrees, 0.0, 0.0), Scale := Current.Scale})
        set HoldPosition = Position

    # Returns to the respawn point (last checkpoint, or the start). Does nothing if not running or already respawning
    #   With a screen-cover transition: hold in place -> cover (random pattern) -> move back -> reveal. Without one, moves back at once
    Respawn<public>():void =
        if (Running?, not Respawning?):
            set Respawning = true
            set RespawnCount += 1
            spawn{RespawnSequence()}

    RespawnSequence<private>()<suspends>:void =
        defer:
            set Respawning = false
        # Defeat effect: the body breaks into boxes that fly to the respawn point (overlaps the screen cover; the body stays hidden until the gather effect)
        if (Running?, Fx := FindSpawnFx[]):
            Fx.PlayBreakApart(RespawnPosition)
        if (Found := Transition?, Player := Owner?):
            Found.Cover(Player)
            if (Running?):
                if (ResetStageOnRespawn?):
                    ResetStage()
                PlaceAt(RespawnPosition, RespawnYawDegrees)
                NotifyRespawned()
                spawn{PlaySpawnIntro(false)}
            Found.Reveal(Player)
        else if (Running?):
            if (ResetStageOnRespawn?):
                ResetStage()
            PlaceAt(RespawnPosition, RespawnYawDegrees)
            NotifyRespawned()

    # Respawn notifications: RespawnedEvent (to subscribers) and core_respawned_event to the body entity (to visual components on the same entity and its children)
    NotifyRespawned<private>():void =
        RespawnedEventInternal.Signal(RespawnPosition)
        if (Player := Owner?):
            Entity.SendDown(core_respawned_event{Agent := Player, Position := RespawnPosition})

    # Sets the respawn point to Position (feet; world, cm) and facing YawDegrees (checkpoints, orb effects). Does nothing if not running
    SetRespawnPoint<public>(Position:vector3, YawDegrees:float):void =
        if (Running?):
            set RespawnPosition = Position
            set RespawnYawDegrees = YawDegrees
            CheckpointEventInternal.Signal(RespawnPosition)

    # Shortens the time by Seconds seconds (the time never goes below 0). Does nothing if not running
    AddTimeBonus<public>(Seconds:float):void =
        if (Running?):
            Now := GetSimulationElapsedTime()
            set RunStartSeconds = Min(RunStartSeconds + Seconds, Now)

    # Seconds since BeginRun (0 if not running)
    #   0 during the spawn intro at run start (boxes gathering); counting starts the moment they come together
    GetElapsedSeconds<public>()<transacts>:float =
        if (Running?, not WaitingForIntro?) then GetSimulationElapsedTime() - RunStartSeconds else 0.0

    # Succeeds while running (BeginRun to FinishRun / LeaveMap)
    IsRunning<public>()<decides><transacts>:void =
        Running?

    # The map being run (the last BeginRun). Fails after LeaveMap
    FindCurrentMap<public>()<decides><transacts>:course_map_component =
        CurrentMap?

    # Remembers the key count owner (gimmick_key_holder_component on the same entity; created if missing) and creates the visual component that shows the count if missing
    #   Both are added at runtime, so they receive no scene events (the visual side subscribes to the holder's CountChangedEvent for changes)
    SetUpKeys<private>():void =
        Holder := if (Found := Entity.GetComponent[gimmick_key_holder_component]):
            Found
        else:
            Made := gimmick_key_holder_component{Entity := Entity}
            Entity.AddComponents(array{Made})
            Made
        set Keys = option{Holder}
        # The count is drawn by GimmickSystem's gimmick_key_hud_component (visual only). Created if not on the same entity
        if (not Entity.GetComponent[gimmick_key_hud_component]):
            Entity.AddComponents(array{gimmick_key_hud_component{Entity := Entity}})

    # Sets keys to 0 (when the count changes, gimmick_key_hud_component hides the HUD)
    ClearKeys<private>():void =
        if (Found := Keys?):
            Found.Clear()

    IsMine<private>(Agent:agent)<decides><transacts>:void =
        Player := Owner?
        Player = Agent

    OnPostMove<private>(DeltaTime:float):void =
        if (Found := Motor?, Player := Owner?):
            if (Respawning?):
                # While covered, hold in place (no endless falling, no moving on a hazard)
                Hold(Found)
            else if (Player.HasPlayerTag[core_playing_tag]):
                ReleaseHold(Found)
                if (Running?):
                    if (Found.Entity.GetGlobalTranslation().Up < FallHeightCm):
                        Respawn()
            else if (ShouldHold[Player]):
                Hold(Found)
            else:
                ReleaseHold(Found)

    # Succeeds if a state tag that holds the body (lobby, clear effect, result screen) is present
    ShouldHold<private>(Player:player)<decides><transacts>:void =
        Player.HasPlayerTag[core_state_tag]

    Hold<private>(Found:character_motor_component):void =
        if (not Holding?):
            set Holding = true
            set HoldPosition = Found.Entity.GetGlobalTranslation()
            # Lock input too (walk, jump, dash, turn in place, change facing) so the body does not rotate while held
            set InputLock = option{Found.LockInput()}
            set GravityHold = option{Found.AddModifier(character_modifier{GravityMultiplier := 0.0})}
        Found.SetVelocity(vector3{})
        if (Distance(Found.Entity.GetGlobalTranslation(), HoldPosition) > 1.0):
            Found.TeleportTo(HoldPosition)

    ReleaseHold<private>(Found:character_motor_component):void =
        if (Holding?):
            set Holding = false
            InputLock.CancelIfSet()
            set InputLock = false
            GravityHold.CancelIfSet()
            set GravityHold = false

    # Changes the running flag and notifies only when it changed
    SetRunning<private>(Value:logic):void =
        if (Running <> Value):
            set Running = Value
            RunningChangedEventInternal.Signal(Value)
