using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { /Verse.org/Colors }
using { /Verse.org/Random }
using { Library.SceneGraphSystem }
using { CoreSystem }
using { ResultSystem.TooltipKit }

# Motions of the result screen's display cube
result_motion<public> := enum:
    # Slowly tumbles in place while falling (streaks flow upward around it; footing is hidden)
    Fall
    # Hops happily (squash, stretch, lean left / right, turn a little, flash on landing)
    Hop
    # Looks at the toy beside it (a small gimmick prop), approaches, gives it a poke, jumps back in surprise and tilts its head (the toy hops and wobbles)
    Curious

# Motion name (for logs and for choosing a motion by name)
ResultMotionName<public>(Motion:result_motion)<computes>:string =
    case (Motion):
        result_motion.Fall => "fall"
        result_motion.Hop => "hop"
        result_motion.Curious => "curious"

# All motions
ResultMotions<public>()<computes>:[]result_motion = array{result_motion.Fall, result_motion.Hop, result_motion.Curious}

# Motion from its name ("fall" / "hop" / "curious"). Fails for an unknown name
ResultMotionFromName<public>(Name:string)<decides><transacts>:result_motion =
    Found := for (Motion : ResultMotions(), ResultMotionName(Motion) = Name):
        Motion
    Found[0]

# One frame of the display cube's pose: offset from the stand position (feet) to the core's center (stage root frame, cm), rotation (root frame), scale multiplier and shell flash strength (0-1)
result_pose<internal> := struct<computes>:
    Offset<public>:vector3
    Rotation<public>:rotation
    Scale<public>:vector3
    Flash<public>:float

