using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/Colors }
using { VerseAsset.Mesh }
using { VerseAsset.Material }

# The look of the slime cube (a glowing core inside a translucent shell), as every folder that shows one writes it: the custom character,
#   the result screen's display cube and the tops of the 3D map's pedestals (core only)
# What it does: types and functions only. Nothing is placed in the level
#   - (entity).FindBoxMesh: the SM_Box mesh on an entity (the cube mesh every block, particle and body part uses; its material slot is BoxMat)
#   - core_cube_look: makes materials of its own for a core box (M_Core) and a shell box (M_Shell) and writes their values
#       Core : ColorR/G/B, Intensity (glow), Pulse (pulse strength 0 to 1)
#       Shell: TintR/G/B, Opacity, RimIntensity (rim light), Flash (flash strength 0 to 1), CoreR/G/B (the core's color, seen through the shell)

# The SM_Box mesh on Target itself (not on its children). Fails if it has none
(Target:entity).FindBoxMesh<public>()<decides><transacts>:SM_Box =
    Found := for (Component : Target.GetComponents(), Mesh := mesh_component[Component], Box := SM_Box[Mesh]):
        Box
    Found[0]

# One cube's own core and shell materials. Hold one per cube (core_cube_look{}), call SetupCore / SetupShell once the meshes are in the scene,
#   then Write whenever the look changes. A part that was not set up is simply not written (the material set in the prefab stays)
core_cube_look<public> := class:
    var<private> CoreMaterial:?M_Core = false
    var<private> ShellMaterial:?M_Shell = false

    # Makes the core material and assigns it to Mesh. true if the core can be written now (false: Mesh is not an SM_Box).
    #   Does nothing from the second successful call on
    SetupCore<public>(Mesh:mesh_component):logic =
        if (CoreMaterial?):
            true
        else if (Box := SM_Box[Mesh]):
            Made := M_Core{}
            set Box.BoxMat = Made
            set CoreMaterial = option{Made}
            true
        else:
            false

    # Makes the shell material and assigns it to Mesh. true if the shell can be written now (false: Mesh is not an SM_Box).
    #   Does nothing from the second successful call on
    SetupShell<public>(Mesh:mesh_component):logic =
        if (ShellMaterial?):
            true
        else if (Box := SM_Box[Mesh]):
            Made := M_Shell{}
            set Box.BoxMat = Made
            set ShellMaterial = option{Made}
            true
        else:
            false

    # Succeeds once the core material exists
    HasCore<public>()<decides><transacts>:void =
        CoreMaterial?

    # Writes the core: color, glow intensity and pulse (0 to 1)
    WriteCore<public>(Color:color, Intensity:float, Pulse:float):void =
        if (Made := CoreMaterial?):
            set Made.ColorR = Color.R
            set Made.ColorG = Color.G
            set Made.ColorB = Color.B
            set Made.Intensity = Intensity
            set Made.Pulse = Pulse

    # Writes the shell: color Tint, opacity, rim light, flash strength (0 to 1) and the core's color Core
    WriteShell<public>(Tint:color, Opacity:float, Rim:float, Flash:float, Core:color):void =
        if (Made := ShellMaterial?):
            set Made.TintR = Tint.R
            set Made.TintG = Tint.G
            set Made.TintB = Tint.B
            set Made.Opacity = Opacity
            set Made.RimIntensity = Rim
            set Made.Flash = Flash
            set Made.CoreR = Core.R
            set Made.CoreG = Core.G
            set Made.CoreB = Core.B

    # Writes both: the core (color Core, Intensity, Pulse) and the shell (Tint, Opacity, Rim, Flash, and Core as the color seen through it)
    Write<public>(Core:color, Intensity:float, Pulse:float, Tint:color, Opacity:float, Rim:float, Flash:float):void =
        WriteCore(Core, Intensity, Pulse)
        WriteShell(Tint, Opacity, Rim, Flash, Core)
