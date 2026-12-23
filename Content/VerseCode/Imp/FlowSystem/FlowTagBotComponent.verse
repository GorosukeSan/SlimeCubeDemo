using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { /Verse.org/Random }
using { Library.SceneGraphSystem }
using { Library.CharacterSystem }
using { Library.CharacterSystem.MoveKit }

# Marks the child entity of a tag NPC that shows "I am IT" (its meshes are switched on while the bot is IT)
flow_tag_mark_component<public> := class<final_super>(component):

# What it does: the brain of a tag NPC. Each time the tag mode calls Think it looks at the situation (flow_tag_view) and steers the body
#   (walk input, jumps) according to its traits (flow_tag_trait; SetTraits). Not IT: flee when IT is inside its flee distance, otherwise do what
#   its traits like (wander, fetch items, stay with the group, tease IT, hide in a corner, doze). IT: chase a target chosen by its traits.
#   Items: a bot carries one (flow_tag_item; the tag mode hands it over when the bot reaches an orb, which is then gone for everyone until it
#   comes back). How strongly it goes for items and when it uses the one it carries come from its traits (GetFetchWeight, UseChance)
# Placement: the root of the tag NPC prefab, with character_motor_component, character_walk_component (side style Strafe is set at start),
#   character_jump_component and the look as children; a child with flow_tag_mark_component shows who is IT
# From outside: SetTraits / GetTraits, DisplayName, Think (called by flow_tag_mode_component), SetIt, WantsItem / GiveItem / FindHeldItem / UseItem
flow_tag_bot_component<public> := class<final_super>(component):

    # Name shown to players ("Daredevil is IT!"); set by the tag mode when it spawns the bot
    var<public> DisplayName:string = "Bot"

    var<private> Traits:[]flow_tag_trait = array{flow_tag_trait.Pure}
    var<private> Motor:?character_motor_component = false
    var<private> Walk:?character_walk_component = false
    var<private> Jump:?character_jump_component = false
    # Where it is heading while nothing chases it, and when it picks a new place
    var<private> Goal:vector3 = vector3{}
    var<private> NextGoalSeconds:float = 0.0
    # Sleepy: thinks again only after this time; dozing until this time
    var<private> NextThinkSeconds:float = 0.0
    var<private> DozeUntilSeconds:float = 0.0
    var<private> LastInput:vector3 = vector3{}
    # The item it carries and how many uses are left
    var<private> Held:?flow_tag_item = false
    var<private> Charges:int = 0
    # What an item it used is still doing (a modifier on the body) and until when
    var<private> Boost:?cancelable = false
    var<private> BoostUntilSeconds:float = 0.0
    var<private> NextUseSeconds:float = 0.0
    # How many items it has taken and used so far (for looking at how the traits play out)
    var<private> TakenCount:int = 0
    var<private> UsedCount:int = 0

    GetItemCounts<public>()<transacts>:tuple(int, int) =
        (TakenCount, UsedCount)

    # For noticing that it is stuck against something
    var<private> LastPosition:vector3 = vector3{}
    var<private> StuckSeconds:float = 0.0
    var<private> ZigzagSide:float = 1.0
    # Difficulty (SetSkill): a speed factor held as a modifier, and how long it keeps a decision before thinking again
    var<private> SkillSpeed:?cancelable = false
    var<private> ThinkSeconds:float = 0.15
    var<private> MarkedIt:?logic = false

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        if (Found := Entity.GetComponent[character_motor_component]):
            set Motor = option{Found}
        if (Found := Entity.GetComponent[character_walk_component]):
            set Walk = option{Found}
            # Plain "move where the input points" (the players' default turns the body with side input)
            Found.SetSideStyle(character_side_style.Strafe)
        if (Found := Entity.GetComponent[character_jump_component]):
            set Jump = option{Found}
        SetIt(false)

    OnEndSimulation<override>():void =
        Boost.CancelIfSet()
        set Boost = false
        SkillSpeed.CancelIfSet()
        set SkillSpeed = false
        (super:)OnEndSimulation()

    # How good the bot is: SpeedMultiplier on its running speed (1 = the player's), and ThinkSeconds between decisions (0 = every tick; larger reacts later)
    SetSkill<public>(SpeedMultiplier:float, NewThinkSeconds:float):void =
        set ThinkSeconds = Max(NewThinkSeconds, 0.0)
        SkillSpeed.CancelIfSet()
        set SkillSpeed = false
        if (Body := Motor?, SpeedMultiplier <> 1.0):
            set SkillSpeed = option{Body.AddModifier(character_modifier{SpeedMultiplier := SpeedMultiplier})}

    SetTraits<public>(NewTraits:[]flow_tag_trait):void =
        set Traits = if (NewTraits.Length > 0) then NewTraits else array{flow_tag_trait.Pure}

    GetTraits<public>()<transacts>:[]flow_tag_trait =
        Traits

    Has<private>(Trait:flow_tag_trait)<decides><transacts>:void =
        Traits.Find[Trait]

    # How close IT may come before this bot runs (cm), and how much it wants items (0 .. 1): from its traits (FlowTagTraits.verse)
    GetFleeDistanceCm<public>()<transacts>:float =
        TagFleeDistanceCm(Traits)

    GetFetchWeight<public>()<transacts>:float =
        TagFetchWeight(Traits)

    # ---- Items

    # Succeeds if the bot would take an item it touches now (it carries none)
    WantsItem<public>()<decides><transacts>:void =
        not Held?

    # Hands the bot an item (the tag mode calls it when the bot reaches an orb). Replaces what it carried
    GiveItem<public>(Item:flow_tag_item):void =
        set Held = option{Item}
        set TakenCount += 1
        set Charges = TagItemCharges(Item)

    # The item the bot carries. Fails if it carries none
    FindHeldItem<public>()<decides><transacts>:flow_tag_item =
        Held?

    # Uses the carried item once, now. true if something was used
    UseItem<public>():logic =
        if (Item := Held?, Body := Motor?):
            Now := GetSimulationElapsedTime()
            case (Item):
                flow_tag_item.Speed =>
                    Boost.CancelIfSet()
                    set Boost = option{Body.AddModifier(character_modifier{SpeedMultiplier := ItemSpeedMultiplier})}
                    set BoostUntilSeconds = Now + ItemSpeedSeconds
                flow_tag_item.Dash =>
                    # The body's own dash if it has one; otherwise a very short, very fast burst
                    if (Dash := Entity.GetComponent[character_dash_component]):
                        Dash.Dash()
                    else:
                        Boost.CancelIfSet()
                        set Boost = option{Body.AddModifier(character_modifier{SpeedMultiplier := ItemBurstMultiplier})}
                        set BoostUntilSeconds = Now + ItemBurstSeconds
                flow_tag_item.Leap =>
                    Boost.CancelIfSet()
                    set Boost = option{Body.AddModifier(character_modifier{JumpMultiplier := ItemLeapMultiplier})}
                    set BoostUntilSeconds = Now + ItemLeapSeconds
                    if (Hop := Jump?):
                        Hop.Jump()
            set UsedCount += 1
            set Charges -= 1
            if (Charges <= 0):
                set Held = false
            set NextUseSeconds = Now + ItemUseGapSeconds
            true
        else:
            false

    # Looks at the situation and maybe uses the carried item (once per decision)
    ConsiderItem<private>(View:flow_tag_view, Here:vector3, Now:float):void =
        if (Item := Held?, Now >= NextUseSeconds):
            Moment := GetMoment(View, Here)
            # A leap does nothing for a chaser on flat ground, and a speed item is wasted while one is still running
            Useless := if (Item = flow_tag_item.Leap, Moment = flow_tag_moment.Closing) then true else logic{Item = flow_tag_item.Speed, Boost?}
            if (not Useless?, GetRandomFloat(0.0, 1.0) < TagUseChance(Traits, Moment)):
                UseItem()

    GetMoment<private>(View:flow_tag_view, Here:vector3)<transacts>:flow_tag_moment =
        if (View.IsIt?):
            # a runner within reach of a burst
            Near := for (Other : View.Others, Distance(Other(0), Here) < ItemClosingDistanceCm) { Other }
            if (Near.Length > 0) then flow_tag_moment.Closing else flow_tag_moment.Calm
        else if (Threat := View.ItPosition?, Gap := Distance(Threat, Here)):
            if (Gap < ItemCorneredDistanceCm) then flow_tag_moment.Cornered else if (Gap < GetFleeDistanceCm()) then flow_tag_moment.Chased else flow_tag_moment.Calm
        else:
            flow_tag_moment.Calm

    # The item worth going for from Here: the nearest one, and for bots that are not IT only one that is not closer to IT than to them
    FindItemToFetch<private>(View:flow_tag_view, Here:vector3)<decides><transacts>:vector3 =
        not Held?
        var Best:?vector3 = false
        var BestCm:float = Inf
        for (Item : View.Items, Gap := Distance(Item.Position, Here), Gap < BestCm, IsSafeToFetch[View, Item.Position, Gap]):
            set BestCm = Gap
            set Best = option{Item.Position}
        Best?

    IsSafeToFetch<private>(View:flow_tag_view, Spot:vector3, GapCm:float)<decides><transacts>:void =
        View.IsIt? or not View.ItPosition? or Distance(View.ItPosition?, Spot) > GapCm * BotFetchSafetyRatio

    # Shows or hides the "I am IT" mark
    SetIt<public>(IsIt:logic):void =
        if (not (MarkedIt? = IsIt)):
            set MarkedIt = option{IsIt}
            for (Mark : Entity.FindDescendantComponents(flow_tag_mark_component)):
                Mark.Entity.SetMeshesEnabled(IsIt)

    # Decide and steer. DeltaSeconds = time since the last call
    Think<public>(View:flow_tag_view, DeltaSeconds:float):void =
        if (Body := Motor?, Feet := Walk?):
            Now := GetSimulationElapsedTime()
            Here := Body.GetCenter()
            EndBoostWhenOver(Now)
            UpdateStuck(Body, Here, DeltaSeconds)
            # A decision is kept for a while (the skill's ThinkSeconds; Sleepy bots much longer), and Sleepy ones sometimes simply stop
            if (Now < DozeUntilSeconds):
                Feet.SetMoveInput(vector3{})
            else if (Now < NextThinkSeconds):
                Feet.SetMoveInputToward(LastInput, 1.0)
            else:
                PlanNextThink(View, Now)
                ConsiderItem(View, Here, Now)
                set LastInput = FlatDirection(DecideWish(View, Here, Now))
                # A world direction: the walk turns it into its own input (the Library's SetMoveInputToward)
                Feet.SetMoveInputToward(LastInput, 1.0)
                ConsiderJump(View, Here)

    # What a used item was doing ends by itself
    EndBoostWhenOver<private>(Now:float):void =
        if (Boost?, Now >= BoostUntilSeconds):
            Boost.CancelIfSet()
            set Boost = false

    # When to decide again, and whether a Sleepy bot dozes off after this decision
    PlanNextThink<private>(View:flow_tag_view, Now:float):void =
        set NextThinkSeconds = Now + ThinkSeconds + (if (Has[flow_tag_trait.Sleepy]) then BotSleepyThinkSeconds else 0.0)
        if (Has[flow_tag_trait.Sleepy], not View.IsIt?, GetRandomFloat(0.0, 1.0) < BotDozeChance):
            set DozeUntilSeconds = Now + GetRandomFloat(BotDozeMinSeconds, BotDozeMaxSeconds)

    # Where it wants to go, kept inside the arena: the farther past the edge, the harder it turns back
    DecideWish<private>(View:flow_tag_view, Here:vector3, Now:float):vector3 =
        Wish := if (View.IsIt?) then ChaseWish(View, Here) else FreeWish(View, Here, Now)
        Offset := Here - View.Center
        Edge := Max(View.HalfSizeCm - BotEdgeMarginCm, BotMinReachCm)
        if (Abs(Offset.Forward) > Edge or Abs(Offset.Left) > Edge):
            Wish + FlatDirection(View.Center - Here) * BotEdgeTurnWeight
        else:
            Wish

    # Jumps when stuck, when IT is right there, and Challengers just because
    ConsiderJump<private>(View:flow_tag_view, Here:vector3):void =
        ItIsClose := logic{not View.IsIt?, Distance(View.ItPosition?, Here) < BotJumpDistanceCm}
        if (StuckSeconds > BotStuckJumpSeconds or ItIsClose? or (Has[flow_tag_trait.Challenger], GetRandomFloat(0.0, 1.0) < BotChallengerHopChance)):
            if (Hop := Jump?):
                Hop.Jump()
            set StuckSeconds = 0.0

    # IT: who to go for
    ChaseWish<private>(View:flow_tag_view, Here:vector3)<transacts>:vector3 =
        # Team: whoever is farthest from the others' middle (the straggler); otherwise the nearest
        Middle := GroupMiddle(View)
        var Best:?tuple(vector3, vector3) = false
        var BestScore:float = Inf
        for (Other : View.Others):
            Score := if (Has[flow_tag_trait.Team]) then Distance(Other(0), Here) - Distance(Other(0), Middle) * BotTeamStragglerWeight else Distance(Other(0), Here)
            if (Score < BestScore):
                set BestScore = Score
                set Best = option{Other}
        if (Target := Best?):
            # Challenger: aim where the target will be
            Aim := if (Has[flow_tag_trait.Challenger]) then Target(0) + Target(1) * BotChallengerLeadSeconds else Target(0)
            # An item on the way comes first when it is clearly nearer than the target: how much nearer it must be depends on how much
            #   the bot wants items (a Tricky bot makes a real detour, a Sleepy one hardly any)
            if (Item := FindItemToFetch[View, Here], Distance(Item, Here) < Distance(Aim, Here) * (BotDetourBaseRatio + BotDetourFetchRatio * GetFetchWeight())):
                FlatDirection(Item - Here)
            else:
                FlatDirection(Aim - Here)
        else:
            vector3{}

    # Not IT: run if IT is close, otherwise follow the traits
    FreeWish<private>(View:flow_tag_view, Here:vector3, Now:float):vector3 =
        if (Threat := View.ItPosition?, Gap := Distance(Threat, Here), Gap < GetFleeDistanceCm()):
            Away := FlatDirection(Here - Threat)
            Side := vector3{Forward := -Away.Left, Left := Away.Forward}
            # Running away past an item: bend the escape toward it when it lies roughly ahead (the more so the more the bot wants items)
            Lure := if (Item := FindItemToFetch[View, Here], DotProduct(FlatDirection(Item - Here), Away) > BotLureAheadDot) then FlatDirection(Item - Here) * GetFetchWeight() else vector3{}
            Escape := if (Has[flow_tag_trait.Tricky]):
                # zigzag: swap sides every half second or so
                if (Now >= NextGoalSeconds):
                    set NextGoalSeconds = Now + BotZigzagSeconds
                    set ZigzagSide = -ZigzagSide
                Away + Side * (BotZigzagWeight * ZigzagSide)
            else if (Has[flow_tag_trait.Challenger], Gap < BotDodgeDistanceCm):
                # the last-moment dodge: straight sideways
                Side * ZigzagSide * BotDodgeSideWeight + Away * BotDodgeAwayWeight
            else if (Has[flow_tag_trait.Coward]):
                # toward the corner farthest from IT
                Corner := View.Center + vector3{Forward := (if (Threat.Forward > View.Center.Forward) then -1.0 else 1.0) * (View.HalfSizeCm - BotCornerMarginCm), Left := (if (Threat.Left > View.Center.Left) then -1.0 else 1.0) * (View.HalfSizeCm - BotCornerMarginCm)}
                Away + FlatDirection(Corner - Here) * BotCornerWeight
            else:
                Away
            Lure + Escape
        else:
            if (Now >= NextGoalSeconds or Distance(Goal, Here) < BotGoalReachedCm):
                set NextGoalSeconds = Now + GetRandomFloat(BotWanderMinSeconds, BotWanderMaxSeconds)
                set ZigzagSide = if (GetRandomFloat(0.0, 1.0) < 0.5) then -1.0 else 1.0
                set Goal = PickGoal(View, Here)
            ToGoal := Goal - Here
            # arrived (or nothing to do): stand still
            if (Distance(Goal, Here) < BotArrivedCm) then vector3{} else FlatDirection(ToGoal) * BotWanderWeight

    # Where to wander: an item (the more often the more the bot wants items), the group (Team), near IT to tease (Challenger),
    #   else somewhere random in the arena
    PickGoal<private>(View:flow_tag_view, Here:vector3):vector3 =
        if (Item := FindItemToFetch[View, Here], GetRandomFloat(0.0, 1.0) < GetFetchWeight()):
            Item
        else if (Has[flow_tag_trait.Team], View.Others.Length > 0):
            GroupMiddle(View) + vector3{Forward := GetRandomFloat(-BotGroupSpreadCm, BotGroupSpreadCm), Left := GetRandomFloat(-BotGroupSpreadCm, BotGroupSpreadCm)}
        else if (Has[flow_tag_trait.Challenger], Threat := View.ItPosition?):
            Threat + FlatDirection(Here - Threat) * BotTeaseDistanceCm
        else:
            Reach := Max(View.HalfSizeCm - BotWanderMarginCm, BotMinReachCm)
            View.Center + vector3{Forward := GetRandomFloat(-Reach, Reach), Left := GetRandomFloat(-Reach, Reach)}

    # The middle of the other participants that are not IT (the origin if there are none)
    GroupMiddle<private>(View:flow_tag_view)<transacts>:vector3 =
        var Middle:vector3 = vector3{}
        for (Other : View.Others):
            set Middle = Middle + Other(0) * (1.0 / Max(View.Others.Length * 1.0, 1.0))
        Middle

    # Wanting to move but hardly moving = stuck against something
    UpdateStuck<private>(Body:character_motor_component, Here:vector3, DeltaSeconds:float):void =
        Moved := Distance(Here, LastPosition)
        set LastPosition = Here
        if (LastInput.Length() > BotMovingInputLength, Moved < BotStuckSpeedCmPerSecond * DeltaSeconds):
            set StuckSeconds += DeltaSeconds
        else:
            set StuckSeconds = 0.0
