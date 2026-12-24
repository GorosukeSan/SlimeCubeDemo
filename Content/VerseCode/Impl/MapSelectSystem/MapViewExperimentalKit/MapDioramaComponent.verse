using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { /Verse.org/Colors }
using { Library.SceneGraphSystem }
using { Library.WidgetSystem }
using { CoreSystem }
using { UiSystem }
using { CourseSystem }
using { MapSelectSystem.TooltipKit }

# What it does: root of the model (diorama) made just for the 3D map. Its descendants hold one pedestal (map_diorama_node_component) per stage, and the 3D map (map_overview_component) looks over this model
#   Not the real stages: a small island placed away from them, with pedestals lined up in stage order (card Order) and joined by paths (part of the prefab)
#   At start, the top of each pedestal is lit in the AccentColor of the card_info_component of its map (the course_map_component with the same MapId) (same for everyone; cleared or not is per player, so the 3D map callouts show that)
#   The camera direction (ViewYawDegrees, ViewPitchDegrees), distance (ViewDistanceCm; 0 fits every pedestal) and callout height (PinLiftCm) are set here
# Placement: a top-level entity (named Map3D; prefab PF_Map3D). In the air, away from the stages, lobby and result area. Pedestal entities (map_diorama_node_component) among its descendants
# When: from start until it stops
# Tags: map_diorama_tag on this entity (the 3D map finds it by this tag; without it the 3D map looks over the real stages)
# From outside: FindNode / GetNodes / GetViewYawDegrees
map_diorama_component<public> := class<final_super>(component):

    # Camera yaw (degrees, counterclockwise seen from above). Added to this entity's Forward as 0. Default 110 (looks slightly diagonally from the side at the direction the pedestals line up)
    @editable_number(float):
        ToolTip := DioramaViewYawToolTip
        Categories := array{MapSelectCategory}
        MinValue := option{-360.0}
        MaxValue := option{360.0}
    ViewYawDegrees<public>:float = 110.0
    # Camera pitch (degrees, negative looks down). Default -35
    @editable_number(float):
        ToolTip := DioramaViewPitchToolTip
        Categories := array{MapSelectCategory}
        MinValue := option{-89.0}
        MaxValue := option{0.0}
    ViewPitchDegrees<public>:float = -35.0
    # Camera distance from the center of the model (cm). 0 picks a distance that fits every pedestal and callout on screen. Default 0
    @editable_number(float):
        ToolTip := DioramaViewDistanceToolTip
        Categories := array{MapSelectCategory}
        MinValue := option{0.0}
        MaxValue := option{100000.0}
    ViewDistanceCm<public>:float = 0.0
    # How far above the top of a pedestal the callout tip is placed (cm). Default 120
    @editable_number(float):
        ToolTip := DioramaPinLiftToolTip
        Categories := array{MapSelectCategory}
        MinValue := option{0.0}
        MaxValue := option{10000.0}
    PinLiftCm<public>:float = 120.0

    RoleTags<private>:core_entity_tags = core_entity_tags{}

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        RoleTags.Add(Entity, map_diorama_tag{})

    OnEndSimulation<override>():void =
        RoleTags.RemoveAll()
        (super:)OnEndSimulation()

    OnSimulate<override>()<suspends>:void =
        # Tint once the map roots (course_map_tag) are all present
        Sleep(0.0)
        Maps := for (Tagged : Entity.FindWorldTagged(course_map_tag), Map := Tagged.GetComponent[course_map_component]):
            Map
        var Missing:[]string = array{}
        for (Node : GetNodes()):
            Found := for (Map : Maps, Map.MapId = Node.MapId):
                Map
            if (Map := Found[0]):
                Accent := if (Info := Map.FindCardInfo[]) then Info.AccentColor else ThemeCrystal()
                Node.SetTint(Accent, ThemeMap3DNodeIntensity())
            else:
                Node.SetTint(ThemeMuted(), 0.5)
                set Missing += array{Node.MapId}
        if (Missing.Length > 0):
            Print("[map_diorama_component] Some pedestals have no map ({Missing.Length}). Rebuild the 3D map model so that it has one pedestal per map")

    # All pedestals among the descendants (map_diorama_node_component)
    GetNodes<public>()<transacts>:[]map_diorama_node_component =
        for (Node : Entity.FindDescendantComponents(map_diorama_node_component)):
            Node

    # The pedestal for MapId. Fails if there is none
    FindNode<public>(MapId:string)<decides><transacts>:map_diorama_node_component =
        Found := for (Node : GetNodes(), Node.MapId = MapId):
            Node
        Found[0]

    # Camera yaw (degrees, world, counterclockwise seen from above; same convention as YawDegrees of player_orbit_camera) = this entity's forward direction + ViewYawDegrees
    GetViewYawDegrees<public>()<transacts>:float =
        Front := Entity.GetGlobalTransform().Rotation.GetForwardAxis()
        BaseYaw := if (Front.Forward * Front.Forward + Front.Left * Front.Left > 0.000001) then ArcTan(Front.Left, Front.Forward) * 180.0 / PiFloat else 0.0
        BaseYaw + ViewYawDegrees

# What it does: one pedestal of the 3D map model (one stage). The callout of the MapId stage appears above the top of this pedestal (GetTopPosition)
#   Creates an M_Core just for this pedestal (CoreSystem's core_cube_look), sets it on the SM_Box mesh of the same entity (the box at the top of the pedestal), and lights it in the map's color with SetTint
# Placement: a descendant of the map_diorama_component entity. Goes on the entity of the box at the top of the pedestal (SM_Box; origin at the center of its bottom) (part of the prefab)
map_diorama_node_component<public> := class<final_super>(component):

    # MapId of the stage for this pedestal
    @editable:
        ToolTip := DioramaNodeMapIdToolTip
        Categories := array{MapSelectCategory}
    MapId<public>:string = ""
    # Height from this entity's position (center of the box bottom) to the top of the pedestal (cm). Default 80
    @editable_number(float):
        ToolTip := DioramaNodeTopToolTip
        Categories := array{MapSelectCategory}
        MinValue := option{0.0}
        MaxValue := option{10000.0}
    TopHeightCm<public>:float = 80.0

    # The top box's own material (CoreSystem's core_cube_look; core only)
    Look<private>:core_cube_look = core_cube_look{}

    # Center of the pedestal top (world)
    GetTopPosition<public>()<transacts>:vector3 =
        Entity.GetGlobalTranslation() + vector3{Up := TopHeightCm}

    # Lights the top box in Color (Intensity is the light strength; ColorR/G/B and Intensity of M_Core). Does nothing if there is no SM_Box mesh
    SetTint<public>(Color:color, Intensity:float):void =
        if (not Look.HasCore[]):
            if (Box := Entity.FindBoxMesh[]):
                Look.SetupCore(Box)
            else:
                Print("[map_diorama_node_component] {MapId}: no SM_Box mesh on the same entity (no tint applied)")
        Look.WriteCore(Color, Intensity, 0.15)
