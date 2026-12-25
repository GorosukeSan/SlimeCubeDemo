using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { Library.PlayerSystem }
using { Library.SceneGraphSystem }
using { Package.PickupSystem }
using { VerseAsset.Mesh }
using { VerseAsset.Material }
using { PickupSystem.WireKit }
using { CoreSystem }
using { CoreSystem.TagKit }
using { OrbSystem.TagKit }

# What it does: the game-specific part of an orb placed in a map. It accompanies the pickup_component on the same entity (pick up, grant the effect prefab, hide and restore the visual) and
#   - limits who can pick it up to "players playing this map" (having core_playing_tag and being in the map root's player_group_component group) (derived from pickup_filter_component)
#   - on a map reset (course_map_component.ResetGimmicks; core_resettable) returns it to the initial state even if it was picked up
#   - plays the pickup effect (PlayOrbBreak in OrbBreak.verse: the icon stays in place while the outer glass breaks and flies apart) when the visual mesh is SM_Item (the icon is copied)
#   The effect itself (speed, jump, hidden platforms, time, etc.) is decided by the parts inside the pickup_component.Effect prefab (game-specific effects are orb_time_bonus_component and orb_checkpoint_here_component in this folder)
# Placement: an orb entity that is a child of the map root (named <MapId>_<id>; Kind = orb in the level editor). On the same entity: a mesh (no collision), character_surface_component and pickup_component. pickup_on_surface_component is added at start when missing
# When: from start until it stops
# Tags: orb_tag on this entity (derived from core_block_tag, so a map reset finds it)
orb_component<public> := class(pickup_filter_component, core_resettable):

    RoleTags<private>:core_entity_tags = core_entity_tags{}

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        RoleTags.Add(Entity, orb_tag{})
        # What lets a custom character pick it up by touch; maps do not have to place it
        if (not Entity.GetComponent[pickup_on_surface_component]):
            Touch := pickup_on_surface_component{Entity := Entity}
            Entity.AddComponents(array{Touch})

    OnSimulate<override>()<suspends>:void =
        Sleep(0.0)
        if (Pickup := Entity.GetComponent[pickup_component]):
            loop:
                Pickup.PickedEvent.Await()
                Mesh := FindItemMesh()
                spawn{PlayOrbBreak(Entity, Mesh, orb_break_settings{})}
        else:
            Print("[orb_component] No pickup_component (PickupSystem) on the same entity (the orb cannot be picked up)")

    # This entity's visual mesh (when it is SM_Item)
    FindItemMesh<private>()<transacts>:?SM_Item =
        for (Component : Entity.GetComponents(), Item := SM_Item[Component]):
            return option{Item}
        false

    OnEndSimulation<override>():void =
        RoleTags.RemoveAll()
        (super:)OnEndSimulation()

    # Only players playing this map (having core_playing_tag and being in the map root's group) can pick it up
    AllowsPickup<override>(Pickup:pickup_component, Agent:agent)<decides><transacts>:void =
        Agent.HasPlayerTag[core_playing_tag]
        Entity.FindAncestorGroup[].IsMember[Agent]

    # Returns to the initial state (core_resettable): pickable if pickup_component's ActiveOnBegin is on, hidden if off
    Reset<override>():void =
        if (Pickup := Entity.GetComponent[pickup_component]):
            if (Pickup.ActiveOnBegin?):
                Pickup.Restore()
            else:
                Pickup.Hide()
