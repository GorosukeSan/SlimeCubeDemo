using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { Library.SceneGraphSystem }
using { Library.CharacterSystem }
using { Library.CharacterSystem.SurfaceKit }
using { Library.PickupSystem.StageKit }
using { CoreSystem }
using { GimmickSystem.TooltipKit }

# What it does: a switch (Kind = switch in the level editor; a solid orange plate). When the custom character of a core_playing_tag player touches it, it is pressed:
#   every pickup_stage_signal_component on the same entity sends its signal (Apply, with the toucher as the activator) to the pickup_stage_target_component entities of the same Group in this map
#   (hidden platforms appear, hazards and ghosts stop, moving platforms start or stop ...), and the plate is squashed to SwitchPressedHeightRatio of its height
#   After HoldSeconds it reverts the signal (Revert) and pops back up, and can be pressed again. With HoldSeconds = 0 it stays pressed
#   A map reset (course_map_component.ResetGimmicks; core_resettable) reverts the signal and pops it back up, whether pressed or waiting
#   What the signal is and who receives it is decided by the signal component, not here (Group / Signal / Scope; use RevertOnEnd on, or the signal cannot be reverted)
# Placement: the block's entity (same entity as gimmick_block_component, the mesh, character_surface_component and one or more pickup_stage_signal_component)
# When: from start until it stops. Only when a touch begins, and only while not pressed (to press it again after it popped up, step away and touch it again)
# Events: PressedEvent (the player who pressed it), ReleasedEvent
# Tags: adds the role tag gimmick_switch_tag to this entity. Checks core_playing_tag on the toucher
# ⚠ Unverified: a body standing on the plate when it pops back up ends up inside the grown box for a moment (not checked in a session)
gimmick_switch_component<public> := class<final_super>(component, core_resettable):

    # Seconds it stays pressed before it reverts its signal and pops back up. 0 stays pressed until the map resets. Default 0
    @editable_number(float):
        ToolTip := SwitchHoldSecondsToolTip
        Categories := array{GimmickCategory}
        MinValue := option{0.0}
        MaxValue := option{600.0}
    HoldSeconds<public>:float = 0.0

    PressedEventInternal<private><final>:event(agent) = event(agent){}
    ReleasedEventInternal<private><final>:event(tuple()) = event(tuple()){}

    # Fires with the player each time a core_playing_tag player presses it (Await / Subscribe; cannot be signaled from outside)
    PressedEvent<public><final>:listenable(agent) = MakeProxyListenable(PressedEventInternal)

    # Fires when it pops back up (after HoldSeconds or by a map reset)
    ReleasedEvent<public><final>:listenable(tuple()) = MakeProxyListenable(ReleasedEventInternal)

    var<private> Subscription:?cancelable = false
    var<private> Home:transform = transform{}
    var<private> Pressed:logic = false
    # Counter that invalidates an old hold timer after a reset
    var<private> Generation:int = 0

    RoleTags<private>:core_entity_tags = core_entity_tags{}

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        RoleTags.Add(Entity, gimmick_switch_tag{})
        set Home = Entity.GetGlobalTransform()
        MaybeSurface := Entity.FindOwnSurface("gimmick_switch_component")
        if (Surface := MaybeSurface?):
            set Subscription = option{Surface.ContactEvent.Subscribe(OnContact)}

    OnEndSimulation<override>():void =
        RoleTags.RemoveAll()
        Subscription.CancelIfSet()
        set Subscription = false
        set Generation += 1
        set Pressed = false
        (super:)OnEndSimulation()

    # Succeeds while pressed
    IsPressed<public>()<decides><transacts>:void =
        Pressed?

    # Reverts the signal and pops back up (core_resettable; map reset)
    Reset<override>():void =
        set Generation += 1
        Release()

    OnContact<private>(Payload:tuple(character_motor_component, character_surface_contact)):void =
        Motor := Payload(0)
        if (not Pressed?, Payload(1) = character_surface_contact.Touched, Player := Motor.FindPlayingAgent[]):
            Press(Player)

    Press<private>(Player:agent):void =
        set Pressed = true
        set Generation += 1
        for (Each : Entity.GetComponents(), Signal := pickup_stage_signal_component[Each]):
            Signal.Apply(option{Player})
        # Squash toward the bottom (the mesh origin), so the plate sinks instead of floating
        Entity.SetGlobalTransform(transform{Translation := Home.Translation, Rotation := Home.Rotation, Scale := vector3{Forward := Home.Scale.Forward, Left := Home.Scale.Left, Up := Home.Scale.Up * SwitchPressedHeightRatio()}})
        PressedEventInternal.Signal(Player)
        spawn{Entity.PlayBlockBurst(GimmickBurstSwitch())}
        if (HoldSeconds > 0.0):
            spawn{ReleaseLater(Generation)}

    ReleaseLater<private>(MyGeneration:int)<suspends>:void =
        Sleep(HoldSeconds)
        if (MyGeneration = Generation):
            Release()

    # Reverts the signal and restores the size. Does nothing if not pressed
    Release<private>():void =
        if (Pressed?):
            set Pressed = false
            for (Each : Entity.GetComponents(), Signal := pickup_stage_signal_component[Each]):
                Signal.Revert()
            Entity.SetGlobalTransform(Home)
            ReleasedEventInternal.Signal(())
