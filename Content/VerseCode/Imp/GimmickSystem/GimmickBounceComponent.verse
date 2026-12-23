using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { Library.SceneGraphSystem }
using { Library.CharacterSystem }
using { Library.CharacterSystem.SurfaceKit }
using { GimmickSystem.TooltipKit }
using { CoreSystem }

# What it does: a block that launches you upward when stepped on (yellow). When the custom character lands on top, sets the body's upward speed to SpeedCmPerSecond (CharacterSystem's SetVelocity; horizontal speed is kept)
# Placement: the block's entity (same entity as gimmick_block_component, the mesh and character_surface_component)
# When: from start until it stops. Once per step-on
# Events: BouncedEvent (the body that was launched), core_bounced_event (SendDown to the body's entity, so the body's own parts can react, e.g. with a sound)
# Tags: adds the role tag gimmick_bounce_tag to this entity. Does not check player state (only playing players are inside a map)
gimmick_bounce_component<public> := class<final_super>(component):

    # Upward launch speed (cm/s). Default 1800 (about twice a jump)
    @editable_number(float):
        ToolTip := BounceSpeedToolTip
        Categories := array{GimmickCategory}
        MinValue := option{100.0}
        MaxValue := option{20000.0}
    SpeedCmPerSecond<public>:float = 1800.0

    BouncedEventInternal<private><final>:event(character_motor_component) = event(character_motor_component){}

    # Fires with the body on each launch (Await / Subscribe; cannot be signaled from outside)
    BouncedEvent<public><final>:listenable(character_motor_component) = MakeProxyListenable(BouncedEventInternal)

    var<private> Subscription:?cancelable = false

    RoleTags<private>:core_entity_tags = core_entity_tags{}

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        RoleTags.Add(Entity, gimmick_bounce_tag{})
        MaybeSurface := Entity.FindOwnSurface("gimmick_bounce_component")
        if (Surface := MaybeSurface?):
            set Subscription = option{Surface.ContactEvent.Subscribe(OnContact)}

    OnEndSimulation<override>():void =
        RoleTags.RemoveAll()
        Subscription.CancelIfSet()
        set Subscription = false
        (super:)OnEndSimulation()

    OnContact<private>(Payload:tuple(character_motor_component, character_surface_contact)):void =
        if (Payload(1) = character_surface_contact.SteppedOn):
            Motor := Payload(0)
            Velocity := Motor.GetBodyVelocity()
            Motor.SetBodyVelocity(vector3{Forward := Velocity.Forward, Left := Velocity.Left, Up := SpeedCmPerSecond})
            BouncedEventInternal.Signal(Motor)
            Motor.Entity.SendDown(core_bounced_event{Sender := Self})
            spawn{Entity.PlayBlockBurst(GimmickBurstBounce())}
