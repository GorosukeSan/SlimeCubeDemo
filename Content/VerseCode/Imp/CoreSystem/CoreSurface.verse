using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { Library.SceneGraphSystem }
using { Library.CharacterSystem.SurfaceKit }

# Helpers around the touch box of a block (the Library's character_surface_component). Functions only; nothing is placed in the level

# Where a body stands on InEntity: the center of the top face of the touch box (character_surface_component) on InEntity (world, cm),
#   or InEntity's position if it has no touch box. The start and the checkpoints add their own offset to it
(InEntity:entity).GetTopFaceCenter<public>()<transacts>:vector3 =
    if (Surface := InEntity.GetComponent[character_surface_component]):
        Box := Surface.GetBox()
        vector3{Forward := (Box.MinCm.Forward + Box.MaxCm.Forward) / 2.0, Left := (Box.MinCm.Left + Box.MaxCm.Left) / 2.0, Up := Box.MaxCm.Up}
    else:
        InEntity.GetGlobalTranslation()
