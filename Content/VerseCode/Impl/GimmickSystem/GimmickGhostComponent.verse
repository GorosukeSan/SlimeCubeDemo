using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { Library.SceneGraphSystem }
using { Library.ActivationSystem }
using { Package.CharacterSystem }
using { Package.MoverSystem }
using { CoreSystem }
using { GimmickSystem.TooltipKit }
using { GimmickSystem.TagKit }

# How a ghost behaves (gimmick_ghost_component)
gimmick_ghost_mode<public> := enum:
    # Stays in place (bobs gently)
    Fixed
    # Flies toward a playing runner that comes near its home position, and returns home when nobody is near
    Chase
    # Moved along path points by the mover parts on the same entity (this component does not move it)
    Path

# What it does: the behaviour of a ghost (Kind = ghost in the level editor; a pale wisp you can pass through). Only "how it moves" and "whether it is there" live here
#   Sending the toucher back to the checkpoint is done by gimmick_hazard_component on the same entity (this component never respawns anybody)
#   Fixed: stays at its home position and bobs gently (CoreSystem's core_spin_bob_component, created at start if missing)
#   Chase: every GhostSearchSeconds looks up the custom characters in the world (character_motor_component); while a playing runner (core_playing_tag) is within RangeCm of the home position,
#          flies straight toward the nearest one at SpeedCmPerSecond (through walls; it has no collision). When nobody is in range it flies back home at the same speed
#   Path:  does not move it. The mover_component + mover_path_route_component (with mover_waypoint_component children) on the same entity move it, exactly like a moving platform
#   In Fixed and Chase the mover parts on the same entity (the level editor writes them for every ghost) are removed at start, so nothing else drives the entity
# Placement: the ghost's entity, a child of the map root. On the same entity: the mesh SM_Ghost (Collidable off), character_surface_component (the touch box) and gimmick_hazard_component. No gimmick_block_component (same as keys and orbs)
# When: from start until it stops. Chase moves every frame (TickEvents.PrePhysics, by delta time)
# Events: BanishedEvent / ReturnedEvent
# Tags: adds the role tag gimmick_ghost_tag to this entity (derived from core_block_tag, so a map reset finds it). Checks core_playing_tag on the characters it chases
# Stopping: a deactivation signal (deactivated_event; with the pickup_stage_target_component on the same entity it arrives from a switch or an orb effect) banishes it:
#   it hides, cannot be touched, and (Fixed / Chase) goes back home at once. An activation signal or a map reset (core_resettable) brings it back at its home position
#   In Path the same signals pause and resume mover_component by themselves; a map reset does not return a Path ghost to its first point (mover_component has no reset)
# ⚠ Unverified: removing the mover parts at start (RemoveFromEntity in OnBeginSimulation) and the look of the per-frame movement on clients have not been checked in a session
gimmick_ghost_component<public> := class<final_super>(component, core_resettable):

    # How the ghost behaves (Fixed / Chase / Path). Default Fixed
    @editable:
        ToolTip := GhostModeToolTip
        Categories := array{GimmickCategory}
    Mode<public>:gimmick_ghost_mode = gimmick_ghost_mode.Fixed
    # Flying speed while chasing and while returning home (cm/s). Used by Chase. Default 250
    @editable_number(float):
        ToolTip := GhostSpeedToolTip
        Categories := array{GimmickCategory}
        MinValue := option{0.0}
        MaxValue := option{10000.0}
    SpeedCmPerSecond<public>:float = 250.0
    # A playing runner within this distance (cm) of the home position is chased. Used by Chase. Default 1200
    @editable_number(float):
        ToolTip := GhostRangeToolTip
        Categories := array{GimmickCategory}
        MinValue := option{0.0}
        MaxValue := option{100000.0}
    RangeCm<public>:float = 1200.0

    BanishedEventInternal<private><final>:event(tuple()) = event(tuple()){}
    ReturnedEventInternal<private><final>:event(tuple()) = event(tuple()){}

    # Fires when a deactivation signal banishes it (Await / Subscribe; cannot be signaled from outside)
    BanishedEvent<public><final>:listenable(tuple()) = MakeProxyListenable(BanishedEventInternal)

    # Fires when it comes back after being banished (by an activation signal or a map reset)
    ReturnedEvent<public><final>:listenable(tuple()) = MakeProxyListenable(ReturnedEventInternal)

    RoleTags<private>:core_entity_tags = core_entity_tags{}
    var<private> Subscription:?cancelable = false
    var<private> Look:?core_spin_bob_component = false
    var<private> Home:transform = transform{}
    var<private> Banished:logic = false
    # Custom characters found by the last search (Chase)
    var<private> Bodies:[]character_motor_component = array{}
    var<private> NextSearchSeconds:float = 0.0

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        RoleTags.Add(Entity, gimmick_ghost_tag{})
        set Home = Entity.GetGlobalTransform()
        if (Mode <> gimmick_ghost_mode.Path):
            RemoveMoverParts()
        if (Mode = gimmick_ghost_mode.Fixed):
            Bob := Entity.FindOrAddSpinBob(0.0, ?BobHeightCm := GhostBobHeightCm(), ?BobSeconds := GhostBobSeconds())
            set Look = option{Bob}
        else if (Mode = gimmick_ghost_mode.Chase):
            set Subscription = option{TickEvents.PrePhysics.Subscribe(OnTick)}

    OnEndSimulation<override>():void =
        Subscription.CancelIfSet()
        set Subscription = false
        RoleTags.RemoveAll()
        set Look = false
        set Bodies = array{}
        (super:)OnEndSimulation()

    OnReceive<override>(SceneEvent:scene_event):logic =
        if (deactivated_event[SceneEvent]):
            Banish()
        else if (activated_event[SceneEvent]):
            Return()
        false

    # Succeeds while banished (hidden and untouchable after a deactivation signal)
    IsBanished<public>()<decides><transacts>:void =
        Banished?

    # The home position (world, cm): where it was placed. Chase measures RangeCm from here and returns here
    GetHomePosition<public>()<transacts>:vector3 =
        Home.Translation

    # Comes back at its home position (core_resettable; map reset)
    Reset<override>():void =
        Return()
        GoHome()

    # Hides it and makes it untouchable. Fixed / Chase go back home at once
    Banish<private>():void =
        if (not Banished?):
            set Banished = true
            if (Found := Look?):
                Found.SetActive(false)
            GoHome()
            Entity.SetTouchableVisible(false)
            BanishedEventInternal.Signal(())

    # Shows it again and makes it touchable
    Return<private>():void =
        if (Banished?):
            set Banished = false
            Entity.SetTouchableVisible(true)
            if (Found := Look?):
                Found.SetActive(true)
            ReturnedEventInternal.Signal(())

    # Chase only: puts the entity back at its home position (Fixed is returned by core_spin_bob_component, Path belongs to mover_component)
    GoHome<private>():void =
        if (Mode = gimmick_ghost_mode.Chase):
            Entity.SetGlobalTransform(Home)

    OnTick<private>(DeltaTime:float):void =
        if (not Banished?):
            Now := GetSimulationElapsedTime()
            if (Now >= NextSearchSeconds):
                set NextSearchSeconds = Now + GhostSearchSeconds()
                RefreshBodies()
            Current := Entity.GetGlobalTranslation()
            Destination := if (Body := FindChaseTarget[Current]) then Body.Entity.GetGlobalTranslation() else Home.Translation
            Offset := Destination - Current
            OffsetCm := Offset.Length()
            StepCm := Max(SpeedCmPerSecond, 0.0) * DeltaTime
            if (OffsetCm > 0.01, StepCm > 0.0):
                Next := if (OffsetCm <= StepCm) then Destination else Current + Offset * (StepCm / OffsetCm)
                Entity.SetGlobalTransform(transform{Translation := Next, Rotation := Home.Rotation, Scale := Home.Scale})

    # The playing runner's body to chase: within RangeCm of the home position, the one nearest to From. Fails if there is none
    FindChaseTarget<private>(From:vector3)<decides><transacts>:character_motor_component =
        var Best:?character_motor_component = false
        var BestCm:float = Inf
        for (Body : Bodies, Body.FindPlayingAgent[]):
            Feet := Body.Entity.GetGlobalTranslation()
            Cm := Distance(From, Feet)
            if (Distance(Home.Translation, Feet) <= RangeCm, Cm < BestCm):
                set Best = option{Body}
                set BestCm = Cm
        Best?

    # Looks up every custom character in the world (not every frame; GhostSearchSeconds apart)
    RefreshBodies<private>():void =
        if (World := Entity.GetSimulationEntity[]):
            set Bodies = for (Body : World.FindDescendantComponents(character_motor_component)):
                Body
        else:
            set Bodies = array{}

    # Removes the Library's mover parts from this entity (Fixed / Chase do not use them)
    RemoveMoverParts<private>():void =
        if (Route := Entity.GetComponent[mover_route_component]):
            Route.RemoveFromEntity()
        if (Mover := Entity.GetComponent[mover_component]):
            Mover.RemoveFromEntity()
