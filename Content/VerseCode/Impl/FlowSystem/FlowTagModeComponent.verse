using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { /Verse.org/Colors }
using { /Verse.org/Random }
using { Library.SceneGraphSystem }
using { Library.PlayerSystem }
using { Package.CharacterSystem }
using { Package.PickupSystem }
using { Library.WidgetSystem }
using { CoreSystem }
using { UiSystem }
using { CourseSystem }
using { MapSelectSystem }
using { FlowSystem.TooltipKit }
using { CoreSystem.TagKit }

# What it does: the rules of the Tag mode (trial). On every map whose course_map_component.Mode is "tag", while players are on it, a round
#   runs for RoundSeconds with one of three rules (the first player's choice on the Tag tab; map_select_mode_tab_component "Rule"):
#     Classic   one participant is IT; a touch passes it on (no tag-backs for ImmuneSeconds); whoever is IT when the time is up loses
#     Spread    everyone IT touches becomes IT too; those still free when the time is up win (it ends early when nobody is left)
#     Knockout  whoever IT touches is out (an NPC vanishes, a player goes back to the lobby); IT wins by catching everyone in time
#   A text at the top tells each player their role, how many are left and the time.
#   NPCs: with a single player, NPCs join by themselves; with two or more they stay out unless the players switch them on (SetNpcs /
#   ToggleNpcs; the hold-Secondary menu on a tag map offers it). Each NPC is the BotPrefab with a character from the cast (flow_tag_trait),
#   steered by flow_tag_bot_component. The level (tab choice "Level": Easy / Normal / Hard) sets how many there are, how fast they run and
#   how quickly they react; "Size" = 1 on 1 brings a single NPC, and "Start" (Random / Chase / Run) decides who is IT first
# Placement: the game root (same entity as flow_game_component, which sends players back with Retire)
# When: from start until it stops, looking every TickSeconds
# Events: TaggedEvent (a player became IT)
# Requires: maps with Mode = tag (map JSON "mode": "tag"), flow_game_component on the same entity, BotPrefab for NPCs
flow_tag_mode_component<public> := class<final_super>(component):

    # Length of a round (seconds). Default 60
    @editable:
        ToolTip := TagRoundSecondsToolTip
        Categories := array{FlowTagCategory}
    RoundSeconds<public>:float = 60.0
    # Bodies closer than this (center to center, cm) tag. Default 130
    @editable:
        ToolTip := TagTouchDistanceToolTip
        Categories := array{FlowTagCategory}
    TouchDistanceCm<public>:float = 130.0
    # Seconds after a tag during which nobody can be tagged (in Classic: no tag-backs). Default 1.5
    @editable:
        ToolTip := TagImmuneSecondsToolTip
        Categories := array{FlowTagCategory}
    ImmuneSeconds<public>:float = 1.5
    # Seconds the result stays before everyone returns to the lobby. Default 4
    @editable:
        ToolTip := TagResultSecondsToolTip
        Categories := array{FlowTagCategory}
    ResultSeconds<public>:float = 4.0
    # The NPC's prefab (a body with flow_tag_bot_component). Without it there are no NPCs
    @editable:
        ToolTip := TagBotPrefabToolTip
        Categories := array{FlowTagCategory}
    BotPrefab<public>:concrete_subtype(entity) = entity
    # How many NPCs join on Normal (Easy has one fewer, Hard two more). Default 3
    @editable:
        ToolTip := TagBotCountToolTip
        Categories := array{FlowTagCategory}
    BotCount<public>:int = 3
    # Middle of the arena, measured from the map's start (cm; the map root itself sits at the world origin, so it cannot be the reference),
    #   and how far NPCs may go from it along each axis. Defaults fit the Tag Arena (28 x 28 cells, start 8 cells before the middle)
    @editable:
        ToolTip := TagArenaCenterToolTip
        Categories := array{FlowTagCategory}
    ArenaCenterCm<public>:vector3 = vector3{Forward := 800.0}
    @editable:
        ToolTip := TagArenaHalfSizeToolTip
        Categories := array{FlowTagCategory}
    ArenaHalfSizeCm<public>:float = 1300.0

    # What an NPC gets from an orb: the orb's name (pickup_component.DisplayName) starts with one of these words. NPCs cannot swing, so the
    #   Swing orb is on the leap list. An orb on none of the lists (Random, ...) gives one of the three at random
    @editable:
        ToolTip := TagBotSpeedOrbNamesToolTip
        Categories := array{FlowTagCategory}
    BotSpeedOrbNames<public>:[]string = TagSpeedOrbNames
    @editable:
        ToolTip := TagBotDashOrbNamesToolTip
        Categories := array{FlowTagCategory}
    BotDashOrbNames<public>:[]string = TagDashOrbNames
    @editable:
        ToolTip := TagBotLeapOrbNamesToolTip
        Categories := array{FlowTagCategory}
    BotLeapOrbNames<public>:[]string = TagLeapOrbNames

    TickSeconds<private>:float = 0.1
    # An NPC this close to an orb (center to orb, cm) takes it
    BotPickupDistanceCm<private>:float = 130.0

    BotItemOf<private>(Pickup:pickup_component):flow_tag_item =
        Name := Pickup.DisplayName
        if (StartsWithAny[Name, BotSpeedOrbNames]):
            flow_tag_item.Speed
        else if (StartsWithAny[Name, BotDashOrbNames]):
            flow_tag_item.Dash
        else if (StartsWithAny[Name, BotLeapOrbNames]):
            flow_tag_item.Leap
        else:
            Roll := GetRandomInt(0, 2)
            case (Roll):
                0 => flow_tag_item.Speed
                1 => flow_tag_item.Dash
                _ => flow_tag_item.Leap

    # Succeeds if Text starts with one of Words
    StartsWithAny<private>(Text:string, Words:[]string)<decides><transacts>:void =
        Found := for (Word : Words, Word.Length > 0, Text.Slice[0, Word.Length] = Word):
            Word
        Found.Length > 0

    var<private> Rounds:[string]flow_tag_match = map{}
    var<private> Notice:?hud_notice = false
    var<private> Shown:[agent]logic = map{}

    TaggedEventInternal<private><final>:event(?agent) = event(?agent){}

    # Fires each time someone becomes IT: the player, or false when it is an NPC (Await / Subscribe; cannot be signaled from outside)
    TaggedEvent<public><final>:listenable(?agent) = MakeProxyListenable(TaggedEventInternal)

    OnSimulate<override>()<suspends>:void =
        Made := Entity.MakeHudNotice(TagNoticeYRatio, TagNoticeTextSize, ?TextColor := ThemeWhite(), ?BackgroundColor := ThemePanelColor(), ?BackgroundOpacity := ThemePanelOpacity())
        set Notice = option{Made}
        loop:
            Sleep(TickSeconds)
            Step()

    OnEndSimulation<override>():void =
        for (MapId -> Match : Rounds):
            RemoveBots(Match)
        set Notice = false
        set Rounds = map{}
        (super:)OnEndSimulation()

    # Succeeds if NPCs are playing on Map right now
    HasNpcs<public>(Map:course_map_component)<decides><transacts>:void =
        Rounds[Map.MapId].Bots.Length > 0

    # Switches the NPCs of Map's round on or off (stays until the round ends; switching on again brings a fresh set)
    SetNpcs<public>(Map:course_map_component, On:logic):void =
        if (Match := Rounds[Map.MapId]):
            set Match.NpcChoice = option{On}
            if (On?):
                set Match.BotsMade = false

    # Switches the NPCs of Map's round the other way
    ToggleNpcs<public>(Map:course_map_component):void =
        SetNpcs(Map, logic{not HasNpcs[Map]})

    Step<private>():void =
        Now := GetSimulationElapsedTime()
        var Playing:[agent]logic = map{}
        for (Tagged : Entity.FindWorldTagged(course_map_tag), Map := Tagged.GetComponent[course_map_component], Map.Mode = TagModeName):
            Players := Map.GetPlayers()
            if (Players.Length = 0):
                if (Old := Rounds[Map.MapId]):
                    RemoveBots(Old)
                set Rounds = Rounds.RemoveKey(Map.MapId)
            else:
                Match := if (Found := Rounds[Map.MapId]) then Found else StartRound(Map.MapId, Players, Now)
                if (Match.Phase <> flow_tag_phase.Finished):
                    StepRound(Map, Match, Players, Now)
                    for (Player : Players, not Match.Out.Find[Player]):
                        if (set Playing[Player] = true) {}
                else:
                    # The result (or "you are out") stays on the screen until the player has left
                    for (Player : Players):
                        if (set Playing[Player] = true) {}
        # Clear the text of players who are no longer playing tag
        if (Found := Notice?):
            for (Agent -> On : Shown, not Playing[Agent]):
                Found.ClearFor(Agent)
            set Shown = Playing

    # A new round, played by the first player's choices on the Tag tab (the defaults if the tab is missing)
    StartRound<private>(MapId:string, Players:[]agent, Now:float):flow_tag_match =
        Settings := if (Tab := Entity.FindModeTab[TagModeName], First := Players[0]) then MakeTagSettings(Tab, First) else flow_tag_settings{}
        Match := flow_tag_match{Settings := Settings, EndsAt := Now + RoundSeconds}
        if (set Rounds[MapId] = Match) {}
        Match

    StepRound<private>(Map:course_map_component, Match:flow_tag_match, Players:[]agent, Now:float):void =
        UpdateNpcs(Map, Match, Players)
        Humans := for (Player : Players, not Match.Out.Find[Player], Body := Entity.FindCharacterMotorFor[Player]):
            flow_tag_member{Body := Body, Agent := option{Player}}
        Members := Humans + Match.Bots
        KeepSomeoneIt(Match, Humans, Members, Now)
        TagTouched(Match, Members, Now)
        Runners := for (Member : Members, not Match.IsIt[Member.Body], not Match.IsOut[Member]):
            Member
        StepNpcs(Map, Match, Runners)
        Left := Max(Match.EndsAt - Now, 0.0)
        ShowStatus(Match, Humans, Members, Runners.Length, Left)
        # The end: time, or nobody left to catch (Spread and Knockout)
        if (Left <= 0.0 or (Match.Settings.Rule <> flow_tag_rule.Classic, Runners.Length = 0)):
            set Match.Phase = flow_tag_phase.Finished
            spawn{Finish(Match, Humans, Runners)}

    # NPCs in or out: the players' choice, or by themselves while a single player is on the map
    UpdateNpcs<private>(Map:course_map_component, Match:flow_tag_match, Players:[]agent):void =
        WantBots := if (Choice := Match.NpcChoice?) then Choice else logic{Players.Length = 1}
        if (WantBots?, not Match.BotsMade?):
            SpawnBots(Map, Match)
        else if (not WantBots?, Match.Bots.Length > 0):
            RemoveBots(Match)

    # Every IT must still be taking part; with none left, someone is picked
    KeepSomeoneIt<private>(Match:flow_tag_match, Humans:[]flow_tag_member, Members:[]flow_tag_member, Now:float):void =
        set Match.Its = for (Body : Match.Its, Member : Members, Member.Body = Body):
            Body
        if (Match.Its.Length = 0, Pick := PickIt[Match, Humans, Members]):
            set Match.Its = array{Pick.Body}
            set Match.Phase = flow_tag_phase.Playing
            Announce(Match, Pick, Now)

    # A tag: an IT touches someone who is not
    TagTouched<private>(Match:flow_tag_match, Members:[]flow_tag_member, Now:float):void =
        if (Now >= Match.ImmuneUntil):
            Touched := for (Hunter : Match.Its, Other : Members, not Match.IsIt[Other.Body], Distance(Other.Body.GetCenter(), Hunter.GetCenter()) < TouchDistanceCm):
                Other
            if (Caught := Touched[0]):
                ApplyTag(Match, Caught, Now)

    # Lets every NPC take the orbs it reaches, think and steer
    StepNpcs<private>(Map:course_map_component, Match:flow_tag_match, Runners:[]flow_tag_member):void =
        Center := Map.GetSpawnPosition() + ArenaCenterCm
        Pickups := for (Pickup : Map.Entity.FindDescendantComponents(pickup_component), Pickup.IsAvailable[]):
            Pickup
        Items := for (Pickup : Pickups):
            flow_tag_item_spot{Position := Pickup.Entity.GetGlobalTransform().Translation, Kind := BotItemOf(Pickup)}
        for (Member : Match.Bots, Brain := Member.Bot?):
            IsIt := logic{Match.IsIt[Member.Body]}
            Here := Member.Body.GetCenter()
            Brain.SetIt(IsIt)
            TakeOrbs(Brain, Here, Pickups)
            Others := for (Other : Runners, Other.Body <> Member.Body):
                (Other.Body.GetCenter(), Other.Body.GetVelocity())
            Threat:?vector3 = if (IsIt?) then false else FindNearestIt(Match, Here)
            Brain.Think(flow_tag_view{IsIt := IsIt, ItPosition := Threat, Others := Others, Items := Items, Center := Center, HalfSizeCm := ArenaHalfSizeCm}, TickSeconds)
            # An NPC that fell out of the arena comes back to the middle
            if (Here.Up < Center.Up - TagBotFallDepthCm):
                Member.Body.SetVelocity(vector3{})
                Member.Body.TeleportTo(Center + vector3{Up := TagBotReturnLiftCm})

    # An NPC that reaches an orb takes it: the orb is gone for everyone until it comes back, and the NPC carries its own version of the item
    TakeOrbs<private>(Brain:flow_tag_bot_component, Here:vector3, Pickups:[]pickup_component):void =
        for (Pickup : Pickups, Brain.WantsItem[], Pickup.IsAvailable[], Distance(Pickup.Entity.GetGlobalTransform().Translation, Here) < BotPickupDistanceCm):
            Kind := BotItemOf(Pickup)
            Taken := Pickup.Consume()
            if (Taken?):
                Brain.GiveItem(Kind)

    # Where the IT nearest to Here is (false while nobody is IT)
    FindNearestIt<private>(Match:flow_tag_match, Here:vector3)<transacts>:?vector3 =
        var Nearest:?vector3 = false
        var NearestCm:float = Inf
        for (Hunter : Match.Its, Gap := Distance(Hunter.GetCenter(), Here), Gap < NearestCm):
            set NearestCm = Gap
            set Nearest = option{Hunter.GetCenter()}
        Nearest

    # Writes each player's line at the top of the screen
    ShowStatus<private>(Match:flow_tag_match, Humans:[]flow_tag_member, Members:[]flow_tag_member, RunnersLeft:int, SecondsLeft:float):void =
        Seconds := if (Whole := Ceil[SecondsLeft]) then Whole else 0
        if (Found := Notice?):
            for (Human : Humans, Player := Human.Agent?):
                Found.SetFor(Player, StatusMessage(Match, Members, logic{Match.IsIt[Human.Body]}, RunnersLeft, Seconds))

    # Who becomes IT when there is none. The very first time the Start choice decides: Chase = the first player, Run = an NPC
    #   (a player only if there is no NPC); otherwise, and later in the round, anyone at random
    PickIt<private>(Match:flow_tag_match, Humans:[]flow_tag_member, Members:[]flow_tag_member)<decides><transacts>:flow_tag_member =
        Start := if (Match.Phase = flow_tag_phase.Waiting) then Match.Settings.Start else flow_tag_start.Random
        if (Start = flow_tag_start.Chase, First := Humans[0]):
            First
        else if (Start = flow_tag_start.Run, Match.Bots.Length > 0):
            Match.Bots[GetRandomInt(0, Match.Bots.Length - 1)]
        else:
            Members[GetRandomInt(0, Members.Length - 1)]

    # What a tag does under the round's rule
    ApplyTag<private>(Match:flow_tag_match, Caught:flow_tag_member, Now:float):void =
        case (Match.Settings.Rule):
            flow_tag_rule.Classic =>
                set Match.ImmuneUntil = Now + ImmuneSeconds
                set Match.Its = array{Caught.Body}
                Announce(Match, Caught, Now)
            flow_tag_rule.Spread =>
                set Match.ImmuneUntil = Now + Min(ImmuneSeconds, TagShortImmuneSeconds)
                set Match.Its += array{Caught.Body}
                Announce(Match, Caught, Now)
            flow_tag_rule.Knockout =>
                set Match.ImmuneUntil = Now + Min(ImmuneSeconds, TagShortImmuneSeconds)
                KnockOut(Match, Caught)

    # An NPC simply vanishes; a player goes back to the lobby
    KnockOut<private>(Match:flow_tag_match, Caught:flow_tag_member):void =
        if (Caught.Bot?):
            Caught.Body.Entity.RemoveFromParent()
            set Match.Bots = for (Each : Match.Bots, Each.Body <> Caught.Body):
                Each
        else if (Player := Caught.Agent?):
            set Match.Out += array{Player}
            spawn{SendOut(Match, Player)}

    # Tells the world that Member is IT now (the event for players; NPCs get their mark from the think loop)
    Announce<private>(Match:flow_tag_match, Member:flow_tag_member, Now:float):void =
        set Match.ImmuneUntil = Max(Match.ImmuneUntil, Now + Min(ImmuneSeconds, TagShortImmuneSeconds))
        TaggedEventInternal.Signal(Member.Agent)

    # A knocked-out player: told so, then back to the lobby
    SendOut<private>(Match:flow_tag_match, Player:agent)<suspends>:void =
        if (Found := Notice?):
            Found.SetFor(Player, TagOutMessage)
        Sleep(TagOutSeconds)
        if (IsPlaying[Match, Player], Game := Entity.GetComponent[flow_game_component]):
            Game.Retire(Player)

    # The line a player sees during the round
    StatusMessage<private>(Match:flow_tag_match, Members:[]flow_tag_member, IsIt:logic, RunnersLeft:int, Seconds:int):message =
        case (Match.Settings.Rule):
            flow_tag_rule.Classic =>
                Names := for (Member : Members, Match.IsIt[Member.Body]):
                    Member.GetName()
                if (IsIt?) then TagItMessage(Seconds) else TagRunMessage(if (Name := Names[0]) then Name else "", Seconds)
            flow_tag_rule.Spread =>
                if (IsIt?) then TagHuntMessage(RunnersLeft, Seconds) else TagSpreadRunMessage(Match.Its.Length, Seconds)
            flow_tag_rule.Knockout =>
                if (IsIt?) then TagHuntMessage(RunnersLeft, Seconds) else TagKnockoutRunMessage(RunnersLeft, Seconds)

    # NPCs: bodies of BotPrefab around the middle of the arena, each with a different character from the cast; number, speed and
    #   reaction time come from the round's level
    SpawnBots<private>(Map:course_map_component, Match:flow_tag_match):void =
        set Match.BotsMade = true
        Center := Map.GetSpawnPosition() + ArenaCenterCm
        Count := if (Match.Settings.Duel?) then 1 else Max(BotCount + TagLevelBotCountDelta(Match.Settings.Level), 1)
        Speed := TagLevelSpeedMultiplier(Match.Settings.Level)
        Think := TagLevelThinkSeconds(Match.Settings.Level)
        Cast := Shuffle(TagCast)
        var Made:[]flow_tag_member = array{}
        for (Index := 0..Count - 1, Role := Cast[Mod[Index, Cast.Length]]):
            Body := BotPrefab{}
            Map.Entity.AddEntities(array{Body})
            Angle := (Index * 1.0) * 2.0 * PiFloat / (Count * 1.0)
            Spot := Center + vector3{Forward := Cos(Angle) * TagBotSpawnRadiusCm, Left := Sin(Angle) * TagBotSpawnRadiusCm, Up := TagBotSpawnLiftCm}
            if (Motor := Body.GetComponent[character_motor_component], Brain := Body.GetComponent[flow_tag_bot_component]):
                # Moved a moment after it is in the scene: moving a body made from a prefab in the same frame leaves its child meshes
                #   behind where it was created (UEFN v43.00; the same reason character_motor_component moves to its owner one frame late)
                spawn{PlaceLater(Motor, Brain, Spot, Speed, Think)}
                Brain.SetTraits(Role.Traits)
                set Brain.DisplayName = Role.Name
                set Made += array{flow_tag_member{Body := Motor, Bot := option{Brain}}}
            else:
                Print("[flow_tag_mode_component] BotPrefab has no character_motor_component / flow_tag_bot_component on its root (no NPC)")
                Body.RemoveFromParent()
        set Match.Bots = Made

    PlaceLater<private>(Motor:character_motor_component, Brain:flow_tag_bot_component, Spot:vector3, Speed:float, Think:float)<suspends>:void =
        Sleep(TagBotPlaceDelaySeconds)
        if (Motor.IsSimulating[]):
            Motor.SetVelocity(vector3{})
            Motor.TeleportTo(Spot)
            # The skill is set once the body has started (its speed factor is a modifier on the body)
            Brain.SetSkill(Speed, Think)

    RemoveBots<private>(Match:flow_tag_match):void =
        for (Member : Match.Bots):
            Member.Body.Entity.RemoveFromParent()
        set Match.Bots = array{}

    # Shows the result, then sends every player still on the map back to the lobby
    Finish<private>(Match:flow_tag_match, Humans:[]flow_tag_member, Runners:[]flow_tag_member)<suspends>:void =
        if (Found := Notice?):
            for (Human : Humans, Player := Human.Agent?):
                Found.SetFor(Player, ResultMessage(Match, logic{Match.IsIt[Human.Body]}, Runners.Length))
        Sleep(ResultSeconds)
        RemoveBots(Match)
        if (Game := Entity.GetComponent[flow_game_component]):
            for (Human : Humans, Player := Human.Agent?, IsPlaying[Match, Player]):
                Game.Retire(Player)

    # Succeeds while Player is still in this very match (they may have left and begun another run meanwhile)
    IsPlaying<private>(Match:flow_tag_match, Player:agent)<decides><transacts>:void =
        Player.HasPlayerTag[core_playing_tag]
        Rounds[Entity.FindCourseMapOf[Player].MapId] = Match

    # The line a player sees at the end
    ResultMessage<private>(Match:flow_tag_match, WasIt:logic, RunnersLeft:int):message =
        if (Match.Settings.Rule = flow_tag_rule.Classic):
            if (WasIt?) then TagLoseMessage else TagWinMessage
        else if (WasIt?):
            if (RunnersLeft = 0) then TagHunterWinMessage else TagHunterLoseMessage(RunnersLeft)
        else:
            TagSurvivedMessage
