using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { /Verse.org/Colors }
using { /Verse.org/Random }
using { Library.SceneGraphSystem }
using { Library.CharacterSystem }
using { Library.CharacterSystem.MoveKit }
using { AvatarSystem.TooltipKit }

# What it does: emits short-lived small box particles (in place of a particle system) that follow the custom character's movement. No Niagara: box entities laid out in the prefab are reused and moved every frame from Verse
#   Jump (Jumped)         : JumpPuffCount particles burst from the feet along the ground, then shrink, fade and vanish (PuffSeconds). Biased slightly opposite to the direction of travel (the push-off)
#   Air jump (AirJumped)  : AirJumpPuffCount particles at the feet in a horizontal ring, slightly downward (as if stepping on air)
#   Wall kick (WallKicked): WallKickPuffCount particles in a vertical ring along the kicked wall (the wall direction is the opposite of the horizontal velocity right after the kick)
#   Landing (LandedEvent) : spreads in a ring at the feet. Nothing if the landing speed is below LandMinSpeedCmPerSecond. The closer to LandFullSpeedCmPerSecond, the higher the count, size and speed
#   Dash (Dashed)         : DashStreakCount long thin wind streaks along the dash direction, around the body (DashStreakSpreadCm from the body's center line).
#                           During the dash the front end stays attached to the body and the streak stretches (up to DashStreakMaxLengthCm; beyond that the back end follows too), then it thins while the back end shrinks forward and vanishes
#                           While dashing (IsDashing of the dash component) one thin streak is added every DashTrailIntervalSeconds
#   Running               : while running on the ground faster than RunDustMinSpeedCmPerSecond, one small particle behind the feet every RunDustStrideCm travelled
#   Spawn / defeated      : the gathering and scattering boxes belong to avatar_spawn_fx_component on the same entity. It takes its boxes from this pool
#                           (FindPoolBody / GetPoolSize / Acquire / Begin / SpawnAirRing below) and this component moves them every frame like the others
#   Particle color, glow and opacity go into a material M_Fx{} created per particle (ColorR/G/B, Intensity, Opacity). When vanishing, both the size and the Opacity go down
# Coordinates: particles move as things placed in the world (they stay where they appeared while the body moves away). The particle entities are descendants of the body (which moves and turns), so their world position is rewritten every frame with SetGlobalTransform
#   Writing happens inside the body's PostMoveEvent (after the body has finished this frame's move and the facing component has finished turning it. The subscription is made one frame after start so that it is called after the Library parts)
#   ⚠ While riding a moving floor, particles look offset by the amount character_ride_component carries the body in PostPhysics (one frame's worth; a few cm, which should not be noticeable)
# Cost: only as many particles as there are child entities (reused; if there are not enough, the oldest particle is taken). On frames with no live particles, it only decides whether to add running particles or dash streaks
# Placement: Char_Fx directly under the body (root) of PF_Character (part of the prefab). Its children are SM_Box entities (material M_Fx, no collision, no shadow)
#   Do not put it under Char_Look: the children of Char_Look are the look parts (shell, core, cells), while particles are placed in the world regardless of the body's facing or squash and stretch
# From outside: nothing public. The pool functions marked <internal> are for avatar_spawn_fx_component
# Requires: an ancestor body (the same entity as character_motor_component). If a dash component (character_dash_component) is on that entity, streaks stay attached to the body during the dash and thin streaks are added
# ⚠ Unverified: whether writing SetGlobalTransform every frame on a prefab's child entities keeps them visibly at their world position while the body moves (in-game, v43.00)
# ⚠ Unverified: whether rewriting a material's var value (Opacity) every frame after it is assigned to a mesh_component changes the look (same assumption as avatar_core_color_component). Even if it does not, particles still vanish by size
avatar_move_fx_component<public> := class<final_super>(component):

    # Height of the middle of the body (cm, from the feet). The height of the dash streaks and the wall kick ring, and the core height avatar_spawn_fx_component gathers to / breaks from. Default 55
    @editable_number(float):
        ToolTip := MoveFxCenterUpToolTip
        Categories := array{MoveFxCategory}
        MinValue := option{0.0}
        MaxValue := option{500.0}
    CenterUpCm<public>:float = 55.0

    # Dust particle color, glow intensity and opacity
    @editable:
        ToolTip := MoveFxDustColorToolTip
        Categories := array{MoveFxCategory}
    DustColor<public>:color = color{R := 0.80, G := 0.92, B := 1.0}
    @editable_number(float):
        ToolTip := MoveFxDustIntensityToolTip
        Categories := array{MoveFxCategory}
        MinValue := option{0.0}
        MaxValue := option{50.0}
    DustIntensity<public>:float = 1.6
    @editable_number(float):
        ToolTip := MoveFxDustOpacityToolTip
        Categories := array{MoveFxCategory}
        MinValue := option{0.0}
        MaxValue := option{1.0}
    DustOpacity<public>:float = 0.55

    # Wind streak color, glow intensity and opacity
    @editable:
        ToolTip := MoveFxWindColorToolTip
        Categories := array{MoveFxCategory}
    WindColor<public>:color = color{R := 0.55, G := 0.95, B := 1.0}
    @editable_number(float):
        ToolTip := MoveFxWindIntensityToolTip
        Categories := array{MoveFxCategory}
        MinValue := option{0.0}
        MaxValue := option{50.0}
    WindIntensity<public>:float = 4.0
    @editable_number(float):
        ToolTip := MoveFxWindOpacityToolTip
        Categories := array{MoveFxCategory}
        MinValue := option{0.0}
        MaxValue := option{1.0}
    WindOpacity<public>:float = 0.75

    # Lifetime (seconds) and size (cm) of one dust particle
    @editable_number(float):
        ToolTip := MoveFxPuffSecondsToolTip
        Categories := array{MoveFxCategory}
        MinValue := option{0.05}
        MaxValue := option{3.0}
    PuffSeconds<public>:float = 0.26
    @editable_number(float):
        ToolTip := MoveFxPuffSizeToolTip
        Categories := array{MoveFxCategory}
        MinValue := option{0.5}
        MaxValue := option{100.0}
    PuffSizeCm<public>:float = 7.0

    # Number of particles for a jump (from the ground), and the particle speed for jump, air jump and wall kick
    @editable_number(int):
        ToolTip := MoveFxJumpCountToolTip
        Categories := array{MoveFxCategory}
        MinValue := option{0}
        MaxValue := option{16}
    JumpPuffCount<public>:int = 5
    @editable_number(float):
        ToolTip := MoveFxJumpSpeedToolTip
        Categories := array{MoveFxCategory}
        MinValue := option{0.0}
        MaxValue := option{5000.0}
    JumpPuffSpeedCmPerSecond<public>:float = 260.0
    # Number of particles for air jump / wall kick
    @editable_number(int):
        ToolTip := MoveFxAirJumpCountToolTip
        Categories := array{MoveFxCategory}
        MinValue := option{0}
        MaxValue := option{16}
    AirJumpPuffCount<public>:int = 6
    @editable_number(int):
        ToolTip := MoveFxWallKickCountToolTip
        Categories := array{MoveFxCategory}
        MinValue := option{0}
        MaxValue := option{16}
    WallKickPuffCount<public>:int = 6

    # Landing: speed range that emits particles (cm/s), counts, and spread speed
    @editable_number(float):
        ToolTip := MoveFxLandMinSpeedToolTip
        Categories := array{MoveFxCategory}
        MinValue := option{0.0}
        MaxValue := option{10000.0}
    LandMinSpeedCmPerSecond<public>:float = 600.0
    @editable_number(float):
        ToolTip := MoveFxLandFullSpeedToolTip
        Categories := array{MoveFxCategory}
        MinValue := option{0.0}
        MaxValue := option{10000.0}
    LandFullSpeedCmPerSecond<public>:float = 1800.0
    @editable_number(int):
        ToolTip := MoveFxLandCountMinToolTip
        Categories := array{MoveFxCategory}
        MinValue := option{0}
        MaxValue := option{16}
    LandPuffCountMin<public>:int = 4
    @editable_number(int):
        ToolTip := MoveFxLandCountMaxToolTip
        Categories := array{MoveFxCategory}
        MinValue := option{0}
        MaxValue := option{16}
    LandPuffCountMax<public>:int = 8
    @editable_number(float):
        ToolTip := MoveFxLandSpeedToolTip
        Categories := array{MoveFxCategory}
        MinValue := option{0.0}
        MaxValue := option{5000.0}
    LandPuffSpeedCmPerSecond<public>:float = 420.0

    # Dash wind streaks: count, lifetime, thickness, length, distance from the body, and the interval for adding more while dashing
    @editable_number(int):
        ToolTip := MoveFxDashCountToolTip
        Categories := array{MoveFxCategory}
        MinValue := option{0}
        MaxValue := option{8}
    DashStreakCount<public>:int = 3
    @editable_number(float):
        ToolTip := MoveFxDashSecondsToolTip
        Categories := array{MoveFxCategory}
        MinValue := option{0.05}
        MaxValue := option{3.0}
    DashStreakSeconds<public>:float = 0.3
    @editable_number(float):
        ToolTip := MoveFxDashThicknessToolTip
        Categories := array{MoveFxCategory}
        MinValue := option{0.2}
        MaxValue := option{50.0}
    DashStreakThicknessCm<public>:float = 3.0
    @editable_number(float):
        ToolTip := MoveFxDashLengthToolTip
        Categories := array{MoveFxCategory}
        MinValue := option{10.0}
        MaxValue := option{2000.0}
    DashStreakMaxLengthCm<public>:float = 260.0
    @editable_number(float):
        ToolTip := MoveFxDashSpreadToolTip
        Categories := array{MoveFxCategory}
        MinValue := option{0.0}
        MaxValue := option{500.0}
    DashStreakSpreadCm<public>:float = 62.0
    @editable_number(float):
        ToolTip := MoveFxDashTrailToolTip
        Categories := array{MoveFxCategory}
        MinValue := option{0.0}
        MaxValue := option{1.0}
    DashTrailIntervalSeconds<public>:float = 0.06

    # Running particles: every how many cm, and the slowest speed that emits them
    @editable_number(float):
        ToolTip := MoveFxRunStrideToolTip
        Categories := array{MoveFxCategory}
        MinValue := option{0.0}
        MaxValue := option{5000.0}
    RunDustStrideCm<public>:float = 180.0
    @editable_number(float):
        ToolTip := MoveFxRunMinSpeedToolTip
        Categories := array{MoveFxCategory}
        MinValue := option{0.0}
        MaxValue := option{10000.0}
    RunDustMinSpeedCmPerSecond<public>:float = 420.0

    # Roughly the body's radius (cm). Particles at the feet start this far out from the feet
    FootRadiusCm<private>:float = 22.0
    # Distance to shift the center of the wall kick ring from the middle of the body toward the wall (cm)
    WallOffsetCm<private>:float = 48.0
    # If the body moves more than this in one frame (teleport / respawn), streaks attached to the body are released
    TeleportCm<private>:float = 600.0

    var<private> Motor:?character_motor_component = false
    var<private> Dash:?character_dash_component = false
    var<private> Particles:[]avatar_move_fx_particle = array{}
    var<private> ActiveCount:int = 0
    var<private> Subscriptions:[]cancelable = array{}
    var<private> LastFeet:?vector3 = false
    var<private> RunDistanceCm:float = 0.0
    var<private> NextTrailSeconds:float = 0.0

    OnSimulate<override>()<suspends>:void =
        var Made:[]avatar_move_fx_particle = array{}
        for (Child : Entity.GetEntities()):
            set Made += array{avatar_move_fx_particle{Entity := Child}}
        for (Particle : Made):
            Particle.Show(false)
        set Particles = Made
        # Once the body's parts are all there and the prefab's children are in the scene (same as avatar_core_color_component). Subscribing also comes after the Library parts
        Sleep(0.0)
        for (Particle : Particles):
            Particle.SetupMaterial()
        if (Found := Entity.FindCharacterMotorAbove[]):
            set Motor = option{Found}
            if (FoundDash := Found.Entity.GetComponent[character_dash_component]):
                set Dash = option{FoundDash}
            set Subscriptions += array{Found.ActionEvent.Subscribe(OnAction), Found.LandedEvent.Subscribe(OnLanded), Found.PostMoveEvent.Subscribe(OnPostMove)}
        else:
            Print("[avatar_move_fx_component] character_motor_component not found among the ancestors (no particles will be emitted)")
        if (Particles.Length = 0):
            Print("[avatar_move_fx_component] No child entities (add SM_Box entities as children to use as particles)")

    OnEndSimulation<override>():void =
        for (Subscription : Subscriptions):
            Subscription.Cancel()
        set Subscriptions = array{}
        (super:)OnEndSimulation()

    # ---- The pool, as avatar_spawn_fx_component (same entity) uses it ----
    # The body, once the pool can be used (the body was found and there is at least one box). Fails before that
    FindPoolBody<internal>()<decides><transacts>:character_motor_component =
        Particles.Length > 0
        Motor?

    # Number of boxes in the pool
    GetPoolSize<internal>()<transacts>:int =
        Particles.Length

    # ---- Events ----
    OnAction<private>(Action:character_action):void =
        if (Found := Motor?):
            Body := Found.Entity.GetGlobalTransform()
            Feet := Body.Translation
            Velocity := Found.GetVelocity()
            if (Action = character_action.Jumped):
                SpawnGroundPuffs(Feet, Velocity)
            else if (Action = character_action.AirJumped):
                SpawnAirRing(Feet)
            else if (Action = character_action.WallKicked):
                # The horizontal velocity right after the kick points away from the wall (the jump component's WallKick sets the velocity before notifying)
                Away := FlatDirection(Velocity, ?Fallback := FlatDirection(-Body.Rotation.GetForwardAxis(), ?Fallback := vector3{Forward := 1.0}), ?MinLength := 1.0)
                SpawnWallRing(Feet, Away)
            else if (Action = character_action.Dashed):
                # The dash component sets the velocity to the dash direction before notifying
                Direction := FlatDirection(Velocity, ?Fallback := FlatDirection(Body.Rotation.GetForwardAxis(), ?Fallback := vector3{Forward := 1.0}), ?MinLength := 1.0)
                SpawnDashStreaks(Feet, Direction)

    OnLanded<private>(SpeedCmPerSecond:float):void =
        if (Found := Motor?, SpeedCmPerSecond >= LandMinSpeedCmPerSecond):
            Range := Max(LandFullSpeedCmPerSecond - LandMinSpeedCmPerSecond, 1.0)
            Strength := Clamp((SpeedCmPerSecond - LandMinSpeedCmPerSecond) / Range, 0.0, 1.0)
            SpawnLandRing(Found.Entity.GetGlobalTransform().Translation, Strength)

    # ---- Every frame (after the body has finished moving) ----
    OnPostMove<private>(DeltaTime:float):void =
        if (Found := Motor?):
            Now := GetSimulationElapsedTime()
            Feet := Found.Entity.GetGlobalTransform().Translation
            if (PreviousFeet := LastFeet?, Distance(Feet, PreviousFeet) > TeleportCm):
                ReleaseStreaks()
            set LastFeet = option{Feet}
            Velocity := Found.GetVelocity()
            UpdateRunDust(Found, Feet, Velocity, DeltaTime)
            UpdateDashTrail(Feet, Velocity, Now)
            if (ActiveCount > 0):
                for (Particle : Particles, Particle.Active?):
                    UpdateParticle(Particle, Now, Feet)

    # While running, one small particle behind the feet every RunDustStrideCm travelled
    UpdateRunDust<private>(Found:character_motor_component, Feet:vector3, Velocity:vector3, DeltaTime:float):void =
        Speed := Sqrt(Velocity.Forward * Velocity.Forward + Velocity.Left * Velocity.Left)
        if (RunDustStrideCm <= 0.0 or Speed < RunDustMinSpeedCmPerSecond or not Found.IsGrounded[]):
            set RunDistanceCm = 0.0
            return
        set RunDistanceCm += Speed * Max(DeltaTime, 0.0)
        if (RunDistanceCm < RunDustStrideCm):
            return
        set RunDistanceCm = 0.0
        Back := vector3{Forward := -Velocity.Forward / Speed, Left := -Velocity.Left / Speed}
        Side := AvatarFxSide(Back) * GetRandomFloat(-12.0, 12.0)
        Origin := Feet + Back * FootRadiusCm + Side + vector3{Up := PuffSizeCm * 0.4}
        Kick := Back * (Speed * 0.12) + vector3{Up := GetRandomFloat(50.0, 110.0)}
        SpawnPuff(Origin, Kick, 6.0, PuffSizeCm * 0.6, PuffSeconds * 0.85, DustLook())

    # While dashing, adds one thin streak every DashTrailIntervalSeconds
    UpdateDashTrail<private>(Feet:vector3, Velocity:vector3, Now:float):void =
        if (DashTrailIntervalSeconds > 0.0, Found := Dash?, Found.IsDashing[], Now >= NextTrailSeconds):
            set NextTrailSeconds = Now + DashTrailIntervalSeconds
            Direction := FlatDirection(Velocity, ?Fallback := vector3{Forward := 1.0}, ?MinLength := 1.0)
            Angle := GetRandomFloat(0.0, 2.0 * PiFloat)
            Radius := DashStreakSpreadCm * GetRandomFloat(0.75, 1.15)
            SpawnStreak(Feet, Direction, Angle, Radius, DashStreakThicknessCm * 0.6, DashStreakMaxLengthCm * 0.6, DashStreakSeconds * 0.7, 0.05)

    # ---- Emitting particles ----
    # Jump from the ground: bursts from the feet along the ground (biased slightly opposite to the direction of travel)
    SpawnGroundPuffs<private>(Feet:vector3, Velocity:vector3):void =
        Count := JumpPuffCount
        if (Count <= 0):
            return
        Phase := GetRandomFloat(0.0, 2.0 * PiFloat)
        Push := vector3{Forward := -Velocity.Forward * 0.12, Left := -Velocity.Left * 0.12}
        for (Index := 0..Count - 1):
            Angle := Phase + 2.0 * PiFloat * (Index * 1.0) / (Count * 1.0) + GetRandomFloat(-0.3, 0.3)
            Out := vector3{Forward := Cos(Angle), Left := Sin(Angle)}
            Origin := Feet + Out * FootRadiusCm + vector3{Up := PuffSizeCm * 0.5}
            Speed := JumpPuffSpeedCmPerSecond * GetRandomFloat(0.75, 1.1)
            SpawnPuff(Origin, Out * Speed + Push + vector3{Up := GetRandomFloat(20.0, 70.0)}, 10.0, PuffSizeCm * GetRandomFloat(0.8, 1.1), PuffSeconds, DustLook())

    # Air jump: a horizontal ring at the feet, spreading slightly downward (also the small burst that ends the spawn effect)
    SpawnAirRing<internal>(Feet:vector3):void =
        Count := AirJumpPuffCount
        if (Count <= 0):
            return
        Phase := GetRandomFloat(0.0, 2.0 * PiFloat)
        for (Index := 0..Count - 1):
            Angle := Phase + 2.0 * PiFloat * (Index * 1.0) / (Count * 1.0)
            Out := vector3{Forward := Cos(Angle), Left := Sin(Angle)}
            Origin := Feet + Out * (FootRadiusCm * 0.8) - vector3{Up := 4.0}
            SpawnPuff(Origin, Out * JumpPuffSpeedCmPerSecond + vector3{Up := -JumpPuffSpeedCmPerSecond * 0.35}, 0.0, PuffSizeCm * 0.85, PuffSeconds, DustLook())

    # Wall kick: a vertical ring along the kicked wall (WallOffsetCm from the middle of the body, opposite to Away), spreading along the wall (and slightly away from it)
    SpawnWallRing<private>(Feet:vector3, Away:vector3):void =
        Count := WallKickPuffCount
        if (Count <= 0):
            return
        Center := Feet + vector3{Up := CenterUpCm} - Away * WallOffsetCm
        Side := AvatarFxSide(Away)
        Up := vector3{Up := 1.0}
        Phase := GetRandomFloat(0.0, 2.0 * PiFloat)
        for (Index := 0..Count - 1):
            Angle := Phase + 2.0 * PiFloat * (Index * 1.0) / (Count * 1.0)
            Out := Side * Cos(Angle) + Up * Sin(Angle)
            Origin := Center + Out * 12.0
            SpawnPuff(Origin, Out * JumpPuffSpeedCmPerSecond + Away * (JumpPuffSpeedCmPerSecond * 0.3), 0.0, PuffSizeCm * 0.9, PuffSeconds, DustLook())

    # Landing: spreads in a ring at the feet. Strength (0 to 1) raises the count, size and speed
    SpawnLandRing<private>(Feet:vector3, Strength:float):void =
        CountFloat := (LandPuffCountMin * 1.0) + ((LandPuffCountMax - LandPuffCountMin) * 1.0) * Strength
        Count := if (Rounded := Round[CountFloat]) then Rounded else LandPuffCountMin
        if (Count <= 0):
            return
        Phase := GetRandomFloat(0.0, 2.0 * PiFloat)
        Size := PuffSizeCm * (0.8 + 0.5 * Strength)
        Speed := LandPuffSpeedCmPerSecond * (0.6 + 0.4 * Strength)
        for (Index := 0..Count - 1):
            Angle := Phase + 2.0 * PiFloat * (Index * 1.0) / (Count * 1.0) + GetRandomFloat(-0.15, 0.15)
            Out := vector3{Forward := Cos(Angle), Left := Sin(Angle)}
            Origin := Feet + Out * FootRadiusCm + vector3{Up := Size * 0.5}
            SpawnPuff(Origin, Out * (Speed * GetRandomFloat(0.85, 1.1)) + vector3{Up := GetRandomFloat(10.0, 40.0)}, 8.0, Size * GetRandomFloat(0.85, 1.1), PuffSeconds * (1.0 + 0.25 * Strength), DustLook())

    # Moment of the dash: DashStreakCount streaks around the body (evenly spaced starting from straight up; e.g. top, lower left, lower right). They follow the body for the duration of the dash
    SpawnDashStreaks<private>(Feet:vector3, Direction:vector3):void =
        Count := DashStreakCount
        if (Count <= 0):
            return
        Follow := if (Found := Dash?) then Found.DurationSeconds else 0.18
        set NextTrailSeconds = GetSimulationElapsedTime() + DashTrailIntervalSeconds
        for (Index := 0..Count - 1):
            Angle := PiFloat * 0.5 + 2.0 * PiFloat * (Index * 1.0) / (Count * 1.0) + GetRandomFloat(-0.25, 0.25)
            Radius := DashStreakSpreadCm * GetRandomFloat(0.9, 1.1)
            SpawnStreak(Feet, Direction, Angle, Radius, DashStreakThicknessCm, DashStreakMaxLengthCm * GetRandomFloat(0.75, 1.0), Max(DashStreakSeconds, Follow + 0.1), Follow)

    # One particle (from world Origin, starting at Velocity and slowing to a stop; rises LiftCm by the end of its life)
    SpawnPuff<private>(Origin:vector3, Velocity:vector3, LiftCm:float, SizeCm:float, LifeSeconds:float, Look:avatar_move_fx_look):void =
        if (Particle := Acquire[]):
            Begin(Particle, avatar_move_fx_kind.Puff, LifeSeconds, Look)
            set Particle.Origin = Origin
            set Particle.Velocity = Velocity
            set Particle.LiftCm = LiftCm
            set Particle.SizeCm = SizeCm
            set Particle.SpinYaw = GetRandomFloat(0.0, 360.0)
            set Particle.SpinRate = GetRandomFloat(-540.0, 540.0)

    # One wind streak: at angle Angle (radians; π/2 is straight up) and distance Radius around the axis of the dash direction Direction; follows the body for FollowSeconds
    SpawnStreak<private>(Feet:vector3, Direction:vector3, Angle:float, Radius:float, ThicknessCm:float, MaxLengthCm:float, LifeSeconds:float, FollowSeconds:float):void =
        if (Particle := Acquire[]):
            Begin(Particle, avatar_move_fx_kind.Streak, LifeSeconds, WindLook())
            Offset := AvatarFxSide(Direction) * (Cos(Angle) * Radius) + vector3{Up := CenterUpCm + Sin(Angle) * Radius}
            set Particle.Direction = Direction
            set Particle.Rotation = MakeShortestRotationBetween(vector3{Forward := 1.0}, Direction)
            set Particle.Offset = Offset
            # So that it has some length from the moment it appears, the back end starts slightly behind the body
            set Particle.Head = Feet + Offset
            set Particle.Tail = Feet + Offset - Direction * (MaxLengthCm * 0.2)
            set Particle.ThicknessCm = ThicknessCm
            set Particle.MaxLengthCm = MaxLengthCm
            set Particle.FollowUntil = Particle.StartSeconds + FollowSeconds
            set Particle.ReleaseT = 1.0

    # A free particle (or the oldest one if none is free). Fails if there are no children
    Acquire<internal>()<decides><transacts>:avatar_move_fx_particle =
        var Picked:?avatar_move_fx_particle = false
        for (Particle : Particles):
            if (Current := Picked?):
                if (Current.Active?, (not Particle.Active? or Particle.StartSeconds < Current.StartSeconds)):
                    set Picked = option{Particle}
            else:
                set Picked = option{Particle}
        Picked?

    # Starts Particle as Kind with Look for LifeSeconds, from now (the caller then fills in the values its kind uses)
    Begin<internal>(Particle:avatar_move_fx_particle, Kind:avatar_move_fx_kind, LifeSeconds:float, Look:avatar_move_fx_look):void =
        if (not Particle.Active?):
            set ActiveCount += 1
        set Particle.Active = true
        set Particle.Kind = Kind
        set Particle.StartSeconds = GetSimulationElapsedTime()
        set Particle.LifeSeconds = Max(LifeSeconds, 0.02)
        set Particle.Look = Look
        Particle.ApplyLook()
        # It is placed in this frame's PostMoveEvent (after the body has finished moving). Hidden until then (a reused particle is hidden once too)
        Particle.Show(false)

    Finish<private>(Particle:avatar_move_fx_particle):void =
        if (Particle.Active?):
            set Particle.Active = false
            set ActiveCount -= 1
        Particle.Show(false)

    # Releases the streaks attached to the body (when the body jumps away by teleport / respawn)
    ReleaseStreaks<private>():void =
        for (Particle : Particles, Particle.Active?, Particle.Kind = avatar_move_fx_kind.Streak):
            set Particle.FollowUntil = 0.0

    UpdateParticle<private>(Particle:avatar_move_fx_particle, Now:float, Feet:vector3):void =
        T := (Now - Particle.StartSeconds) / Particle.LifeSeconds
        if (T >= 1.0):
            Finish(Particle)
        else if (T < 0.0):
            # Before it appears (staggered start)
            Particle.Show(false)
        else if (Particle.Kind = avatar_move_fx_kind.Gather):
            PlaceGather(Particle, T)
        else if (Particle.Kind = avatar_move_fx_kind.Scatter):
            PlaceScatter(Particle, T)
        else if (Particle.Kind = avatar_move_fx_kind.Puff):
            PlacePuff(Particle, Max(T, 0.0))
        else:
            PlaceStreak(Particle, Max(T, 0.0), Now, Feet)

    # Puff: decelerates from the initial speed to 0 at the end (distance = speed × life × (1 − (1 − t)²) / 2). Swells as it appears, then gradually shrinks and fades
    PlacePuff<private>(Particle:avatar_move_fx_particle, T:float):void =
        Rest := 1.0 - T
        Travel := Particle.LifeSeconds * (1.0 - Rest * Rest) * 0.5
        Center := Particle.Origin + Particle.Velocity * Travel + vector3{Up := Particle.LiftCm * T}
        Size := Particle.SizeCm * Min(T / 0.12, 1.0) * Rest
        Rotation := MakeRotationFromYawPitchRollDegrees(Particle.SpinYaw + Particle.SpinRate * T * Particle.LifeSeconds, 35.0, 20.0)
        Particle.Place(Center, Rotation, vector3{Forward := Size, Left := Size, Up := Size})
        Particle.Fade(Particle.Look.Opacity * Rest)

    # Wind streak: while following, the front end tracks the body (+ offset) and stretches along the dash direction (beyond MaxLengthCm the back end is pulled along too).
    #   After release, the back end closes in on the front end over the remaining life (accelerating with the square) and the thickness thins along the lifetime
    PlaceStreak<private>(Particle:avatar_move_fx_particle, T:float, Now:float, Feet:vector3):void =
        Direction := Particle.Direction
        if (Now < Particle.FollowUntil):
            Ahead := DotProduct(Feet + Particle.Offset - Particle.Tail, Direction)
            if (Ahead > 0.0):
                set Particle.Head = Particle.Tail + Direction * Ahead
            if (Ahead > Particle.MaxLengthCm):
                set Particle.Tail = Particle.Head - Direction * Particle.MaxLengthCm
        else if (Particle.ReleaseT > T):
            set Particle.ReleaseT = T
        FullCm := Max(DotProduct(Particle.Head - Particle.Tail, Direction), 1.0)
        var Back:float = 0.0
        if (Particle.ReleaseT < 1.0):
            Shrink := Clamp((T - Particle.ReleaseT) / Max(1.0 - Particle.ReleaseT, 0.01), 0.0, 1.0)
            set Back = FullCm * Shrink * Shrink * 0.85
        VisibleCm := Max(FullCm - Back, 1.0)
        Center := Particle.Tail + Direction * (Back + VisibleCm * 0.5)
        Rest := 1.0 - T
        Thickness := Particle.ThicknessCm * Min(T / 0.08, 1.0) * (0.25 + 0.75 * Rest)
        Particle.Place(Center, Particle.Rotation, vector3{Forward := VisibleCm, Left := Thickness, Up := Thickness})
        Particle.Fade(Particle.Look.Opacity * Rest)

    # Gathering box: its Offset from the core (Origin) shrinks to 0 faster and faster while swirling (the particle's SwirlDegrees). Swells as it appears and shrinks a little near the core
    PlaceGather<private>(Particle:avatar_move_fx_particle, T:float):void =
        Eased := T * T
        Left := 1.0 - Eased
        Angle := Particle.SwirlDegrees * PiFloat / 180.0 * Eased
        Cosine := Cos(Angle)
        Sine := Sin(Angle)
        Offset := Particle.Offset
        Turned := vector3{Forward := Offset.Forward * Cosine - Offset.Left * Sine, Left := Offset.Forward * Sine + Offset.Left * Cosine, Up := Offset.Up}
        Center := Particle.Origin + Turned * Left
        Size := Particle.SizeCm * Min(T / 0.15, 1.0) * (0.45 + 0.55 * Left)
        Rotation := MakeRotationFromYawPitchRollDegrees(Particle.SpinYaw + Particle.SpinRate * T * Particle.LifeSeconds, 35.0, 20.0)
        Particle.Place(Center, Rotation, vector3{Forward := Size, Left := Size, Up := Size})
        Particle.Fade(Particle.Look.Opacity * Min(T / 0.2, 1.0))

    # Scattered box: a quadratic Bezier from the body's core (Origin) through the outward burst point (Origin + Offset), over a hump (the particle's ArcCm), to the respawn point (Head). Gets small as it arrives
    PlaceScatter<private>(Particle:avatar_move_fx_particle, T:float):void =
        # Fast outward at first, then toward the destination (ease-out T)
        U := 1.0 - (1.0 - T) * (1.0 - T)
        Burst := Particle.Origin + Particle.Offset
        Peak := (Burst + Particle.Head) * 0.5 + vector3{Up := Particle.ArcCm}
        # Split into the burst section (the first 25%) and the flight section (the rest)
        Center := if (U < 0.25):
            Particle.Origin + Particle.Offset * (U / 0.25)
        else:
            V := (U - 0.25) / 0.75
            A := 1.0 - V
            Burst * (A * A) + Peak * (2.0 * A * V) + Particle.Head * (V * V)
        Size := Particle.SizeCm * (0.35 + 0.65 * (1.0 - T))
        Rotation := MakeRotationFromYawPitchRollDegrees(Particle.SpinYaw + Particle.SpinRate * T * Particle.LifeSeconds, 35.0, 20.0)
        Particle.Place(Center, Rotation, vector3{Forward := Size, Left := Size, Up := Size})
        Particle.Fade(Particle.Look.Opacity * (1.0 - T * T))

    DustLook<private>():avatar_move_fx_look =
        avatar_move_fx_look{Color := DustColor, Intensity := DustIntensity, Opacity := DustOpacity}

    WindLook<private>():avatar_move_fx_look =
        avatar_move_fx_look{Color := WindColor, Intensity := WindIntensity, Opacity := WindOpacity}