# What it does: shows the result "set". Each time it randomly picks a backdrop (space, sea, ...) x a display cube motion (fall, hop, poke), never repeating exactly the previous set
#   Backdrop: parts grouped by the Group of descendant result_prop_component (meshes shown / hidden; bob and spin). Only the chosen set is shown. Footing (GroundOnly) is hidden only for the fall motion
#   Display cube: a copy of the character's look (110 cm shell and 28 cm core). The real body is not shown (result_stage_component.GetBodyPosition puts it behind the camera)
#     Every frame (Sleep(0.0)) the motion's pose is computed and applied (the entity sits directly under the root, so SetLocalTransform). The core color cycles through ResultCubeCoreColors and flashes on landing / poking
#   Poke: picks one toy from Group "toy", shows it, and approaches and pokes it (direction is from the stand position to the toy). Fall: moves the child boxes of Group "streaks" as streaks
#   Several viewers at once: there is only one stage, so the set being shown is reused (later viewers see the same set; it stops when the last one finishes)
#   For testing: ForceNext fixes the next set (cleared after one use)
# Placement: the result stage root (Result; same entity as result_stage_component). Children: the display cube (shell and core under Result_Cube), backdrops, toys and the streak container (all part of the stage prefab)
#   Set CubeShell / CubeCore to the shell / core mesh_component. The shell's parent (Result_Cube) is what moves, so make shell and core children of the same parent, directly under the root
# When: result_stage_component calls Begin directly on BeginResult (viewers 0 -> 1) and End on EndResult (last viewer)
# Requires / notes: backdrop shapes and colors are built into the prefab (colors are materials); motion amounts, colors and durations are in ResultTheme.verse
#   Unverified: the direction of lean / rotation (computed in the stage root frame; if reversed, flip the sign of the angles in ResultTheme). Whether mesh Enable / Disable also hides descendants (descendant meshes are toggled one by one)
result_show_component<public> := class<final_super>(component):

    # Shell mesh of the display cube (the SM_Box of Result_Cube_Shell). Its entity's parent (Result_Cube) is moved. If empty, no display cube is used (the real body stands at the stand position)
    @editable:
        ToolTip := ResultShowCubeShellToolTip
        Categories := array{ResultCategory}
    CubeShell<public>:?mesh_component = false
    # Core mesh of the display cube (the SM_Box of Result_Cube_Core). A child of the same parent as the shell
    @editable:
        ToolTip := ResultShowCubeCoreToolTip
        Categories := array{ResultCategory}
    CubeCore<public>:?mesh_component = false

    # The display cube's own core / shell materials (CoreSystem's core_cube_look; same values as the custom character's look)
    Look<private>:core_cube_look = core_cube_look{}
    var<private> Props:[]result_prop_component = array{}
    var<private> Streaks:[]entity = array{}
    var<private> CubePivot:?entity = false
    var<private> CubeBase:?transform = false
    var<private> CubeMeshes:[]mesh_component = array{}
    var<private> Running:logic = false
    # A set was picked and put in place ahead of Begin (Prepare)
    var<private> Prepared:logic = false
    # Counter used to stop the old per-frame motion when a new one starts
    var<private> Generation:int = 0
    var<private> StartSeconds:float = 0.0
    # The current set (backdrop name, motion, toy) and the previous set's name ("backdrop/motion")
    var<private> Background:string = ""
    var<private> Motion:result_motion = result_motion.Hop
    var<private> Toy:?result_prop_component = false
    var<private> LastCombo:string = ""
    # The next set (ForceNext; empty / false means random)
    var<private> ForcedBackground:string = ""
    var<private> ForcedMotion:?result_motion = false
    var<private> ForcedToy:string = ""
    # The display cube's current offset (from the feet at the stand position to the core's center; root frame)
    var<private> CubeOffset:vector3 = vector3{}
    # Start time of the color flash (FlashColor; negative if none yet) and its color
    var<private> ColorFlashStart:float = -1.0
    var<private> ColorFlash:color = color{R := 1.0, G := 1.0, B := 0.0}

    # Collect once the child entities are in the scene, then hide everything
    OnSimulate<override>()<suspends>:void =
        Sleep(0.0)
        Collect()
        if (not Running?):
            HideAll()

    OnEndSimulation<override>():void =
        End()
        set Generation += 1
        (super:)OnEndSimulation()

    # Succeeds if there is a display cube (i.e. whether to hide the real body)
    HasCube<public>()<decides><transacts>:void =
        CubeShell?

    # Succeeds while showing
    IsRunning<public>()<decides><transacts>:void =
        Running?

    # The display cube's current offset (from the feet at the stand position to the core's center; stage root frame, cm). Fails if not showing
    GetCubeOffset<public>()<decides><transacts>:vector3 =
        Running?
        CubePivot?
        CubeOffset

    # The current (last shown) set: (backdrop name, motion name, toy name (poke motion only; otherwise empty))
    GetCurrent<public>()<transacts>:tuple(string, string, string) =
        ToyName := if (Motion = result_motion.Curious, Picked := Toy?) then Picked.Id else ""
        (Background, ResultMotionName(Motion), ToyName)

    # The forced next set (empty means random)
    GetForced<public>()<transacts>:tuple(string, string, string) =
        MotionName := if (Wanted := ForcedMotion?) then ResultMotionName(Wanted) else ""
        (ForcedBackground, MotionName, ForcedToy)

    # Selectable backdrop names (from the Group of the parts on the stage, in the order found)
    GetBackgrounds<public>()<transacts>:[]string =
        var Names:[]string = array{}
        for (Prop : Props, Prop.Group <> "", Prop.Group <> ResultToyGroup(), Prop.Group <> ResultStreakGroup(), not Names.Find[Prop.Group]):
            set Names += array{Prop.Group}
        Names

    # Selectable toy names
    GetToyIds<public>()<transacts>:[]string =
        for (Prop : GetToys()):
            Prop.Id

    # Fix the set to show next (for testing / capture; cleared after one use). Empty names stay random. Setting only a toy makes the motion "curious"
    #   Returns an empty string if everything was accepted; for an unknown name it does nothing and returns the reason
    ForceNext<public>(BackgroundName:string, MotionName:string, ToyName:string):string =
        Collect()
        if (BackgroundName <> "", not GetBackgrounds().Find[BackgroundName]):
            return "unknown background: {BackgroundName}"
        var Wanted:?result_motion = false
        if (MotionName <> ""):
            if (Found := ResultMotionFromName[MotionName]):
                set Wanted = option{Found}
            else:
                return "unknown motion: {MotionName} (fall / hop / curious)"
        if (ToyName <> "", not GetToyIds().Find[ToyName]):
            return "unknown toy: {ToyName}"
        if (ToyName <> "", not Wanted?):
            set Wanted = option{result_motion.Curious}
        set ForcedBackground = BackgroundName
        set ForcedMotion = Wanted
        set ForcedToy = ToyName
        ""

    # Start showing (pick a set, show the chosen parts and the display cube, animate every frame). Does nothing if already showing (later viewers see the same set)
    Begin<public>():void =
        if (Running?):
            return
        Prepare()
        set Prepared = false
        set Running = true
        set Generation += 1
        set StartSeconds = GetSimulationElapsedTime()
        ShowParts()
        Apply(0.0)
        Current := GetCurrent()
        GameLog("result set: {Current(0)} / {Current(1)} / toy={Current(2)}")
        spawn{Run(Generation)}

    # Picks the next set and shows its parts ahead of time, without starting the motion. Call it a moment before Begin (while the screen is
    #   still covered): the parts are in place a moment early (hiding and showing is done with transforms, which is immediate; see result_prop_component.SetShown).
    #   Begin then keeps this set. Does nothing while showing or when already prepared
    Prepare<public>():void =
        if (Running? or Prepared?):
            return
        Collect()
        # The base positions for bob / spin are remembered on first show (right after start the prefab children's positions are sometimes not set yet,
        #   so the remembered position became the origin and clouds / planets gathered at the center of the stage)
        for (Prop : Props):
            Prop.Remember()
        Pick()
        set Prepared = true
        ShowParts()
        Apply(0.0)

    # Stop showing (hide the parts and return moved parts to their original positions). Does nothing if not showing
    End<public>():void =
        if (not Running?):
            return
        set Running = false
        set Generation += 1
        for (Prop : Props):
            Prop.Reset()
        HideAll()

    Run<private>(MyGeneration:int)<suspends>:void =
        loop:
            Sleep(0.0)
            if (MyGeneration <> Generation or not Running?):
                break
            Apply(GetSimulationElapsedTime() - StartSeconds)

    # Collect descendant parts and the display cube (anything not found is looked up again on the next call)
    Collect<private>():void =
        if (Props.Length = 0):
            set Props = for (Prop : Entity.FindDescendantComponents(result_prop_component)):
                Prop
            for (Prop : Props, Prop.Group = ResultStreakGroup()):
                set Streaks = Prop.Entity.GetEntities()
        if (not CubePivot?, Mesh := CubeShell?, Pivot := Mesh.Entity.GetParent[], Pivot <> Entity):
            set CubePivot = option{Pivot}
            set CubeBase = option{Pivot.GetLocalTransform()}
            set CubeMeshes = ResultMeshesUnder(Pivot)
            # The cube's meshes are turned on once, here, and never off again
            for (CubeMesh : CubeMeshes):
                CubeMesh.Enable()
                set CubeMesh.Collidable = false
            # Materials of its own for the shell and core (only for SM_Box meshes; otherwise the materials set in the prefab stay)
            if (Core := CubeCore?):
                Look.SetupCore(Core)
            Look.SetupShell(Mesh)

    GetToys<private>()<transacts>:[]result_prop_component =
        for (Prop : Props, Prop.Group = ResultToyGroup()):
            Prop

    # Pick a set. If one is forced (ForceNext), pick among those matching it; otherwise pick randomly, excluding the previous set
    Pick<private>():void =
        Backgrounds := GetBackgrounds()
        Names := if (Backgrounds.Length > 0) then Backgrounds else array{""}
        Toys := GetToys()
        Motions := for (Each : ResultMotions(), Each <> result_motion.Curious or Toys.Length > 0):
            Each
        All := for (Name : Names, Each : Motions):
            (Name, Each)
        Forced := for (Combo : All, (ForcedBackground = "" or Combo(0) = ForcedBackground), (not ForcedMotion? or ForcedMotion? = Combo(1))):
            Combo
        HasForce := logic{ForcedBackground <> "" or ForcedMotion?}
        Pool := if (Forced.Length > 0) then Forced else All
        # Never repeat exactly the previous set (unless forced)
        Fresh := for (Combo : Pool, ResultComboName(Combo) <> LastCombo):
            Combo
        Candidates := if (not HasForce?, Fresh.Length > 0) then Fresh else Pool
        if (Chosen := Candidates[GetRandomInt(0, Candidates.Length - 1)]):
            set Background = Chosen(0)
            set Motion = Chosen(1)
            set LastCombo = ResultComboName(Chosen)
        Wanted := for (Each : Toys, Each.Id = ForcedToy):
            Each
        set Toy = if (Picked := Wanted[0]) then option{Picked} else if (Picked := Toys[GetRandomInt(0, Toys.Length - 1)]) then option{Picked} else false
        set ForcedBackground = ""
        set ForcedMotion = false
        set ForcedToy = ""

    # Show the chosen set's parts and the display cube, hide the rest
    ShowParts<private>():void =
        for (Prop : Props):
            Prop.SetShown(ShouldShow(Prop))

    # Hides every part of every set and the display cube by shrinking them (see result_prop_component.SetShown): meshes are never
    #   turned off, since a mesh turned back on appears late
    HideAll<private>():void =
        for (Prop : Props):
            Prop.SetShown(false)
        if (Pivot := CubePivot?, Base := CubeBase?):
            Tiny := ResultHiddenScale()
            Pivot.SetLocalTransform(transform{Translation := Base.Translation, Rotation := Base.Rotation, Scale := vector3{Forward := Tiny, Left := Tiny, Up := Tiny}})

    # true if Prop is shown in the current set
    ShouldShow<private>(Prop:result_prop_component)<transacts>:logic =
        if (Prop.Group = ResultToyGroup()):
            logic{Motion = result_motion.Curious, Picked := Toy?, Picked = Prop}
        else if (Prop.Group = ResultStreakGroup()):
            logic{Motion = result_motion.Fall}
        else if (Prop.Group = Background, (Motion <> result_motion.Fall or not Prop.GroundOnly?)):
            true
        else:
            false

    # Apply the pose for T seconds after showing started
    Apply<private>(T:float):void =
        Pose := case (Motion):
            result_motion.Fall => FallPose(T)
            result_motion.Hop => HopPose(T)
            result_motion.Curious => CuriousPose(T)
        PlaceCube(Pose)
        for (Prop : Props, Prop.Group = Background, not Prop.IsStill[]):
            Prop.Animate(T, ResultNoNudge())
        if (Motion = result_motion.Fall):
            PlaceStreaks(T)
        if (Motion = result_motion.Curious, Picked := Toy?):
            Picked.Animate(T, ToyNudge(T))
        WriteLook(T, Pose.Flash)

    # Stand position (feet; offset from the root)
    GetStandOffset<private>()<transacts>:vector3 =
        if (Stage := Entity.GetComponent[result_stage_component]) then Stage.StandOffsetCm else vector3{}

    PlaceCube<private>(Pose:result_pose):void =
        if (Pivot := CubePivot?):
            set CubeOffset = Pose.Offset
            Pivot.SetLocalTransform(transform{Translation := GetStandOffset() + Pose.Offset, Rotation := Pose.Rotation, Scale := Pose.Scale})

    # Flash the display cube with Color briefly (returns to normal over ResultRecordFlashSeconds; used for a new record)
    FlashColor<public>(Color:color):void =
        set ColorFlashStart = GetSimulationElapsedTime()
        set ColorFlash = Color

    WriteLook<private>(T:float, Flash:float):void =
        CycleCore := ResultCycleColor(ResultCubeCoreColors(), ResultCubeCoreCycleSeconds(), T)
        # Color flash (FlashColor): starts as Color and fades back to the normal color
        Since := GetSimulationElapsedTime() - ColorFlashStart
        Amount := if (ColorFlashStart >= 0.0, Since < ResultRecordFlashSeconds()) then 1.0 - Since / Max(ResultRecordFlashSeconds(), 0.01) else 0.0
        Core := MixColor(CycleCore, ColorFlash, Amount)
        Tint := MixColor(MixColor(ResultCubeShellTint(), Core, ResultCubeShellCoreMix()), ColorFlash, Amount * 0.8)
        Glow := Clamp(Max(Flash, Amount), 0.0, 1.0)
        Look.Write(Core, ResultCubeCoreIntensity() + ResultCubeFlashIntensity() * Glow, ResultCubeCorePulse(), Tint, ResultCubeShellOpacity(), ResultCubeRimIntensity(), Glow)

    # ---- Hop ----
    HopPose<private>(T:float)<transacts>:result_pose =
        Period := Max(ResultHopSeconds(), 0.2)
        Cycle := T / Period
        Count := if (Whole := Floor[Cycle]) then Whole else 0
        U := Cycle - Count * 1.0
        Takeoff := ResultHopTakeoffRatio()
        Land := ResultHopLandRatio()
        Side := if (Mod[Count, 2] = 0) then 1.0 else -1.0
        var Stretch:float = 1.0
        var Height:float = 0.0
        var Air:float = 0.0
        var Glow:float = 0.0
        var Spin:float = ResultHopSpinDegrees() * (Count * 1.0)
        if (U < Takeoff):
            # Squash down
            set Stretch = 1.0 - ResultHopSquash() * Sin(PiFloat * U / Max(Takeoff, 0.01))
        else if (U < Land):
            # In the air (stretches right after takeoff and right before landing)
            A := (U - Takeoff) / Max(Land - Takeoff, 0.01)
            set Air = A
            set Height = ResultHopHeightCm() * 4.0 * A * (1.0 - A)
            set Stretch = 1.0 + ResultHopStretch() * (2.0 * A - 1.0) * (2.0 * A - 1.0)
            set Spin += ResultHopSpinDegrees() * SmoothStep(A)
        else:
            # Landing (squashes and flashes)
            V := (U - Land) / Max(1.0 - Land, 0.01)
            set Stretch = 1.0 - ResultHopLandSquash() * Sin(PiFloat * V)
            set Spin += ResultHopSpinDegrees()
            set Glow = ResultHopLandFlash() * (1.0 - V)
        Lean := ResultHopLeanDegrees() * Sin(PiFloat * Air) * Side
        Sway := ResultHopSwayCm() * Sin(PiFloat * Air) * Side
        Sideways := vector3{Left := 1.0}
        result_pose:
            Offset := vector3{Left := Sway, Up := ResultGroundCenter(Stretch, Lean) + Height}
            Rotation := MakeRotationDegrees(vector3{Up := 1.0}, Spin) * ResultLean(Sideways, Lean)
            Scale := ResultSquash(Stretch)
            Flash := Glow

    # ---- Fall ----
    FallPose<private>(T:float)<transacts>:result_pose =
        Yaw := MakeRotationDegrees(vector3{Up := 1.0}, ResultFallYawDegreesPerSecond() * T)
        Tumble := MakeRotationDegrees(vector3{Left := 1.0}, ResultFallTumbleDegreesPerSecond() * T)
        Roll := MakeRotationDegrees(vector3{Forward := 1.0}, ResultFallRollDegrees() * Sin(T * 0.9))
        Wobble := ResultFallWobbleCm()
        result_pose:
            Offset := vector3{Forward := Wobble * 0.5 * Sin(T * 0.7), Left := Wobble * Sin(T * 1.3), Up := ResultCubeHalfCm() + ResultFallLiftCm() + Wobble * 0.6 * Sin(T * 2.1)}
            Rotation := Yaw * Tumble * Roll
            Scale := vector3{Forward := 1.0, Left := 1.0, Up := 1.0}
            Flash := 0.0

    # Move the streaks (child boxes of Group "streaks") upward at fixed positions around the cube (each box has its origin at the bottom center and is 100 cm tall)
    #   Each streak's position, speed and length come from its index (same layout every time). They shorten near the ends of the range so popping in / out is not noticeable
    PlaceStreaks<private>(T:float):void =
        Count := Max(Streaks.Length, 1) * 1.0
        Range := Max(ResultFallStreakRangeCm(), 100.0)
        Thick := ResultFallStreakThicknessCm() / 100.0
        for (Index -> Streak : Streaks):
            Seed := Index * 7.0
            Angle := 2.0 * PiFloat * (Index * 1.0 + ResultHash(Seed + 1.0) * 0.6) / Count
            Radius := Lerp(ResultFallStreakRadiusMin(), ResultFallStreakRadiusMax(), ResultHash(Seed + 2.0))
            Speed := Lerp(ResultFallStreakSpeedMin(), ResultFallStreakSpeedMax(), ResultHash(Seed + 3.0))
            Long := Lerp(ResultFallStreakLengthMin(), ResultFallStreakLengthMax(), ResultHash(Seed + 4.0))
            K := ResultFrac(ResultHash(Seed + 5.0) + T * Speed / Range)
            Envelope := Sin(PiFloat * K)
            Position := vector3{Forward := Cos(Angle) * Radius, Left := Sin(Angle) * Radius, Up := K * Range - Range * 0.45 + ResultFallLiftCm()}
            Streak.SetLocalTransform(transform{Translation := Position, Rotation := IdentityRotation(), Scale := vector3{Forward := Thick, Left := Thick, Up := Max(Long * Envelope, 1.0) / 100.0}})

    # ---- Poke ----
    CuriousPose<private>(T:float)<transacts>:result_pose =
        Marks := ResultCuriousMarks()
        A1 := Marks(0)
        A2 := Marks(1)
        A3 := Marks(2)
        A4 := Marks(3)
        A5 := Marks(4)
        Cycle := Marks(5)
        C := ResultFrac(T / Cycle) * Cycle
        Peek := ResultCuriousLeanDegrees()
        Poke := ResultCuriousPokeLeanDegrees()
        var Reach:float = 0.0
        var Lean:float = 0.0
        var Hop:float = 0.0
        var Glow:float = 0.0
        if (C < A1):
            # Look at the toy and lean
            set Lean = Peek * SmoothStep(C / Max(A1, 0.01))
        else if (C < A2):
            # Scurry closer (two small hops)
            K := (C - A1) / Max(A2 - A1, 0.01)
            set Reach = ResultCuriousApproachCm() * SmoothStep(K)
            set Lean = Peek * (1.0 - 0.6 * SmoothStep(K))
            set Hop = ResultCuriousHopCm() * Abs(Sin(2.0 * PiFloat * K))
        else if (C < A3):
            # Give it a poke (lean in)
            K := SmoothStep((C - A2) / Max(A3 - A2, 0.01))
            set Reach = Lerp(ResultCuriousApproachCm(), ResultCuriousPokeCm(), K)
            set Lean = Lerp(Peek * 0.4, Poke, K)
        else if (C < A4):
            # Jump back in surprise (flash)
            K := (C - A3) / Max(A4 - A3, 0.01)
            S := SmoothStep(K)
            set Reach = Lerp(ResultCuriousPokeCm(), ResultCuriousBackCm(), S)
            set Lean = Lerp(Poke, -Peek * 0.7, S)
            set Hop = ResultCuriousSurpriseHopCm() * Sin(PiFloat * K)
            set Glow = ResultCuriousPokeFlash() * (1.0 - K)
        else if (C < A5):
            # Return to the original position while tilting its head
            K := (C - A4) / Max(A5 - A4, 0.01)
            S := SmoothStep(K)
            set Reach = Lerp(ResultCuriousBackCm(), 0.0, S)
            set Lean = (-Peek * 0.7 + ResultCuriousPonderDegrees() * Sin(3.0 * PiFloat * K)) * (1.0 - S)
        Breath := 1.0 + 0.03 * Sin(2.0 * PiFloat * T / 1.3)
        Toward := TowardToy()
        result_pose:
            Offset := Toward * Reach + vector3{Up := ResultGroundCenter(Breath, Lean) + Hop}
            Rotation := ResultLean(Toward, Lean)
            Scale := ResultSquash(Breath)
            Flash := Glow

    # The poked toy: from the moment of the poke it hops, wobbles away from the cube and swells briefly (settling down)
    ToyNudge<private>(T:float)<transacts>:result_nudge =
        Marks := ResultCuriousMarks()
        PokeAt := Marks(2)
        Cycle := Marks(5)
        C := ResultFrac(T / Cycle) * Cycle
        # Seconds since the poke (in a cycle before the poke, counted from the previous cycle's poke; in the first cycle, treated as long ago)
        Since := if (C >= PokeAt) then C - PokeAt else if (T >= Cycle) then C + Cycle - PokeAt else 100.0
        Jump := ResultToyHopCm() * Abs(Sin(PiFloat * Since / 0.3)) * Exp(-4.0 * Since)
        Wobble := ResultToyWobbleDegrees() * Sin(2.0 * PiFloat * 2.6 * Since) * Exp(-3.0 * Since)
        Pop := 1.0 + ResultToyPop() * Exp(-8.0 * Since)
        result_nudge{Offset := vector3{Up := Jump}, Rotation := ResultLean(TowardToy(), Wobble), Scale := vector3{Forward := Pop, Left := Pop, Up := Pop}}

    # Horizontal direction from the stand position to the toy (root frame; without a toy, the root's +Left = screen left)
    TowardToy<private>()<transacts>:vector3 =
        if (Picked := Toy?, Home := Picked.GetBase[]):
            Flat := Home.Translation - GetStandOffset()
            Level := vector3{Forward := Flat.Forward, Left := Flat.Left, Up := 0.0}
            Size := Level.Length()
            if (Size > 1.0) then Level / Size else vector3{Left := 1.0}
        else:
            vector3{Left := 1.0}

