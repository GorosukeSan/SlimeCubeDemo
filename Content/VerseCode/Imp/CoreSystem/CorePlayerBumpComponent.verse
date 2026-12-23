using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { /Verse.org/Random }
using { Library.SceneGraphSystem }
using { Library.PlayerSystem }
using { Library.CharacterSystem }
using { Library.CharacterSystem.MoveKit }
using { CoreSystem.TooltipKit }

# What it does: custom characters bounce off each other like blobs of slime. When this body touches another player's body (both playing a map),
#   it is thrown away from the other one, with a little lift. How hard changes every time (a random speed between MinBounceCmPerSecond and
#   MaxBounceCmPerSecond), so a bump can be a nudge or a launch. Each body only moves itself, so both get their own bounce
# Placement: the custom character's entity (same entity as character_motor_component), as part of the character prefab
# When: every frame from start until it stops (the body's PostMoveEvent); other bodies are looked up again every RefreshSeconds
# Events: BumpedEvent (the other body's motor), for looks and sound
# Requires: character_motor_component on the same entity; the players must carry core_playing_tag (bodies waiting in the lobby do not bump)
core_player_bump_component<public> := class<final_super>(component):

    # Bodies closer than this (center to center, cm) bump. Default 105 (the cube is 110 wide)
    @editable_number(float):
        ToolTip := BumpDistanceToolTip
        Categories := array{CoreMoveCategory}
        MinValue := option{10.0}
        MaxValue := option{1000.0}
    TouchDistanceCm<public>:float = 105.0
    # Weakest bounce (cm/s). Default 450
    @editable_number(float):
        ToolTip := BumpMinToolTip
        Categories := array{CoreMoveCategory}
        MinValue := option{0.0}
        MaxValue := option{10000.0}
    MinBounceCmPerSecond<public>:float = 450.0
    # Strongest bounce (cm/s). Default 1300
    @editable_number(float):
        ToolTip := BumpMaxToolTip
        Categories := array{CoreMoveCategory}
        MinValue := option{0.0}
        MaxValue := option{10000.0}
    MaxBounceCmPerSecond<public>:float = 1300.0
    # How much of the bounce goes along the body's up (0 = flat, 1 = as much up as away). Default 0.6
    @editable_number(float):
        ToolTip := BumpLiftToolTip
        Categories := array{CoreMoveCategory}
        MinValue := option{0.0}
        MaxValue := option{3.0}
    LiftRatio<public>:float = 0.6
    # Seconds before the same body can bump again. Default 0.35
    @editable_number(float):
        ToolTip := BumpCooldownToolTip
        Categories := array{CoreMoveCategory}
        MinValue := option{0.0}
        MaxValue := option{10.0}
    CooldownSeconds<public>:float = 0.35

    BumpedEventInternal<private><final>:event(character_motor_component) = event(character_motor_component){}

    # Fires with the other body each time this body bounces off it (Await / Subscribe; cannot be signaled from outside)
    BumpedEvent<public><final>:listenable(character_motor_component) = MakeProxyListenable(BumpedEventInternal)

    RefreshSeconds<private>:float = 0.5

    var<private> Motor:?character_motor_component = false
    var<private> Subscription:?cancelable = false
    var<private> Others:[]character_motor_component = array{}
    var<private> NextRefreshSeconds:float = 0.0
    var<private> ReadySeconds:float = 0.0

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        if (Found := Entity.GetComponent[character_motor_component]):
            set Motor = option{Found}
            set Subscription = option{Found.PostMoveEvent.Subscribe(OnPostMove)}
        else:
            Print("[core_player_bump_component] No character_motor_component on the same entity")

    OnEndSimulation<override>():void =
        Subscription.CancelIfSet()
        set Subscription = false
        set Motor = false
        set Others = array{}
        (super:)OnEndSimulation()

    OnPostMove<private>(DeltaSeconds:float):void =
        if (Found := Motor?, Owner := Found.FindOwner[], Owner.HasPlayerTag[core_playing_tag]):
            Now := GetSimulationElapsedTime()
            if (Now >= NextRefreshSeconds):
                set NextRefreshSeconds = Now + RefreshSeconds
                set Others = Found.FindOtherPlayingBodies()
                # The rope swing may catch the same bodies
                if (Swing := Entity.GetComponent[character_swing_component]):
                    Swing.SetGrabBodies(Others)
            if (Now >= ReadySeconds):
                Center := Found.GetCenter()
                for (Other : Others, Other.IsSimulating[], Now >= ReadySeconds, Away := Center - Other.GetCenter(), Away.Length() < TouchDistanceCm):
                    set ReadySeconds = Now + CooldownSeconds
                    Bounce(Found, Away)
                    BumpedEventInternal.Signal(Other)

    # Throws the body away from the other one (flat, across the body's up) plus some lift, at a speed that differs every time
    Bounce<private>(Found:character_motor_component, Away:vector3):void =
        InBody := Found.ToBody(Away)
        Flat := vector3{Forward := InBody.Forward, Left := InBody.Left}
        FlatCm := Flat.Length()
        Out := if (FlatCm > 1.0) then Flat / FlatCm else vector3{Forward := GetRandomFloat(-1.0, 1.0), Left := GetRandomFloat(-1.0, 1.0)}
        Speed := GetRandomFloat(Min(MinBounceCmPerSecond, MaxBounceCmPerSecond), Max(MinBounceCmPerSecond, MaxBounceCmPerSecond))
        Found.SetBodyVelocity(Out * Speed + vector3{Up := Speed * LiftRatio})
