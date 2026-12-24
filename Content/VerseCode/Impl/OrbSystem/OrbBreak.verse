using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { /Verse.org/Random }
using { VerseAsset.Mesh }
using { VerseAsset.Material }
using { CoreSystem }

# What it does: the effect shown when an orb is taken. The icon stays in place (does not move) while the outer glass breaks and shards fly out
#   Icon: makes a copy of the orb mesh (SM_Item) where only the icon slot (IconMat) keeps the orb's material; the glass and double-ring slots use M_ItemHidden (draws nothing).
#     It stays at the same position for IconHoldSeconds and is then removed (the icon plate's size is set by the material, so it is removed without shrinking)
#   Shards: ShardCount thin glass plates fly outward from the center of the diamond, fall under gravity while spinning, and shrink away
#     at the end (a burst: CoreSystem's PlayBoxBurst with OrbShardLook)
#   All are entities that exist only during the effect (hung under a holder created as a child of the orb, and removed when done)
# Caller: orb_component (on every pickup_component.PickedEvent)
orb_break_settings<internal> := struct:
    IconHoldSeconds:float = 0.5
    ShardCount:int = 12
    ShardSeconds:float = 0.7
    ShardSpeedMinCm:float = 220.0
    ShardSpeedMaxCm:float = 420.0
    ShardLiftCm:float = 160.0
    GravityCm:float = 980.0
    # Height of the diamond's center (from the orb entity's position; the center of the SM_Item plate)
    CenterUpCm:float = 50.0

# Shows the break effect once at the position of Orb (the orb's entity). Icon is the orb's SM_Item (its icon material is copied; shards only if missing)
PlayOrbBreak<internal>(Orb:entity, Icon:?SM_Item, Settings:orb_break_settings)<suspends>:void =
    Base := Orb.GetGlobalTransform()
    Center := Base.Translation + vector3{Up := Settings.CenterUpCm}
    Holder := entity{}
    Orb.AddEntities(array{Holder})
    defer:
        Holder.RemoveFromParent()
    # Copy of the icon (same position and rotation; the icon plate faces the camera through its material and its bobbing depends on time, so it keeps looking exactly like the orb)
    var IconEntity:?entity = false
    if (Source := Icon?):
        Made := entity{}
        Copy := SM_Item{Entity := Made}
        set Copy.Collidable = false
        set Copy.Queryable = false
        set Copy.ItemMat = M_ItemHidden{}
        set Copy.RingMat = M_ItemHidden{}
        set Copy.IconMat = Source.IconMat
        Made.AddComponents(array{Copy})
        Holder.AddEntities(array{Made})
        Made.SetGlobalTransform(Base)
        set IconEntity = option{Made}
    # Shards: a burst of glass plates from the center of the diamond (CoreSystem's PlayBoxBurst), running on its own
    spawn{PlayBoxBurst(Orb, transform{Translation := Center, Rotation := IdentityRotation(), Scale := vector3{Forward := 1.0, Left := 1.0, Up := 1.0}}, vector3{}, OrbShardLook(Settings))}
    # The icon stays for IconHoldSeconds; the holder goes when both the icon and the shards are done
    Sleep(Settings.IconHoldSeconds)
    if (Made := IconEntity?):
        Made.RemoveFromParent()
    Sleep(Max(Settings.ShardSeconds - Settings.IconHoldSeconds, 0.0))

# The glass shards of the break as a burst
OrbShardLook<internal>(Settings:orb_break_settings)<transacts>:core_box_burst_look =
    core_box_burst_look:
        From := core_box_burst_from.Volume
        Count := Settings.ShardCount
        Seconds := Settings.ShardSeconds
        Glass := true
        OutMinCm := Settings.ShardSpeedMinCm * 0.8
        OutMaxCm := Settings.ShardSpeedMaxCm * 0.9
        UpMinCm := Settings.ShardLiftCm - Settings.ShardSpeedMinCm * 0.4
        UpMaxCm := Settings.ShardLiftCm + Settings.ShardSpeedMaxCm * 0.9
        GravityCm := Settings.GravityCm
        SizeMinCm := 8.0
        SizeMaxCm := 17.0
        ThinRatio := 0.15
        SpinDegrees := 720.0
        FadeFrom := 0.6
