using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { CoreSystem }
using { CourseSystem.TooltipKit }
using { CourseSystem.TagKit }

# What it does: the map's start. Where players go after choosing the map, and where they return until they pass a checkpoint
#   Standing position: if the same entity has a character_surface_component (CharacterSystem), the center of that box's top face; otherwise this entity's position (CoreSystem's GetTopFaceCenter). Plus SpawnOffsetCm. Facing is this entity's horizontal facing
# Placement: one child of the map root (course_map_component), named Course_<MapId>_<block id> like every block. To make it a cube platform, also put the mesh and a character_surface_component on the same entity
# When: from start until it stops
# Tags: course_start_tag on this entity (derived from core_block_tag)
# From outside: GetSpawnPosition / GetSpawnYawDegrees
course_start_component<public> := class<final_super>(component):

    # Offset of the standing position (cm, world axes). Default is 5 up (from the box's top face or the entity position)
    @editable:
        ToolTip := StartSpawnOffsetToolTip
        Categories := array{CourseCategory}
    SpawnOffsetCm<public>:vector3 = vector3{Up := 5.0}

    RoleTags<private>:core_entity_tags = core_entity_tags{}

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        RoleTags.Add(Entity, course_start_tag{})

    OnEndSimulation<override>():void =
        RoleTags.RemoveAll()
        (super:)OnEndSimulation()

    # Standing position (feet; world, cm)
    GetSpawnPosition<public>()<transacts>:vector3 =
        Entity.GetTopFaceCenter() + SpawnOffsetCm

    # Horizontal facing at the start (degrees; this entity's Yaw)
    GetSpawnYawDegrees<public>()<transacts>:float =
        Entity.GetGlobalTransform().Rotation.GetYawPitchRollDegrees()(0)