# ---- Math helpers ----

# Set name ("backdrop/motion"; remembered so the same set is not repeated)
ResultComboName<internal>(Combo:tuple(string, result_motion))<computes>:string =
    "{Combo(0)}/{ResultMotionName(Combo(1))}"

# End times of the poke motion's phases (look, approach, poke, recoil, ponder) and the length of one cycle
ResultCuriousMarks<internal>()<computes>:tuple(float, float, float, float, float, float) =
    A1 := ResultCuriousLookSeconds()
    A2 := A1 + ResultCuriousApproachSeconds()
    A3 := A2 + ResultCuriousPokeSeconds()
    A4 := A3 + ResultCuriousRecoilSeconds()
    A5 := A4 + ResultCuriousPonderSeconds()
    (A1, A2, A3, A4, A5, Max(A5 + ResultCuriousRestSeconds(), 0.5))

# Fractional part of X (0-1)
ResultFrac<internal>(X:float)<reads>:float =
    if (Whole := Floor[X]) then X - Whole * 1.0 else 0.0

# Variation in 0-1 derived from an index (same value every time)
ResultHash<internal>(X:float)<reads>:float =
    ResultFrac(Sin(X * 12.9898 + 4.1414) * 43758.5453)

# Rotation that leans the top toward Direction (a horizontal unit vector in the root frame) by Degrees
ResultLean<internal>(Direction:vector3, Degrees:float)<reads>:rotation =
    MakeRotationDegrees(CrossProduct(vector3{Up := 1.0}, Direction), Degrees)

