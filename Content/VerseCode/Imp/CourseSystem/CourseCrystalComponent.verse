using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { Library.PlayerSystem }
using { Library.SceneGraphSystem }
using { Library.CharacterSystem }
using { Library.CharacterSystem.SurfaceKit }
using { CoreSystem }

# Notice that a crystal was touched. Direction: from the crystal's entity toward the root (SendUp). The map root (course_map_component) receives and stops it
# Sender: course_crystal_component (Crystal), when the custom character of a core_playing_tag player touches it. Receiver: course_map_component. Consumed
course_crystal_touched_event<public> := class(scene_event):
    # The crystal that was touched (the sender)
    Crystal<public>:course_crystal_component
    # The player who touched it
    Agent<public>:agent

# What it does: the goal crystal. When the custom character of a core_playing_tag player touches it, sends course_crystal_touched_event upward (map root -> game root, which clears the map).
#   The visual spins and bobs (core_spin_bob_component on the same entity; created at start with the values in CourseTheme.verse if missing). The whole entity moves
# Placement: a child of the map root (course_map_component), named Course_<MapId>_<block id> like every block. On the same entity put the crystal mesh (preferably without collision) and a character_surface_component (CharacterSystem SurfaceKit; the touch box)
# When: from start until it stops
# Events: course_crystal_touched_event (SendUp), TouchedEvent (the player who touched it)
# Tags: course_goal_tag on this entity (derived from core_block_tag). Checks core_playing_tag on the toucher
# Requires: the custom character's character_touch_component decides whether a touch happened (this subscribes to ContactEvent of the character_surface_component on the same entity)
course_crystal_component<public> := class<final_super>(component):

    TouchedEventInternal<private><final>:event(agent) = event(agent){}

    # Fires with the player each time a core_playing_tag player touches it (Await / Subscribe; cannot be signaled from outside)
    TouchedEvent<public><final>:listenable(agent) = MakeProxyListenable(TouchedEventInternal)

    RoleTags<private>:core_entity_tags = core_entity_tags{}
    var<private> Subscriptions:[]cancelable = array{}

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        RoleTags.Add(Entity, course_goal_tag{})
        if (Surface := Entity.GetComponent[character_surface_component]):
            set Subscriptions += array{Surface.ContactEvent.Subscribe(OnContact)}
        else:
            Print("[course_crystal_component] No character_surface_component on the same entity (touching will do nothing)")
        # Spin/bob visual (CoreSystem's core_spin_bob_component). If the same entity has none, one is created with the crystal's values (CourseTheme.verse)
        Entity.FindOrAddSpinBob(CrystalSpinDegreesPerSecond(), ?BobHeightCm := CrystalBobHeightCm(), ?BobSeconds := CrystalBobSeconds())

    OnEndSimulation<override>():void =
        for (Each : Subscriptions):
            Each.Cancel()
        set Subscriptions = array{}
        RoleTags.RemoveAll()
        (super:)OnEndSimulation()

    # Current position of the crystal (world, cm)
    GetPosition<public>()<transacts>:vector3 =
        Entity.GetGlobalTranslation()

    OnContact<private>(Payload:tuple(character_motor_component, character_surface_contact)):void =
        if (Payload(1) = character_surface_contact.Touched, Player := Payload(0).FindPlayingAgent[]):
            TouchedEventInternal.Signal(Player)
            Entity.SendUp(course_crystal_touched_event{Crystal := Self, Agent := Player})
