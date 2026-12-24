using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { /Verse.org/Colors }
using { /Verse.org/Random }
using { Package.CharacterSystem }
using { AvatarSystem.TooltipKit }

# What it does: the spawn and defeat effects of the custom character, made of the same small boxes as the movement particles
#   Spawn (PlaySpawnGather; whoever runs the body's flow calls it at run start and on respawn): hides the body's look, and GatherCount small boxes swirl in
#     from scattered positions around it and gather into the core. When all have reached the core, the body is shown and a small burst goes outward
#     (GatherSeconds; does not return until it ends)
#   Defeated (PlayBreakApart; called at the start of a respawn): hides the body's look, and the body breaks into BreakCount small boxes that burst outward
#     and fly in an arc to the respawn point (BreakSeconds. It overlaps the screen cover, so it is only for show. The body stays hidden until the next PlaySpawnGather)
#   The boxes come from the pool of avatar_move_fx_component on the same entity (a free box, or the oldest one), which also moves them every frame.
#     This component only decides when they start, where from and how they look, and hides / shows the body
# Placement: the same entity as avatar_move_fx_component (Char_Fx directly under the body of PF_Character; its children are the particle boxes)
# When: only while one of the two effects plays (nothing runs every frame here)
# From outside: PlaySpawnGather / PlayBreakApart
# Requires: avatar_move_fx_component on the same entity (the pool; without it both effects do nothing and the body stays visible)
avatar_spawn_fx_component<public> := class<final_super>(component):

    # ---- Spawn (gather) ----
    # Number of gathering boxes (up to the number of child entities). Default 16
    @editable_number(int):
        ToolTip := FxGatherCountToolTip
        Categories := array{SpawnFxCategory}
        MinValue := option{0}
        MaxValue := option{64}
    GatherCount<public>:int = 16
    # Seconds until all have reached the core. Default 0.9
    @editable_number(float):
        ToolTip := FxGatherSecondsToolTip
        Categories := array{SpawnFxCategory}
        MinValue := option{0.1}
        MaxValue := option{5.0}
    GatherSeconds<public>:float = 0.9
    # Distance at which the boxes appear (from the core, cm; varies within this range). Default 160 to 320
    @editable_number(float):
        ToolTip := FxGatherRadiusToolTip
        Categories := array{SpawnFxCategory}
        MinValue := option{10.0}
        MaxValue := option{2000.0}
    GatherMinRadiusCm<public>:float = 160.0
    @editable_number(float):
        ToolTip := FxGatherRadiusToolTip
        Categories := array{SpawnFxCategory}
        MinValue := option{10.0}
        MaxValue := option{2000.0}
    GatherMaxRadiusCm<public>:float = 320.0
    # Edge length of a box (cm). Default 12
    @editable_number(float):
        ToolTip := FxGatherSizeToolTip
        Categories := array{SpawnFxCategory}
        MinValue := option{1.0}
        MaxValue := option{200.0}
    GatherSizeCm<public>:float = 12.0
    # Angle swirled while gathering (degrees; how far it turns from where it appeared to the core). Default 220
    @editable_number(float):
        ToolTip := FxGatherSwirlToolTip
        Categories := array{SpawnFxCategory}
        MinValue := option{-1440.0}
        MaxValue := option{1440.0}
    GatherSwirlDegrees<public>:float = 220.0
    # Maximum seconds by which start times are staggered (boxes that start later fly faster so all arrive together). Default 0.3
    @editable_number(float):
        ToolTip := FxGatherStaggerToolTip
        Categories := array{SpawnFxCategory}
        MinValue := option{0.0}
        MaxValue := option{2.0}
    GatherStaggerSeconds<public>:float = 0.3
    # Gathering box color, glow intensity and opacity
    @editable:
        ToolTip := FxGatherColorToolTip
        Categories := array{SpawnFxCategory}
    GatherColor<public>:color = color{R := 0.55, G := 1.0, B := 0.95}
    @editable_number(float):
        ToolTip := FxGatherColorToolTip
        Categories := array{SpawnFxCategory}
        MinValue := option{0.0}
        MaxValue := option{50.0}
    GatherIntensity<public>:float = 5.0
    @editable_number(float):
        ToolTip := FxGatherColorToolTip
        Categories := array{SpawnFxCategory}
        MinValue := option{0.0}
        MaxValue := option{1.0}
    GatherOpacity<public>:float = 0.9

    # ---- Defeated (break apart and fly) ----
    # Number of boxes it breaks into (up to the number of child entities). Default 14
    @editable_number(int):
        ToolTip := FxBreakCountToolTip
        Categories := array{SpawnFxCategory}
        MinValue := option{0}
        MaxValue := option{64}
    BreakCount<public>:int = 14
    # Seconds from breaking apart to reaching the respawn point. Default 0.8
    @editable_number(float):
        ToolTip := FxBreakSecondsToolTip
        Categories := array{SpawnFxCategory}
        MinValue := option{0.1}
        MaxValue := option{5.0}
    BreakSeconds<public>:float = 0.8
    # Distance of the first outward burst (cm). Default 160
    @editable_number(float):
        ToolTip := FxBreakBurstToolTip
        Categories := array{SpawnFxCategory}
        MinValue := option{0.0}
        MaxValue := option{2000.0}
    BreakBurstCm<public>:float = 160.0
    # Height of the arc while flying (cm; a hump added on top of the distance to the respawn point). Default 300
    @editable_number(float):
        ToolTip := FxBreakArcToolTip
        Categories := array{SpawnFxCategory}
        MinValue := option{0.0}
        MaxValue := option{5000.0}
    BreakArcCm<public>:float = 300.0

    # The hidden body look (HideBody / ShowBody)
    var<private> HiddenBody:[]mesh_component = array{}

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        if (not FindPool[]):
            Print("[avatar_spawn_fx_component] No avatar_move_fx_component on the same entity (the spawn and defeat effects will not play)")

    OnEndSimulation<override>():void =
        set HiddenBody = array{}
        (super:)OnEndSimulation()

    # Spawn effect: hides the body's look, gathers GatherCount boxes into the core from scattered positions around it, and when all have arrived shows the body with a small outward burst. Does not return until it ends (GatherSeconds)
    #   DelaySeconds is the time from hiding the body until the boxes start appearing (waits for the screen cover to open). The body is kept still (the caller calls LockInput). Returns without doing anything if the body is not found or there are no boxes
    PlaySpawnGather<public>(DelaySeconds:float)<suspends>:void =
        if (Pool := FindPool[], Found := Pool.FindPoolBody[]):
            HideBody(Found)
            if (DelaySeconds > 0.0):
                Sleep(DelaySeconds)
            Feet := Found.Entity.GetGlobalTransform().Translation
            Center := Feet + vector3{Up := Pool.CenterUpCm}
            Now := GetSimulationElapsedTime()
            Count := Min(GatherCount, Pool.GetPoolSize())
            for (Index := 0..Count - 1):
                Delay := if (Count > 1) then GatherStaggerSeconds * (Index * 1.0) / ((Count - 1) * 1.0) * GetRandomFloat(0.6, 1.0) else 0.0
                SpawnGatherCube(Pool, Center, Now + Delay, Max(GatherSeconds - Delay, 0.1))
            Sleep(GatherSeconds)
            ShowBody()
            # The moment it comes together, a small outward burst (the air jump ring at the height of the middle of the body)
            Pool.SpawnAirRing(Feet + vector3{Up := Pool.CenterUpCm * 0.5})

    # Defeated effect: hides the body's look, and the body breaks into BreakCount boxes that burst outward and fly in an arc to the core height at Target (the feet at the respawn point, world). Returns right away (the boxes take BreakSeconds to fly)
    #   The body stays hidden (shown when the next PlaySpawnGather comes together)
    PlayBreakApart<public>(Target:vector3):void =
        if (Pool := FindPool[], Found := Pool.FindPoolBody[]):
            Center := Found.Entity.GetGlobalTransform().Translation + vector3{Up := Pool.CenterUpCm}
            Goal := Target + vector3{Up := Pool.CenterUpCm}
            HideBody(Found)
            Now := GetSimulationElapsedTime()
            Count := Min(BreakCount, Pool.GetPoolSize())
            for (Index := 0..Count - 1):
                if (Particle := Pool.Acquire[]):
                    Pool.Begin(Particle, avatar_move_fx_kind.Scatter, BreakSeconds * GetRandomFloat(0.85, 1.0), BoxLook())
                    set Particle.StartSeconds = Now
                    Yaw := GetRandomFloat(0.0, 2.0 * PiFloat)
                    Pitch := GetRandomFloat(-0.2, 1.2)
                    Burst := BreakBurstCm * GetRandomFloat(0.5, 1.0)
                    set Particle.Origin = Center
                    set Particle.Offset = vector3{Forward := Cos(Yaw) * Cos(Pitch) * Burst, Left := Sin(Yaw) * Cos(Pitch) * Burst, Up := Sin(Pitch) * Burst}
                    set Particle.Head = Goal
                    set Particle.ArcCm = BreakArcCm
                    set Particle.SizeCm = GatherSizeCm * GetRandomFloat(0.8, 1.3)
                    set Particle.SpinYaw = GetRandomFloat(0.0, 360.0)
                    set Particle.SpinRate = GetRandomFloat(-900.0, 900.0)

    # The pool of boxes (avatar_move_fx_component on the same entity). Fails if missing
    FindPool<private>()<decides><transacts>:avatar_move_fx_component =
        Entity.GetComponent[avatar_move_fx_component]

    # Hides the currently visible parts of the body's look (meshes of the body's descendants, excluding the particle boxes). What was hidden is remembered and shown again together by ShowBody
    HideBody<private>(Found:character_motor_component):void =
        Shown := for:
            Mesh : Found.Entity.FindDescendantComponents(mesh_component)
            not IsParticleBox[Mesh]
            Mesh.IsEnabled[]
        do:
            Mesh
        for (Mesh : Shown):
            Mesh.Disable()
        set HiddenBody += Shown

    # Shows what HideBody hid
    ShowBody<private>():void =
        for (Mesh : HiddenBody):
            Mesh.Enable()
        set HiddenBody = array{}

    # Succeeds if Mesh is a particle box (a child of this entity)
    IsParticleBox<private>(Mesh:mesh_component)<decides><transacts>:void =
        Mesh.Entity.GetParent[] = Entity

    # One gathering box: appears at StartSeconds around the core Center (GatherMinRadiusCm to GatherMaxRadiusCm; a sphere slightly flattened vertically) and reaches the core in LifeSeconds
    SpawnGatherCube<private>(Pool:avatar_move_fx_component, Center:vector3, StartSeconds:float, LifeSeconds:float):void =
        if (Particle := Pool.Acquire[]):
            Pool.Begin(Particle, avatar_move_fx_kind.Gather, LifeSeconds, BoxLook())
            set Particle.StartSeconds = StartSeconds
            Yaw := GetRandomFloat(0.0, 2.0 * PiFloat)
            Pitch := GetRandomFloat(-0.35, 1.1)
            Radius := GetRandomFloat(GatherMinRadiusCm, Max(GatherMinRadiusCm, GatherMaxRadiusCm))
            set Particle.Origin = Center
            set Particle.Offset = vector3{Forward := Cos(Yaw) * Cos(Pitch) * Radius, Left := Sin(Yaw) * Cos(Pitch) * Radius, Up := Sin(Pitch) * Radius * 0.7}
            set Particle.SwirlDegrees = GatherSwirlDegrees
            set Particle.SizeCm = GatherSizeCm * GetRandomFloat(0.7, 1.2)
            set Particle.SpinYaw = GetRandomFloat(0.0, 360.0)
            set Particle.SpinRate = GetRandomFloat(-720.0, 720.0)

    # The look of the gathering and scattering boxes
    BoxLook<private>():avatar_move_fx_look =
        avatar_move_fx_look{Color := GatherColor, Intensity := GatherIntensity, Opacity := GatherOpacity}
