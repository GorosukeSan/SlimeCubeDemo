using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/Colors }
using { /UnrealEngine.com/Temporary/UI }
using { /UnrealEngine.com/Temporary/SpatialMath }
using { /Fortnite.com/UI }
using { Library.PlayerSystem }
using { Library.WidgetSystem }
using { Library.WidgetSystem.CardKit }

# The interface between the stage list (map_select_component) and an optional 3D map view placed next to it: the list finds a
#   map_view_extension among its siblings and offers a button for it; the types here are what that view reports about itself

# Entry point for another way to present the maps (the 3D map), opened from map select. Implemented by a component on the map select entity or a direct child (map_overview_component in MapViewExperimentalKit)
#   Map select only knows this interface (types that use the experimental camera API are never used directly from the flow). With no implementation, the "3D Map" button is not shown
map_view_extension<public> := interface:
    # Shows the 3D map to Agent (the map select list is already closed before this is called)
    OpenMapViewFor<public>(Agent:agent):void
    # Succeeds if the 3D map is shown to Agent
    IsMapViewShownFor<public>(Agent:agent)<decides><transacts>:void
    # MCP / tests: rotates Agent's 3D map camera by (DeltaYaw, DeltaPitch) degrees (same as dragging). Returns false if not shown
    RotateMapViewFor<public>(Agent:agent, DeltaYawDegrees:float, DeltaPitchDegrees:float):logic
    # MCP / tests: current state of Agent's 3D map (camera direction, screen positions of the callouts). Fails if not shown
    GetMapViewInfoFor<public>(Agent:agent)<decides><transacts>:map_view_info

# Current state of the 3D map (map_view_extension.GetMapViewInfoFor)
map_view_info<public> := struct:
    # Camera yaw (degrees, counterclockwise seen from above), pitch (degrees, negative looks down) and distance from the orbit center (cm)
    YawDegrees<public>:float = 0.0
    PitchDegrees<public>:float = 0.0
    DistanceCm<public>:float = 0.0
    # MapId of the map shown in the center detail panel (empty if none)
    PanelMapId<public>:string = ""
    # Whether callouts are drawn at positions derived back from the player's current camera (false = computed from the camera position, direction and field of view)
    Measured<public>:logic = false
    # Whether the view looks over the model (map_diorama_tag) rather than the real stages
    Diorama<public>:logic = false
    # Callouts (in map order)
    Pins<public>:[]map_view_pin_info = array{}

# One callout of the 3D map (map_view_info.Pins)
map_view_pin_info<public> := struct:
    MapId<public>:string = ""
    # Position of the callout tip (screen ratio; top-left 0,0 to bottom-right 1,1) computed from the current camera position, direction and field of view (up to date even right after rotating). -1 if behind the camera
    X<public>:float = 0.0
    Y<public>:float = 0.0
    # Position of the callout tip as currently drawn (screen ratio) and whether it is on screen (false if behind the camera or off screen). Drawing happens on the next frame, so right after rotating this is the previous position
    DrawnX<public>:float = 0.0
    DrawnY<public>:float = 0.0
    Shown<public>:logic = false
    # Cleared (✓) or not selectable yet (gray)
    Cleared<public>:logic = false
    Locked<public>:logic = false
