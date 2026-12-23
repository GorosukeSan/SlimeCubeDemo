using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { Library.SceneGraphSystem }
using { Library.CharacterSystem }
using { Library.CharacterSystem.SurfaceKit }
using { GimmickSystem.TooltipKit }
using { CoreSystem }

# What it does: a block that updates the respawn point when touched (stepped on) (green plate). When the custom character of a core_playing_tag player touches it, sends core_respawn_point_request_event to that body's entity (the component that runs the body's flow remembers it)
#   The return position is the center of the top face of the character_surface_component box on the same entity (CoreSystem's GetTopFaceCenter) + RespawnOffsetCm
# Placement: the block's entity (same entity as gimmick_block_component, the mesh and character_surface_component)
# When: from start until it stops. Each time a touch begins
# Events: core_respawn_point_request_event (SendDown to the body's entity), ReachedEvent (the player who touched it)
# Tags: adds the role tag gimmick_checkpoint_tag to this entity. Checks core_playing_tag on the toucher
gimmick_checkpoint_component<public> := class<final_super>(component):

    # Offset of the return position (cm, world axes). Default is 5 up
    @editable:
        ToolTip := CheckpointRespawnOffsetToolTip
        Categories := array{GimmickCategory}
    RespawnOffsetCm<public>:vector3 = vector3{Up := 5.0}

    ReachedEventInternal<private><final>:event(agent) = event(agent){}

    # Fires with the player each time a core_playing_tag player touches it (Await / Subscribe; cannot be signaled from outside)
    ReachedEvent<public><final>:listenable(agent) = MakeProxyListenable(ReachedEventInternal)

    var<private> Subscription:?cancelable = false

    RoleTags<private>:core_entity_tags = core_entity_tags{}

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        RoleTags.Add(Entity, gimmick_checkpoint_tag{})
        MaybeSurface := Entity.FindOwnSurface("gimmick_checkpoint_component")
        if (Surface := MaybeSurface?):
            set Subscription = option{Surface.ContactEvent.Subscribe(OnContact)}

    OnEndSimulation<override>():void =
        RoleTags.RemoveAll()
        Subscription.CancelIfSet()
        set Subscription = false
        (super:)OnEndSimulation()

    # Return position (feet; world, cm)
    GetRespawnPosition<public>()<transacts>:vector3 =
        Entity.GetTopFaceCenter() + RespawnOffsetCm

    OnContact<private>(Payload:tuple(character_motor_component, character_surface_contact)):void =
        Motor := Payload(0)
        if (Payload(1) = character_surface_contact.Touched, Player := Motor.FindPlayingAgent[]):
            ReachedEventInternal.Signal(Player)
            spawn{Entity.PlayBlockBurst(GimmickBurstCheckpoint())}
            Yaw := Motor.Entity.GetGlobalTransform().Rotation.GetYawPitchRollDegrees()(0)
            Motor.Entity.SendDown(core_respawn_point_request_event{Sender := Self, Agent := Player, RespawnPosition := GetRespawnPosition(), RespawnYawDegrees := Yaw})
