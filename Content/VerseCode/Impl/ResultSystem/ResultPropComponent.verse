using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { ResultSystem.TooltipKit }

# Group names for the result stage's parts (result_prop_component.Group). Any name other than these two and the empty string is a backdrop set ("space" / "sea" etc.)
# The toy that gets poked (told apart by Id: "block" / "orb" / "crystal")
ResultToyGroup<public>()<computes>:string = "toy"
# Streaks for the fall motion (result_show_component places this entity's child boxes every frame)
ResultStreakGroup<public>()<computes>:string = "streaks"

# Offset layered onto a part (in the parent's frame): position offset (cm), rotation (applied after the part's own rotation) and scale multiplier
result_nudge<public> := struct<computes>:
    Offset<public>:vector3
    Rotation<public>:rotation
    Scale<public>:vector3

# No offset
ResultNoNudge<public>()<reads>:result_nudge =
    result_nudge{Offset := vector3{}, Rotation := IdentityRotation(), Scale := vector3{Forward := 1.0, Left := 1.0, Up := 1.0}}

# What it does: marks and animates a part of the result stage (PF_Result). Shows / hides the meshes of this entity and its descendants together (collision is always off). Bobs up and down and spins around its own Up axis
#   Group decides the role: a backdrop set ("space" / "sea" etc.; every name other than the two below and the empty string is a backdrop), "toy" (the toy that gets poked; told apart by Id), "streaks" (container for the fall-motion streaks)
#   Parts with GroundOnly = true (island / asteroid footing) are shown only for motions that have ground (hop, poke) and hidden for the fall motion
#   Bob, spin and nudge are layered onto the placed position, rotation and scale (offset from the parent; HomeOffsetCm etc., set in the prefab). Stopping returns the part to where it was placed
# Placement: a child entity of the result stage root (Result), placed in the prefab. Show / hide applies to all descendants
#   Put toys and the streak container directly under the root (result_show_component computes them as offsets from the root)
# When: called directly by result_show_component (no events; scene events do not reach components added at runtime, so place this in the prefab)
result_prop_component<public> := class<final_super>(component):

    # Which set this part belongs to ("space" / "sea" etc. = backdrop, "toy" = the toy that gets poked, "streaks" = container for the fall streaks)
    @editable:
        ToolTip := ResultPropGroupToolTip
        Categories := array{ResultCategory}
    Group<public>:string = ""
    # Name within the set (toys: "block" / "orb" / "crystal"; the name result_show_component.ForceNext takes). May be empty for backdrops
    @editable:
        ToolTip := ResultPropIdToolTip
        Categories := array{ResultCategory}
    Id<public>:string = ""
    # If true, shown only for motions that have ground (hop, poke). Default false
    @editable:
        ToolTip := ResultPropGroundOnlyToolTip
        Categories := array{ResultCategory}
    GroundOnly<public>:logic = false
    # Bob height (cm). 0 = no bob. Default 0
    @editable_number(float):
        ToolTip := ResultPropBobToolTip
        Categories := array{ResultCategory}
        MinValue := option{0.0}
        MaxValue := option{1000.0}
    BobCm<public>:float = 0.0
    # Seconds per bob cycle. Default 3
    @editable_number(float):
        ToolTip := ResultPropBobSecondsToolTip
        Categories := array{ResultCategory}
        MinValue := option{0.1}
        MaxValue := option{60.0}
    BobSeconds<public>:float = 3.0
    # Spin speed around its own Up axis (degrees / second; negative reverses). Default 0
    @editable_number(float):
        ToolTip := ResultPropSpinToolTip
        Categories := array{ResultCategory}
        MinValue := option{-720.0}
        MaxValue := option{720.0}
    SpinDegreesPerSecond<public>:float = 0.0
    # Bob phase offset (fraction of one cycle, 0-1; staggers parts that bob the same way). Default 0
    @editable_number(float):
        ToolTip := ResultPropPhaseToolTip
        Categories := array{ResultCategory}
        MinValue := option{0.0}
        MaxValue := option{1.0}
    Phase<public>:float = 0.0
    # Placed position, rotation and scale (offset from the parent). Set when the prefab is built
    #   Reading the position of an entity inside a prefab at runtime did not return the right value (v43.00 on device: clouds and planets gathered at the center of the stage), so it is taken from here instead
    @editable:
        ToolTip := ResultPropHomeToolTip
        Categories := array{ResultCategory}
    HomeKnown<public>:logic = false
    @editable:
        ToolTip := ResultPropHomeToolTip
        Categories := array{ResultCategory}
    HomeOffsetCm<public>:vector3 = vector3{}
    @editable:
        ToolTip := ResultPropHomeToolTip
        Categories := array{ResultCategory}
    HomeYawDegrees<public>:float = 0.0
    @editable:
        ToolTip := ResultPropHomeToolTip
        Categories := array{ResultCategory}
    HomePitchDegrees<public>:float = 0.0
    @editable:
        ToolTip := ResultPropHomeToolTip
        Categories := array{ResultCategory}
    HomeRollDegrees<public>:float = 0.0
    @editable:
        ToolTip := ResultPropHomeToolTip
        Categories := array{ResultCategory}
    HomeScale<public>:vector3 = vector3{Forward := 1.0, Left := 1.0, Up := 1.0}

    # Initial position, rotation and scale (offset from the parent)
    var<private> Base:?transform = false

    # Remember the current position, rotation and scale (does nothing from the second call on)
    Remember<public>():void =
        if (not Base?):
            # Placed position (the @editable values when HomeKnown; not read from the entity)
            set Base = option{if (HomeKnown?) then transform{Translation := HomeOffsetCm, Rotation := MakeRotationFromYawPitchRollDegrees(HomeYawDegrees, HomePitchDegrees, HomeRollDegrees), Scale := HomeScale} else ReadPlace()}

    # The part's place read from the entity (the one it had before it was hidden, if it was hidden first)
    ReadPlace<private>()<transacts>:transform =
        PlaceBeforeHiding? or Entity.GetLocalTransform()

    # The remembered position, rotation and scale. Fails if not remembered yet
    GetBase<public>()<decides><transacts>:transform =
        Base?

    # Succeeds if the part neither bobs nor spins
    IsStill<public>()<decides><transacts>:void =
        BobCm = 0.0
        SpinDegreesPerSecond = 0.0

    # Show / hide the part. Hiding does not turn the meshes off: it shrinks the part to nothing at the stage root, and showing puts it
    #   back at its remembered place and size. A mesh that was just turned on took a second or two to appear (v43.00), so a set shown
    #   by enabling its meshes was not there yet when the result opened; a transform takes effect on the next frame.
    #   The first call makes sure the meshes are on and have no collision (looked up then: right after start, child entity meshes
    #   were sometimes not all there yet)
    SetShown<public>(Visible:logic):void =
        if (not MeshesReady?):
            set MeshesReady = true
            for (Mesh : ResultMeshesUnder(Entity)):
                Mesh.Enable()
                set Mesh.Collidable = false
        set Shown = Visible
        if (Visible?):
            if (Home := Base?):
                Entity.SetLocalTransform(Home)
        else:
            # The place it had before it was first hidden is kept for Remember (a part without HomeKnown reads its place from the entity)
            if (not PlaceBeforeHiding?):
                set PlaceBeforeHiding = option{Entity.GetLocalTransform()}
            Entity.SetLocalTransform(ResultHiddenPlace())

    # Succeeds while the part is shown
    IsShown<public>()<decides><transacts>:void =
        Shown?

    var<private> Shown:logic = true
    var<private> MeshesReady:logic = false
    var<private> PlaceBeforeHiding:?transform = false

    # Place the part with the bob / spin at Seconds plus Nudge (from the remembered position; does nothing if not remembered)
    Animate<public>(Seconds:float, Nudge:result_nudge):void =
        if (Shown?, Home := Base?):
            Bob := if (BobCm <> 0.0) then BobCm * Sin(2.0 * PiFloat * (Seconds / Max(BobSeconds, 0.1) + Phase)) else 0.0
            Spin := MakeRotationDegrees(vector3{Up := 1.0}, SpinDegreesPerSecond * Seconds)
            Entity.SetLocalTransform(transform{Translation := Home.Translation + vector3{Up := Bob} + Nudge.Offset, Rotation := Spin * Home.Rotation * Nudge.Rotation, Scale := Home.Scale * Nudge.Scale})

    # Return to the remembered position, rotation and scale
    Reset<public>():void =
        if (Shown?, Home := Base?):
            Entity.SetLocalTransform(Home)

# Meshes of Root and its descendant entities
ResultMeshesUnder<public>(Root:entity)<transacts>:[]mesh_component =
    Own := for (Component : Root.GetComponents(), Mesh := mesh_component[Component]):
        Mesh
    Below := for (Child : Root.FindDescendantEntities(entity), Child <> Root, Component : Child.GetComponents(), Mesh := mesh_component[Component]):
        Mesh
    Own + Below

# Where every hidden part waits: at the origin of its parent (the stage root), too small to see.
#   Not at its own place: changes to an entity more than about 150 m from a player do not reach that player (v44.10). The backdrop stands farther than
#   that from the course, so when it was shrunk where it stood, the players there kept seeing it at full size
ResultHiddenPlace<public>()<transacts>:transform =
    Tiny := ResultHiddenScale()
    transform{Scale := vector3{Forward := Tiny, Left := Tiny, Up := Tiny}}
