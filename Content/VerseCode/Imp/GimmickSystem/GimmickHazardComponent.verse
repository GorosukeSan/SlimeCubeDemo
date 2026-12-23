using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { Library.SceneGraphSystem }
using { Library.ActivationSystem }
using { Library.CharacterSystem }
using { Library.CharacterSystem.SurfaceKit }
using { CoreSystem }

# What it does: a hazard block (red) that sends you back to the checkpoint (or the start if there is none) when touched. When the custom character of a core_playing_tag player touches it, sends core_respawn_request_event to that body's entity (the component that runs the body's flow does the respawn)
# Placement: the block's entity (same entity as gimmick_block_component, the mesh and character_surface_component)
# When: from start until it stops. Only when a touch begins (once even if the touch continues)
# Events: core_respawn_request_event (SendDown to the body's entity), HitEvent (the player sent back)
# Tags: adds the role tag gimmick_hazard_tag to this entity. Checks core_playing_tag on the toucher
# Looks: the occasional momentary glitch where the surface bulges outward comes only from the mesh SM_HazardBody and the material M_HazardBody (vertex animation); Verse does nothing
# Stopping: a deactivation signal (deactivated_event; with the Library's pickup_stage_target_component on the same entity it arrives from the orb effect "stop hazards") stops it (touching no longer respawns); an activation signal or a map reset starts it again
gimmick_hazard_component<public> := class<final_super>(component, core_resettable):

    HitEventInternal<private><final>:event(agent) = event(agent){}

    # Fires with the player each time a core_playing_tag player touches it and is sent back (Await / Subscribe; cannot be signaled from outside)
    HitEvent<public><final>:listenable(agent) = MakeProxyListenable(HitEventInternal)

    var<private> Subscription:?cancelable = false
    var<private> Stopped:logic = false

    RoleTags<private>:core_entity_tags = core_entity_tags{}

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        RoleTags.Add(Entity, gimmick_hazard_tag{})
        MaybeSurface := Entity.FindOwnSurface("gimmick_hazard_component")
        if (Surface := MaybeSurface?):
            set Subscription = option{Surface.ContactEvent.Subscribe(OnContact)}

    OnEndSimulation<override>():void =
        RoleTags.RemoveAll()
        Subscription.CancelIfSet()
        set Subscription = false
        (super:)OnEndSimulation()

    OnReceive<override>(SceneEvent:scene_event):logic =
        if (deactivated_event[SceneEvent]):
            set Stopped = true
        else if (activated_event[SceneEvent]):
            set Stopped = false
        false

    # Succeeds if stopped (a deactivation signal was received)
    IsStopped<public>()<decides><transacts>:void =
        Stopped?

    # Starts again (core_resettable; map reset)
    Reset<override>():void =
        set Stopped = false

    OnContact<private>(Payload:tuple(character_motor_component, character_surface_contact)):void =
        Motor := Payload(0)
        if (not Stopped?, Payload(1) = character_surface_contact.Touched, Player := Motor.FindPlayingAgent[]):
            HitEventInternal.Signal(Player)
            Motor.Entity.SendDown(core_respawn_request_event{Sender := Self, Agent := Player})
