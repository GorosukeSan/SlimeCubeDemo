using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { /Verse.org/Colors }
using { /Verse.org/Random }
using { VerseAsset.Mesh }
using { VerseAsset.Material }

# The small box particles of the game: one place for what every effect made of boxes needs (no Niagara: each particle is a small SM_Box
#   moved by Verse). Used by the blocks' bursts, an orb's glass breaking and the body's movement effects
#   (which keep their own pool of boxes but place them with PlaceBoxAtCenter)
#   - MakeFxBox: a box entity for one particle (no collision, not queryable)
#   - PlaceBoxAtCenter: puts a box of a given size at a center (SM_Box has its origin at the middle of its bottom)
#   - PlayBoxBurst / (entity).PlayBlockBurst: a burst of boxes that fly, fall, spin and shrink away, described by a core_box_burst_look

# Where the particles of a burst start
core_box_burst_from<public> := enum:
    # Spread over the top face
    Top
    # Anywhere inside the box (something breaking apart)
    Volume
    # Around the edge of the top face (a ring)
    Rim

# One kind of burst
core_box_burst_look<public> := struct<computes>:
    From<public>:core_box_burst_from = core_box_burst_from.Top
    Count<public>:int = 10
    Seconds<public>:float = 0.6
    # Glowing boxes (M_Fx: Color, Intensity, Opacity) or, with Glass, glass shards (M_ItemShard; the three values are not used)
    Glass<public>:logic = false
    Color<public>:color = color{R := 1.0, G := 1.0, B := 1.0}
    Intensity<public>:float = 2.0
    Opacity<public>:float = 0.9
    # Speed outward (across up) and upward, cm/s, each picked between Min and Max
    OutMinCm<public>:float = 80.0
    OutMaxCm<public>:float = 220.0
    UpMinCm<public>:float = 150.0
    UpMaxCm<public>:float = 380.0
    GravityCm<public>:float = 980.0
    # Particle size (cm, picked between Min and Max). ThinRatio below 1 makes plates (one side that much thinner)
    SizeMinCm<public>:float = 8.0
    SizeMaxCm<public>:float = 18.0
    ThinRatio<public>:float = 1.0
    SpinDegrees<public>:float = 540.0
    # When the particles start to shrink and fade, as a part of Seconds (0.5 = over the last half)
    FadeFrom<public>:float = 0.5

core_box_burst_particle<internal> := class:
    Entity<internal>:entity
    Material<internal>:?M_Fx
    Start<internal>:vector3
    Velocity<internal>:vector3
    SizeCm<internal>:float
    Spin<internal>:vector3

# A box entity for one particle under Parent: an SM_Box without collision. With Glow its own M_Fx material is returned too (set its
#   ColorR / ColorG / ColorB / Intensity / Opacity); without, it gets the glass shard material
MakeFxBox<public>(Parent:entity, Glow:logic):tuple(entity, ?M_Fx) =
    Made := entity{}
    Plate := SM_Box{Entity := Made}
    set Plate.Collidable = false
    set Plate.Queryable = false
    MaybeMaterial:?M_Fx = if (Glow?) then option{M_Fx{}} else false
    if (Material := MaybeMaterial?):
        set Plate.BoxMat = Material
    else:
        set Plate.BoxMat = M_ItemShard{}
    Made.AddComponents(array{Plate})
    Parent.AddEntities(array{Made})
    (Made, MaybeMaterial)

# Puts the box Target (an SM_Box entity: 100 cm, origin at the middle of its bottom) so that a box of SizeCm (forward, left, up) is
#   centered at Center with Rotation
PlaceBoxAtCenter<public>(Target:entity, Center:vector3, Rotation:rotation, SizeCm:vector3):void =
    Pivot := Center - Rotation.GetUpAxis() * (SizeCm.Up * 0.5)
    Target.SetGlobalTransform(transform{Translation := Pivot, Rotation := Rotation, Scale := vector3{Forward := Max(SizeCm.Forward, 0.01) / 100.0, Left := Max(SizeCm.Left, 0.01) / 100.0, Up := Max(SizeCm.Up, 0.01) / 100.0}})

