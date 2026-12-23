using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { /Verse.org/Colors }
using { /Verse.org/Random }
using { Library.CharacterSystem }
using { Library.CharacterSystem.MoveKit }
using { CoreSystem }
using { VerseAsset.Material }

# The particles of avatar_move_fx_component: what one particle is (kind, look, state) and the small direction helpers the effects share.
#   The component keeps a pool of these (one per child box entity) and moves them every frame; avatar_spawn_fx_component starts the Gather / Scatter ones

# Particle kind
avatar_move_fx_kind<internal> := enum:
    # A small box flies out, shrinks and vanishes (dust)
    Puff
    # A long thin box stretches, thins and vanishes (wind streak)
    Streak
    # Small boxes gather from around into the core (spawn)
    Gather
    # The body breaks into boxes that fly off in an arc (defeated)
    Scatter

# Particle color (values written to M_Fx)
avatar_move_fx_look<internal> := struct:
    Color:color = color{R := 1.0, G := 1.0, B := 1.0}
    Intensity:float = 1.0
    Opacity:float = 0.5

# One particle (avatar_move_fx_component makes one per child entity and reuses it)
avatar_move_fx_particle<internal> := class<internal>:
    Entity<internal>:entity
    var Material<internal>:?M_Fx = false
    var Shown<internal>:logic = true
    var Active<internal>:logic = false
    var Kind<internal>:avatar_move_fx_kind = avatar_move_fx_kind.Puff
    var StartSeconds<internal>:float = 0.0
    var LifeSeconds<internal>:float = 0.25
    var Look<internal>:avatar_move_fx_look = avatar_move_fx_look{}
    # Last written opacity (not written if unchanged)
    var LastOpacity<internal>:float = -1.0
    # Puff: start position (world), initial velocity (cm/s), rise by the end of its life (cm), size (cm), initial spin angle and spin speed (degrees, degrees/second)
    var Origin<internal>:vector3 = vector3{}
    var Velocity<internal>:vector3 = vector3{}
    var LiftCm<internal>:float = 0.0
    var SizeCm<internal>:float = 6.0
    var SpinYaw<internal>:float = 0.0
    var SpinRate<internal>:float = 0.0
    # Streak: back end / front end (world), direction (horizontal unit vector) and its rotation, offset from the body's feet, thickness, maximum length, the time until which it follows the body, and t at release (1 before release)
    var Tail<internal>:vector3 = vector3{}
    var Head<internal>:vector3 = vector3{}
    var Direction<internal>:vector3 = vector3{Forward := 1.0}
    var Rotation<internal>:rotation = IdentityRotation()
    var Offset<internal>:vector3 = vector3{}
    var ThicknessCm<internal>:float = 3.0
    var MaxLengthCm<internal>:float = 200.0
    var FollowUntil<internal>:float = 0.0
    var ReleaseT<internal>:float = 1.0
    # Gather: angle swirled on the way to the core (degrees). Scatter: height of the arc on the way to the goal (cm). Both are set by whoever starts the particle
    var SwirlDegrees<internal>:float = 0.0
    var ArcCm<internal>:float = 0.0

    # Creates a material M_Fx{} just for this particle and assigns it (when it is the mesh_component of an SM_Box). Without one, it vanishes by size only
    SetupMaterial<internal>():void =
        if (Box := Entity.FindBoxMesh[]):
            Made := M_Fx{}
            set Box.BoxMat = Made
            set Material = option{Made}
        else:
            Print("[avatar_move_fx_component] The particle entity has no SM_Box mesh (color and opacity will not change)")

    # Sets the color, glow intensity and opacity when it appears
    ApplyLook<internal>():void =
        if (Made := Material?):
            set Made.ColorR = Look.Color.R
            set Made.ColorG = Look.Color.G
            set Made.ColorB = Look.Color.B
            set Made.Intensity = Look.Intensity
            set Made.Opacity = Look.Opacity
            set LastOpacity = Look.Opacity

    Fade<internal>(Opacity:float):void =
        if (Made := Material?, Abs(Opacity - LastOpacity) > 0.01):
            set Made.Opacity = Opacity
            set LastOpacity = Opacity

    # Places it at center Center (world) with the rotation and size Dimensions (cm; forward, left, up) and shows it. The SM_Box origin is the middle of its bottom, so it is lowered by half the height along its up axis. Hidden if the size is almost 0
    Place<internal>(Center:vector3, InRotation:rotation, Dimensions:vector3):void =
        if (Dimensions.Forward < 0.2 or Dimensions.Left < 0.2 or Dimensions.Up < 0.2):
            Show(false)
            return
        PlaceBoxAtCenter(Entity, Center, InRotation, Dimensions)
        Show(true)

    # Show / hide (enables / disables the meshes; does nothing if unchanged)
    Show<internal>(Visible:logic):void =
        if (Shown <> Visible):
            set Shown = Visible
            for (Component : Entity.GetComponents(), Mesh := mesh_component[Component]):
                if (Visible?) then Mesh.Enable() else Mesh.Disable()

# A horizontal direction perpendicular to the horizontal direction Direction (90 degrees to the left of Direction)
AvatarFxSide<internal>(Direction:vector3)<computes>:vector3 =
    vector3{Forward := -Direction.Left, Left := Direction.Forward}