# Scale Up by Stretch and shrink / widen the sides to keep the volume
ResultSquash<internal>(Stretch:float)<reads>:vector3 =
    Side := 1.0 / Sqrt(Max(Stretch, 0.1))
    vector3{Forward := Side, Left := Side, Up := Stretch}

# Height of the core's center (cm) for a cube scaled by Stretch vertically and leaned by LeanDegrees, resting on the floor (its lowest corner touches the floor)
ResultGroundCenter<internal>(Stretch:float, LeanDegrees:float)<reads>:float =
    Radians := LeanDegrees * PiFloat / 180.0
    Side := 1.0 / Sqrt(Max(Stretch, 0.1))
    ResultCubeHalfCm() * (Stretch * Abs(Cos(Radians)) + Side * Abs(Sin(Radians)))


# Color at time T when Colors blend smoothly to the next color every Seconds. White if Colors is empty
ResultCycleColor<internal>(Colors:[]color, Seconds:float, T:float)<reads>:color =
    Step := T / Max(Seconds, 0.05)
    if (Whole := Floor[Step], First := Colors[Mod[Whole, Colors.Length]], Second := Colors[Mod[Whole + 1, Colors.Length]]):
        MixColor(First, Second, SmoothStep(Step - Whole * 1.0))
    else:
        color{R := 1.0, G := 1.0, B := 1.0}