# Plays one burst (returns when it is over; call with spawn). The particles start in the box whose bottom center is Base.Translation,
#   turned by Base.Rotation, with half sizes HalfCm (zero = all from one point), and exist only while it plays (under Owner's simulation
#   entity, so hiding or moving Owner does not affect them)
PlayBoxBurst<public>(Owner:entity, Base:transform, HalfCm:vector3, Look:core_box_burst_look)<suspends>:void =
    Holder := entity{}
    Parent := if (Root := Owner.GetSimulationEntity[]) then Root else Owner
    Parent.AddEntities(array{Holder})
    defer:
        Holder.RemoveFromParent()
    Total := Max(Look.Count, 1)
    Particles := for (Index := 0..Total - 1):
        Made := MakeFxBox(Holder, logic{not Look.Glass?})
        if (Material := Made(1)?):
            set Material.ColorR = Look.Color.R
            set Material.ColorG = Look.Color.G
            set Material.ColorB = Look.Color.B
            set Material.Intensity = Look.Intensity
            set Material.Opacity = Look.Opacity
        Radians := (360.0 * (Index * 1.0) / (Total * 1.0) + GetRandomFloat(-20.0, 20.0)) * PiFloat / 180.0
        Out := vector3{Forward := Cos(Radians), Left := Sin(Radians)}
        # Start point in the box's own frame (origin at the bottom center)
        Local := case (Look.From):
            core_box_burst_from.Top => vector3{Forward := GetRandomFloat(-HalfCm.Forward, HalfCm.Forward), Left := GetRandomFloat(-HalfCm.Left, HalfCm.Left), Up := HalfCm.Up * 2.0}
            core_box_burst_from.Volume => vector3{Forward := GetRandomFloat(-HalfCm.Forward, HalfCm.Forward), Left := GetRandomFloat(-HalfCm.Left, HalfCm.Left), Up := GetRandomFloat(0.0, HalfCm.Up * 2.0)}
            core_box_burst_from.Rim => vector3{Forward := Out.Forward * HalfCm.Forward, Left := Out.Left * HalfCm.Left, Up := HalfCm.Up * 2.0}
        Speed := Out * GetRandomFloat(Look.OutMinCm, Look.OutMaxCm) + vector3{Up := GetRandomFloat(Look.UpMinCm, Look.UpMaxCm)}
        core_box_burst_particle:
            Entity := Made(0)
            Material := Made(1)
            Start := Base.Translation + Local * Base.Rotation
            Velocity := Speed * Base.Rotation
            SizeCm := GetRandomFloat(Look.SizeMinCm, Look.SizeMaxCm)
            Spin := vector3{Forward := GetRandomFloat(-Look.SpinDegrees, Look.SpinDegrees), Left := GetRandomFloat(-Look.SpinDegrees, Look.SpinDegrees), Up := GetRandomFloat(-Look.SpinDegrees, Look.SpinDegrees)}
    Down := vector3{Up := -1.0} * Base.Rotation
    Began := GetSimulationElapsedTime()
    Life := Max(Look.Seconds, 0.05)
    FadeFrom := Clamp(Look.FadeFrom, 0.0, 0.99)
    loop:
        Elapsed := GetSimulationElapsedTime() - Began
        if (Elapsed >= Life):
            break
        T := Elapsed / Life
        Fade := if (T < FadeFrom) then 1.0 else Max(1.0 - (T - FadeFrom) / (1.0 - FadeFrom), 0.0)
        for (Each : Particles):
            Position := Each.Start + Each.Velocity * Elapsed + Down * (0.5 * Look.GravityCm * Elapsed * Elapsed)
            Rotation := MakeRotationFromYawPitchRollDegrees(Each.Spin.Up * Elapsed, Each.Spin.Left * Elapsed, Each.Spin.Forward * Elapsed)
            Size := Each.SizeCm * Fade
            PlaceBoxAtCenter(Each.Entity, Position, Rotation, vector3{Forward := Size, Left := Size * Look.ThinRatio, Up := Size})
            if (Material := Each.Material?):
                set Material.Opacity = Look.Opacity * Fade
        Sleep(0.0)

# Plays one burst at a block: the box is the block itself (its size is read from the entity's scale: a 100 cm box mesh with its origin at
#   the bottom center). Returns when it is over; call with spawn
(Block:entity).PlayBlockBurst<public>(Look:core_box_burst_look)<suspends>:void =
    Base := Block.GetGlobalTransform()
    PlayBoxBurst(Block, Base, vector3{Forward := Abs(Base.Scale.Forward) * 50.0, Left := Abs(Base.Scale.Left) * 50.0, Up := Abs(Base.Scale.Up) * 50.0}, Look)
