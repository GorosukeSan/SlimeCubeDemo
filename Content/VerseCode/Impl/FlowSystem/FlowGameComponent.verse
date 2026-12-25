using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { Library.ActivationSystem }
using { Library.PlayerSystem }
using { Library.SceneGraphSystem }
using { Package.CharacterSystem }
using { Package.PickupSystem }
using { CoreSystem }
using { UiSystem }
using { ResultSystem }
using { MapSelectSystem }
using { CourseSystem }
using { FlowSystem.TooltipKit }
using { CoreSystem.TagKit }

# What it does: the game root. Advances each player's flow (lobby -> play -> clear effect -> result screen -> lobby). The player's (agent's) tag is the source of truth for the state; this component only swaps tags (other parts act on the tags)
#   One flow task per player (RunPlayer). Leaving or round end stops it; cleanup happens in one place, LeaveFlow
#   Player joined: core_in_lobby_tag. Waits for the custom character (the loadout's flow_runner_component), places it at a lobby spot, and opens map select
#   Map chosen (map_select_component.ChosenEvent): adds the player to the map's group (resets the gimmicks if nobody was there), core_playing_tag, starts the run from the start (flow_runner_component.BeginRun)
#   On every state change: ends all of that player's orb effects (PickupSystem)
#   Cleared (course_map_component.ClearedEvent): core_clearing_tag, stops the timer -> screen transition (UI; a burst covers the screen from the crystal's screen position) over CoverSeconds -> while covered, moves the player to the result stage spot, core_result_tag, time and camera
#     -> reveals in a circle from the spot's screen position (RevealSeconds) -> ResultSeconds seconds (including the reveal) -> back to the lobby
# Placement: a top-level entity (no parent, named Game). Put player_manager_component (PlayerSystem) on the same entity. Do not add a scope (game_scope_component)
#   (Maps, lobby, result stage and loadout are separate top-level entities. Without a scope, Library parts look up player_manager_component in the world, so this entity's one is found from anywhere)
# Same entity: player_manager_component (PlayerSystem), course_record_component (owns the records; created at start if missing)
# When: from start until stopped
# Listens to: subscribes to ClearedEvent of the maps in the world and ChosenEvent of the lobby's map select (BindWorld; the senders do not know the game root). Receives no scene_event
# Events: StateChangedEvent (player, new state tag), ClearedEvent (player who cleared, map, seconds). The clear transition calls the body's ui_screen_transition_component (flow_runner_component.FindTransition) directly
# Tags: flow_game_tag on this entity. Exactly one of core_in_lobby_tag / core_playing_tag / core_clearing_tag / core_result_tag on each player. The lobby and stage are found by flow_lobby_tag / result_stage_tag and cached
# Rounds: OnRoundStarted puts everyone in the lobby and opens map select (UI); OnRoundEnded cleans up everyone's flow (the Library's player_widget_component always closes the UI). Outside a round nobody enters the lobby or a map
# Requires: a loadout (loadout_component, Prefab = PF_Character, ApplyToEveryone, ActiveOnBegin) that gives everyone a custom character with flow_runner_component
flow_game_component<public> := class<final_super>(component):

    # Seconds until the clear effect covers the screen (the burst spreads from the crystal's position meanwhile). Default 0.7
    @editable_number(float):
        ToolTip := GameCoverSecondsToolTip
        Categories := array{FlowCategory}
        MinValue := option{0.0}
        MaxValue := option{10.0}
    CoverSeconds<public>:float = 0.7
    # Seconds for the burst to shrink away on the result stage. Default 0.5
    @editable_number(float):
        ToolTip := GameRevealSecondsToolTip
        Categories := array{FlowCategory}
        MinValue := option{0.0}
        MaxValue := option{10.0}
    RevealSeconds<public>:float = 0.5
    # Seconds to show the result screen (then back to the lobby). Default 5
    @editable_number(float):
        ToolTip := GameResultSecondsToolTip
        Categories := array{FlowCategory}
        MinValue := option{0.5}
        MaxValue := option{120.0}
    ResultSeconds<public>:float = 5.0
    # Maximum seconds to wait for a joined player's custom character (flow_runner_component). Default 15
    @editable_number(float):
        ToolTip := GameRunnerWaitToolTip
        Categories := array{FlowCategory}
        MinValue := option{1.0}
        MaxValue := option{120.0}
    RunnerWaitSeconds<public>:float = 15.0
    # Seconds to stay covered when entering a map (until the map select card animation ends). Default 0.4
    @editable_number(float):
        ToolTip := GameEnterHoldToolTip
        Categories := array{FlowCategory}
        MinValue := option{0.0}
        MaxValue := option{5.0}
    EnterHoldSeconds<public>:float = 0.4

    ClearedEventInternal<private><final>:event(tuple(agent, course_map_component, float)) = event(tuple(agent, course_map_component, float)){}

    # Fires each time someone clears a map, with (player, map, seconds taken) (Await / Subscribe; cannot be Signaled from outside)
    ClearedEvent<public><final>:listenable(tuple(agent, course_map_component, float)) = MakeProxyListenable(ClearedEventInternal)

    StateChangedEventInternal<private><final>:event(tuple(agent, ?core_state_tag)) = event(tuple(agent, ?core_state_tag)){}

    # Fires each time someone's state (a core_state_tag subclass) changes, with (player, new state tag). When the state is removed (leaving, round end) it is (player, false)
    #   (Await / Subscribe; cannot be Signaled from outside). Read the current state itself with Agent.HasPlayerTag[...]
    StateChangedEvent<public><final>:listenable(tuple(agent, ?core_state_tag)) = MakeProxyListenable(StateChangedEventInternal)

    StateTags<private>:player_tag_holder = player_tag_holder{}
    EntityTags<private>:core_entity_tags = core_entity_tags{}
    var<private> Manager:?player_manager_component = false
    var<private> Subscriptions:[]cancelable = array{}
    var<private> Lobby:?flow_lobby_component = false
    var<private> Stage:?result_stage_component = false
    var<private> Record:?course_record_component = false
    # Subscriptions to the world's maps and map select (once, in BindWorld)
    var<private> WorldBound:logic = false
    # Per-player flows (one RunPlayer each; created on join or round start, stopped on leave or round end)
    var<private> Flows:[agent]flow_player_flow = map{}
    # Uses fort_round_manager: when a round ends, everyone's flow is cleaned up (UI closed too); when the next round starts, it restarts from the lobby (no flow or UI is left over while editing in UEFN)
    RoundWatch<private>:round_watcher = round_watcher{}
    # Whether a fort_round_manager exists (if not, e.g. in tests, players enter the lobby as soon as they join)
    var<private> HasRoundManager:logic = false
    # True during a round (OnRoundStarted to OnRoundEnded). The lobby and map select (UI) exist only then
    var<private> InRound:logic = false

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        EntityTags.Add(Entity, flow_game_tag{})
        # The record owner (CourseSystem's course_record_component). Created if not on the same entity
        if (FoundRecord := Entity.GetComponent[course_record_component]):
            set Record = option{FoundRecord}
        else:
            MadeRecord := course_record_component{Entity := Entity}
            Entity.AddComponents(array{MadeRecord})
            set Record = option{MadeRecord}
        # Resolve Manager before subscribing to rounds (mid-round, SubscribeRoundStarted calls back right after subscribing, and GetPlayers uses Manager)
        if (Found := Entity.ResolveScopedComponent(Manager, player_manager_component)?):
            set Manager = option{Found}
        # The UI shown at game start (the lobby's map select) also comes from OnRoundStarted
        set HasRoundManager = RoundWatch.Start(Entity, OnRoundStarted, OnRoundEnded)
        if (Found := Manager?):
            set Subscriptions += array{Found.PlayerAddedEvent.Subscribe(OnPlayerAdded), Found.PlayerRemovedEvent.Subscribe(OnPlayerRemoved)}
            for (Slot : Found.GetSlots()):
                OnPlayerAdded(Slot.Player)
        else:
            Print("[flow_game_component] player_manager_component not found (put it on the same entity)")

    OnEndSimulation<override>():void =
        RoundWatch.Stop()
        StopAllFlows()
        for (Each : Subscriptions):
            Each.Cancel()
        set Subscriptions = array{}
        StateTags.RemoveAll()
        EntityTags.RemoveAll()
        set Manager = false
        set Lobby = false
        set Stage = false
        set Record = false
        set WorldBound = false
        (super:)OnEndSimulation()

    OnSimulate<override>()<suspends>:void =
        # Subscribe after the other top-level entities (maps, lobby) have added their role tags
        Sleep(0.0)
        BindWorld()

    # Subscribes to map clears in the world (course_map_component.ClearedEvent) and to map select's "chosen" (map_select_component.ChosenEvent). Once only
    #   The senders (maps, map select) do not know the game root; this side goes and listens
    BindWorld<private>():void =
        if (WorldBound?):
            return
        set WorldBound = true
        var MapCount:int = 0
        for (Tagged : Entity.FindWorldTagged(course_map_tag), Map := Tagged.GetComponent[course_map_component]):
            set MapCount += 1
            set Subscriptions += array{Map.ClearedEvent.Subscribe(map_cleared_handler{Game := Self, Map := Map}.Handle)}
        if (MapSelect := FindMapSelect[]):
            set Subscriptions += array{MapSelect.ChosenEvent.Subscribe(OnMapChosen)}
        else:
            Print("[flow_game_component] The lobby (flow_lobby_tag) has no map select (map_select_component); maps cannot be chosen")
        GameLog("world bound: {MapCount} maps")

    OnMapChosen<private>(Payload:tuple(agent, course_map_component)):void =
        ChooseMap(Payload(0), Payload(1))

    # Removes Agent's current state tag (a core_state_tag subclass) and sets Tag (one state per player)
    # On every state change, ends all orb effects the player has (the PickupSystem): starting a map, clearing and returning to the lobby all reset them
    SetState<public>(Agent:agent, Tag:core_state_tag):void =
        StateTags.Remove(Agent)
        StateTags.Add(Agent, Tag)
        Entity.EndPickupEffectsFor(Agent)
        StateChangedEventInternal.Signal((Agent, option{Tag}))

    FindRunner<public>(Agent:agent)<decides><transacts>:flow_runner_component =
        Motor := Entity.FindCharacterMotorFor[Agent]
        Motor.Entity.GetComponent[flow_runner_component]

    OnPlayerAdded<private>(Player:player):void =
        GameLog("player added")
        # Mid-round, start the flow right away. Outside a round (before it starts, while editing), OnRoundStarted starts it
        if (InRound? or not HasRoundManager?):
            StartFlow(Player)

    OnPlayerRemoved<private>(Player:player):void =
        if (Found := Record?):
            Found.Forget(Player)
        if (Flow := Flows[Player]):
            # Stop the flow (cleanup is RunPlayer's defer: LeaveFlow)
            Flow.StopEvent.Signal()
        else:
            Cleanup(Player)

    # Round started (OnRoundStarted): starts everyone's flow (enter the lobby, open the map select UI). Same for the first round and any later one
    OnRoundStarted<private>()<suspends>:void =
        # Every part is told of the start in turn. Wait a frame, so that the screens have been told too and can be shown
        Sleep(0.0)
        set InRound = true
        GameLog("round started: lobby")
        for (Player : GetPlayers()):
            StartFlow(Player)

    # Round ended (OnRoundEnded): stops everyone's flow (LeaveFlow cleans up the result screen, map, state tag and effects). The Library's player_widget_component always closes the screens
    OnRoundEnded<private>():void =
        set InRound = false
        GameLog("round ended: cleanup")
        StopAllFlows()

    GetPlayers<private>()<transacts>:[]player =
        if (Found := Manager?):
            for (Slot : Found.GetSlots()):
                Slot.Player
        else:
            array{}

    # ---- One player's flow ----

    # Starts Agent's flow (if one is running, stops it first and starts over)
    StartFlow<private>(Agent:agent):void =
        if (Old := Flows[Agent]):
            Old.StopEvent.Signal()
        Made := flow_player_flow{}
        if (set Flows[Agent] = Made) {}
        spawn{RunPlayer(Agent, Made)}

    StopAllFlows<private>():void =
        for (Agent -> Flow : Flows):
            Flow.StopEvent.Signal()

    # One player's flow: lobby -> choose a map -> run -> (clear -> result screen) or (retire) -> lobby ..., repeated until stopped (StopEvent)
    #   On leave, round end, or when this component stops, the race ends whichever wait is in progress and the deferred LeaveFlow cleans up (the only cleanup point)
    RunPlayer<private>(Agent:agent, Flow:flow_player_flow)<suspends>:void =
        defer:
            LeaveFlow(Agent, Flow)
        race:
            Flow.StopEvent.Await()
            loop:
                EnterLobby(Agent)
                # A screen covered by a retire is revealed after the player is placed in the lobby
                if (Covered := Flow.Covered?):
                    set Flow.Covered = false
                    Covered.Reveal(Agent)
                Map := AwaitChosenMap(Flow)
                if (Runner := FindRunner[Agent]):
                    StartRun(Agent, Runner, Map)
                    Outcome := AwaitOutcome(Flow)
                    if (Clear := Outcome?):
                        ShowClearAndResult(Agent, Clear, Flow)
                        GameLog("back to lobby")
                    else:
                        LeaveRunForRetire(Agent, Runner, Flow)
                else:
                    Print("[flow_game_component] Cannot start: custom character (flow_runner_component) not found")

    # Cleanup when a flow ends (RunPlayer's defer). If it is the player's current flow, also removes it from the registry
    LeaveFlow<private>(Agent:agent, Flow:flow_player_flow):void =
        Cleanup(Agent)
        if (Current := Flows[Agent], Current = Flow):
            set Flows = Flows.RemoveKey(Agent)

    # Cleans up Agent's result screen, map group, run, state tag and orb effects (safe to call repeatedly)
    Cleanup<private>(Agent:agent):void =
        if (Found := FindStage[]):
            Found.EndResult(Agent)
        # Even when leaving mid-run, do not stay in the map's group (otherwise gimmicks do not reset when the next player enters)
        if (Map := Entity.FindCourseMapOf[Agent]):
            Map.LeavePlayer(Agent)
        if (Runner := FindRunner[Agent]):
            Runner.LeaveMap()
        if (StateTags.Has[Agent]):
            StateTags.Remove(Agent)
            StateChangedEventInternal.Signal((Agent, false))
        Entity.EndPickupEffectsFor(Agent)

    # To the lobby: core_in_lobby_tag, leave the map, place at a lobby spot, open map select
    EnterLobby<private>(Agent:agent)<suspends>:void =
        SetState(Agent, core_in_lobby_tag{})
        MaybeRunner := AwaitRunner(Agent)
        if (Map := Entity.FindCourseMapOf[Agent]):
            Map.LeavePlayer(Agent)
        if (Runner := MaybeRunner?):
            Runner.LeaveMap()
            if (FoundLobby := FindLobby[]):
                Spot := FoundLobby.TakeNextSpot()
                Runner.PlaceAt(FoundLobby.GetSpotPosition(Spot), FoundLobby.GetSpotYawDegrees())
                GameLog("lobby: runner placed at spot {Spot}")
        else:
            Print("[flow_game_component] No custom character (flow_runner_component) after waiting {RunnerWaitSeconds} seconds (check the loadout prefab)")
        BindWorld()
        if (MapSelect := FindMapSelect[]):
            MapSelect.OpenFor(Agent)
            if (MapSelect.IsShownFor[Agent]):
                GameLog("lobby: map select opened ({MapSelect.GetMaps().Length} maps)")
            else:
                GameLog("lobby: map select NOT shown (outside round or refused)")
        else:
            Print("[flow_game_component] Lobby (flow_lobby_tag) or map select (map_select_component) not found")

    # Map select (map_select_component on the lobby's entity). Fails if missing
    FindMapSelect<private>()<decides><transacts>:map_select_component =
        FindLobby[].Entity.GetComponent[map_select_component]

    # Waits until a map is chosen (ChooseMap delivers it only while waiting)
    AwaitChosenMap<private>(Flow:flow_player_flow)<suspends>:course_map_component =
        set Flow.AwaitingChoice = true
        defer:
            set Flow.AwaitingChoice = false
        Flow.ChosenEvent.Await()

    # Map select's "chosen" (map_select_component.ChosenEvent). Passes only unlocked maps, for players waiting in the lobby, on to the flow
    #   A second delivery while the screen is covered or during a run (list and 3D map, PerformAction from code) is not passed on
    ChooseMap<private>(Agent:agent, Map:course_map_component):void =
        if (not Agent.HasPlayerTag[core_in_lobby_tag]):
            return
        # Even with the card disabled, it can arrive by another route, so check here too
        if (Found := Record?, not Found.IsUnlocked[Agent, Map]):
            GameLog("map locked: {Map.MapId} (requires {Map.RequiresMapId})")
            return
        if (Flow := Flows[Agent], Flow.AwaitingChoice?):
            Flow.ChosenEvent.Signal(Map)

    # Entering a map: cover the screen, and while covered place the player at the start and begin the run. The reveal is a separate task (so waiting for crystal or retire starts at once). Without a transition, immediately
    StartRun<private>(Agent:agent, Runner:flow_runner_component, Map:course_map_component)<suspends>:void =
        MaybeTransition:?ui_screen_transition_component = if (Found := Runner.FindTransition[]) then option{Found} else false
        if (Found := MaybeTransition?):
            Found.Cover(Agent)
        # A stage kept as prefabs is spawned here, while the screen is covered. Wait a frame so its components have started
        JustLoaded := Map.LoadStage()
        if (JustLoaded?):
            Sleep(0.0)
        if (Map.GetPlayerCount() = 0):
            Map.ResetGimmicks()
        Map.JoinPlayer(Agent)
        # The result stage comes along to this map, so that it is already near when the run is cleared (see result_stage_component.MoveNear)
        if (ResultStage := FindStage[]):
            ResultStage.MoveNear(Map.GetSpawnPosition())
        SetState(Agent, core_playing_tag{})
        Runner.BeginRun(Map)
        GameLog("run start: {Map.MapId}")
        if (Found := MaybeTransition?):
            spawn{RevealAfterHold(Found, Agent)}

    # Stay covered until the map select card animation (grow and vanish) ends, then reveal
    RevealAfterHold<private>(Transition:ui_screen_transition_component, Agent:agent)<suspends>:void =
        Sleep(EnterHoldSeconds)
        Transition.Reveal(Agent)

    # During a run: waits for a clear (delivered by OnCleared) or a retire (delivered by Retire). The clear data on clear, false on retire
    AwaitOutcome<private>(Flow:flow_player_flow)<suspends>:?flow_clear =
        set Flow.AwaitingOutcome = true
        defer:
            set Flow.AwaitingOutcome = false
        race:
            block:
                Clear := Flow.ClearedEvent.Await()
                option{Clear}
            block:
                Flow.RetiredEvent.Await()
                false

    # Agent stops running (retire). Does nothing if not running. Cover the screen -> leave the map -> lobby (open map select) -> reveal
    Retire<public>(Agent:agent):void =
        if (Agent.HasPlayerTag[core_playing_tag], Flow := Flows[Agent], Flow.AwaitingOutcome?):
            GameLog("retire")
            Flow.RetiredEvent.Signal()

    # Retire: to prevent movement while covered, first set the lobby state (holds the body, stops the timer), leave the map, then cover the screen (revealed after placement in the lobby: RunPlayer)
    LeaveRunForRetire<private>(Agent:agent, Runner:flow_runner_component, Flow:flow_player_flow)<suspends>:void =
        SetState(Agent, core_in_lobby_tag{})
        if (Map := Entity.FindCourseMapOf[Agent]):
            Map.LeavePlayer(Agent)
        Runner.LeaveMap()
        if (Found := Runner.FindTransition[]):
            Found.Cover(Agent)
            set Flow.Covered = option{Found}

    # A playing player touched a map's crystal (course_map_component.ClearedEvent). Accepted only for a runner on their current map
    #   Stops the timer and records right there (on the touch frame); the rest (effect, result screen) is handed to that player's flow
    OnCleared<internal>(Agent:agent, Map:course_map_component, Crystal:course_crystal_component):void =
        if (Agent.HasPlayerTag[core_playing_tag], Flow := Flows[Agent], Flow.AwaitingOutcome?, Runner := FindRunner[Agent], Current := Runner.FindCurrentMap[], Current = Map):
            SetState(Agent, core_clearing_tag{})
            Seconds := Runner.FinishRun()
            # Read the previous best before deciding whether this is a new record
            Previous:?float = if (Found := Record?, Best := Found.GetBestSeconds[Agent, Map.MapId]) then option{Best} else false
            NewBest:logic = if (Found := Record?) then Found.RecordTime(Agent, Map.MapId, Seconds) else false
            GameLog("cleared: {Map.MapId} in {FormatSeconds(Seconds)}{if (NewBest?) then " (new best)" else ""}")
            ClearedEventInternal.Signal((Agent, Map, Seconds))
            # If not a new record, show the current best (unchanged, since it was not beaten) in small text
            Flow.ClearedEvent.Signal(flow_clear{Map := Map, Seconds := Seconds, NewBest := NewBest, Best := if (NewBest?) then false else Previous, Origin := Crystal.GetPosition()})

    # Seconds the screen stays covered after the result stage's camera was switched on
    ResultCameraSettleSeconds<private>:float = 0.3

    # Clear effect -> result screen (returns when done; the lobby is next)
    #   The screen transition is UI (ui_screen_transition_component). Covers over CoverSeconds with the burst pattern (ClearCoverPattern), from where the crystal (Origin) appears on the player's screen
    #   While covered, moves to the stage (body at GetBodyPosition: behind the camera if there is a show cube) and reveals from where the show cube appears in the stage camera (GetCameraTransform, CameraFieldOfViewDegrees)
    #   Without the transition part, just waits the time and continues. If stopped midway (leave, round end), LeaveFlow ends the result screen
    ShowClearAndResult<private>(Agent:agent, Clear:flow_clear, Flow:flow_player_flow)<suspends>:void =
        MaybeStage:?result_stage_component = if (Found := FindStage[]) then option{Found} else false
        MaybeTransition:?ui_screen_transition_component = if (Runner := FindRunner[Agent], Found := Runner.FindTransition[]) then option{Found} else false
        # The stage's set is picked and put in place now, while the cover closes
        if (Found := MaybeStage?):
            Found.PrepareResult()
        if (Transition := MaybeTransition?):
            Center := Transition.ScreenRatioFor(Agent, Clear.Origin + vector3{Up := ClearCrystalFocusUpCm()})
            Transition.CoverFrom(Agent, Center, ?Pattern := option{ClearCoverPattern()}, ?Seconds := option{CoverSeconds})
        else:
            Sleep(CoverSeconds)
        Clear.Map.LeavePlayer(Agent)
        if (Runner := FindRunner[Agent]):
            Runner.LeaveMap()
            if (Found := MaybeStage?):
                # If the stage has a show cube (result_show_component), the real body goes behind the camera (GetBodyPosition). Otherwise the stand spot
                Runner.PlaceAt(Found.GetBodyPosition(), Found.GetStandYawDegrees())
        SetState(Agent, core_result_tag{})
        if (Found := MaybeStage?):
            Found.BeginResult(Agent, Clear.Seconds, Clear.NewBest, Clear.Best)
            GameLog("result shown")
            # Stay covered for a moment more, so the first frames of the new view are not seen
            Sleep(ResultCameraSettleSeconds)
            if (Transition := MaybeTransition?):
                # The view has only just switched to the stage camera in BeginResult, so compute from the stage camera's position, rotation and field of view, not from the player's camera (ScreenRatioFor)
                #   The center is the show cube's core (where BeginResult placed its first shape). Without a show cube, ResultFocusUpCm above the stand spot
                Focus := Found.GetFocusPosition()
                Center := Transition.ScreenRatioInView(Found.GetCameraTransform(), Found.CameraFieldOfViewDegrees, Focus)
                Transition.RevealFrom(Agent, Center, ?Pattern := option{ClearRevealPattern()}, ?Seconds := option{RevealSeconds})
        else:
            Print("[flow_game_component] Result stage (result_stage_tag) not found. Time {FormatSeconds(Clear.Seconds)}")
            if (Transition := MaybeTransition?):
                Transition.Reveal(Agent)
        # ResultSeconds counts from the start of the reveal (subtract the seconds spent revealing)
        Sleep(Max(ResultSeconds - (if (MaybeTransition?) then RevealSeconds else 0.0), 0.0))
        # Cover the screen before the stage camera lets go (the view falls back to the player's own camera, somewhere behind the stage);
        #   the lobby reveals it once the player is placed there, as after a retire
        if (Transition := MaybeTransition?):
            Transition.Cover(Agent)
            set Flow.Covered = option{Transition}
        if (Found := MaybeStage?):
            Found.EndResult(Agent)

    # Waits for Agent's custom character (flow_runner_component) to exist (up to RunnerWaitSeconds; checks every 0.1 s)
    AwaitRunner<private>(Agent:agent)<suspends>:?flow_runner_component =
        Deadline := GetSimulationElapsedTime() + RunnerWaitSeconds
        var Result:?flow_runner_component = false
        loop:
            if (Found := FindRunner[Agent]):
                set Result = option{Found}
                break
            if (GetSimulationElapsedTime() >= Deadline):
                break
            Sleep(0.1)
        Result

    # The lobby (flow_lobby_component on the entity tagged flow_lobby_tag). Cached once found
    FindLobby<private>()<decides><transacts>:flow_lobby_component =
        if (Known := Lobby?):
            Known
        else:
            Candidates := for (Tagged : Entity.FindWorldTagged(flow_lobby_tag), Each := Tagged.GetComponent[flow_lobby_component]):
                Each
            First := Candidates[0]
            if (Candidates.Length > 1):
                Print("[flow_game_component] Found {Candidates.Length} entities with flow_lobby_tag (keep only one; using the first found)")
            set Lobby = option{First}
            First

    # The result stage (result_stage_component on the entity tagged result_stage_tag). Cached once found
    FindStage<private>()<decides><transacts>:result_stage_component =
        if (Known := Stage?):
            Known
        else:
            Candidates := for (Tagged : Entity.FindWorldTagged(result_stage_tag), Each := Tagged.GetComponent[result_stage_component]):
                Each
            First := Candidates[0]
            if (Candidates.Length > 1):
                Print("[flow_game_component] Found {Candidates.Length} entities with result_stage_tag (keep only one; using the first found)")
            set Stage = option{First}
            First

# The world's game root (flow_game_component on the flow_game_tag entity). Fails if missing
(InEntity:entity).FindFlowGame<public>()<decides><transacts>:flow_game_component =
    InEntity.FindWorldTagged(flow_game_tag)[0].GetComponent[flow_game_component]
