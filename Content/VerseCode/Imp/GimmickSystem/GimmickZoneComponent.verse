using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/Simulation/Tags }
using { /Verse.org/SpatialMath }
using { Library.SceneGraphSystem }
using { Library.ActivationSystem }
using { Library.CharacterSystem }
using { Library.CharacterSystem.SurfaceKit }
using { CoreSystem }
using { GimmickSystem.TooltipKit }

# What it does: the part every zone shares (a box bodies pass through that does something to the ones inside: wind, gravity).
#   It watches the touch box on the same entity, keeps the list of bodies inside, announces who enters and leaves, and can be switched
#   off and on by signals. A zone derives from this and says what happens (OnBodyEntered / OnBodyLeft / OnStoppedChanged) and which
#   role tag it carries (MakeRoleTag)
# Placement: never placed itself; place a zone that derives from it (gimmick_wind_zone_component, gimmick_gravity_zone_component)
# Events: EnteredEvent / LeftEvent (the body's motor)
# Stopping: a deactivation signal (deactivated_event; e.g. from a switch through pickup_stage_target_component) switches the zone off,
#   an activation signal switches it on again; a map reset switches it on. Bodies stay "inside" while it is off (they just are not affected)
# Requires: character_surface_component on the same entity. The mesh must not collide (Collidable off)
gimmick_zone_component<public> := class<abstract><final_super>(component, core_resettable):

    # Which way the zone works (wind: where it blows; gravity: where down points). Default Up
    @editable:
        ToolTip := ZoneDirectionToolTip
        Categories := array{GimmickCategory}
    Direction<public>:gimmick_zone_direction = gimmick_zone_direction.Up

    EnteredEventInternal<private><final>:event(character_motor_component) = event(character_motor_component){}
    LeftEventInternal<private><final>:event(character_motor_component) = event(character_motor_component){}

    # Fires with the body each time a custom character enters the zone (Await / Subscribe; cannot be signaled from outside)
    EnteredEvent<public><final>:listenable(character_motor_component) = MakeProxyListenable(EnteredEventInternal)
    # Fires with the body each time a custom character leaves the zone
    LeftEvent<public><final>:listenable(character_motor_component) = MakeProxyListenable(LeftEventInternal)

    var<private> Subscription:?cancelable = false
    var<private> Inside:[]character_motor_component = array{}
    var<private> Stopped:logic = false

    RoleTags<private>:core_entity_tags = core_entity_tags{}

    # A body came into the zone (called once per body, also while the zone is switched off)
    OnBodyEntered<protected>(Motor:character_motor_component):void
    # A body left the zone, or the zone itself is stopping
    OnBodyLeft<protected>(Motor:character_motor_component):void
    # The zone was switched off (true) or on again (false) while bodies may be inside
    OnStoppedChanged<protected>(NowStopped:logic):void
    # The role tag of this kind of zone (added to the entity while it runs)
    MakeRoleTag<protected>():tag
    # Name used in messages (the component's class name)
    GetZoneLabel<protected>():string

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        RoleTags.Add(Entity, MakeRoleTag())
        MaybeSurface := Entity.FindOwnSurface(GetZoneLabel())
        if (Surface := MaybeSurface?):
            set Subscription = option{Surface.ContactEvent.Subscribe(OnContact)}

    OnEndSimulation<override>():void =
        RoleTags.RemoveAll()
        Subscription.CancelIfSet()
        set Subscription = false
        for (Motor : Inside):
            OnBodyLeft(Motor)
        set Inside = array{}
        (super:)OnEndSimulation()

    OnReceive<override>(SceneEvent:scene_event):logic =
        if (deactivated_event[SceneEvent]):
            SetStopped(true)
        else if (activated_event[SceneEvent]):
            SetStopped(false)
        false

    # Switches the zone on again (core_resettable; map reset)
    Reset<override>():void =
        SetStopped(false)

    # Succeeds while the zone is switched off
    IsStopped<public>()<decides><transacts>:void =
        Stopped?

    # The zone's direction as a unit vector (world axes)
    GetDirection<public>()<transacts>:vector3 =
        Direction.ToVector()

    # The bodies inside the zone right now
    GetBodiesInside<public>()<transacts>:[]character_motor_component =
        Inside

    SetStopped<private>(Value:logic):void =
        if (Value <> Stopped):
            set Stopped = Value
            OnStoppedChanged(Value)

    OnContact<private>(Payload:tuple(character_motor_component, character_surface_contact)):void =
        Motor := Payload(0)
        if (Payload(1) = character_surface_contact.Touched):
            if (not Inside.Find[Motor]):
                set Inside += array{Motor}
                OnBodyEntered(Motor)
                EnteredEventInternal.Signal(Motor)
        else if (Payload(1) = character_surface_contact.Untouched):
            if (Inside.Find[Motor]):
                set Inside = for (Each : Inside, Each <> Motor) { Each }
                OnBodyLeft(Motor)
                LeftEventInternal.Signal(Motor)
