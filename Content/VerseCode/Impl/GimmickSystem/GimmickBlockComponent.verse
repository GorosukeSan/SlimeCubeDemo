using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/Simulation/Tags }
using { Package.MoverSystem }
using { Package.CharacterSystem }
using { CoreSystem }
using { GimmickSystem.TagKit }

# Role: the marker for a map block (one cube). Adds core_block_tag to this entity (the map root uses this tag to find what to reset and the fall height)
#   The kind is decided by the gimmick components on the same entity (hazard / bounce / crumble / checkpoint / lock / switch / slime ...). Each of those components adds its own per-kind role tag
#   With nothing else it is a plain platform or wall. A moving platform (MoverSystem's mover_component on the same entity) also gets gimmick_mover_tag (Library components add no tags)
# Placement: placed in the editor (written by the level editor's push). Each block is a child of the map root (course_map_component), named Course_<MapId>_<block id>
# Same entity: the cube mesh (a 100 cm box with its origin at the bottom, stretched by Scale) and a character_surface_component (the box the custom character touches; a Print at start if missing)
gimmick_block_component<public> := class<final_super>(component):

    RoleTags<private>:core_entity_tags = core_entity_tags{}

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        RoleTags.Add(Entity, core_block_tag{})

    OnSimulate<override>()<suspends>:void =
        # Check after the components on the same entity are all ready
        Sleep(0.0)
        if (not Entity.GetComponent[character_surface_component]):
            Print("[gimmick_block_component] No character_surface_component (the custom character's touches cannot be detected)")
        if (Entity.GetComponent[mover_component]):
            RoleTags.Add(Entity, gimmick_mover_tag{})

    OnEndSimulation<override>():void =
        RoleTags.RemoveAll()
        (super:)OnEndSimulation()
