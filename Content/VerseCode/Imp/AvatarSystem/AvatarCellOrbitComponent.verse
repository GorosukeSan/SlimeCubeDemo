using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { Library.SceneGraphSystem }
using { Library.CharacterSystem }
using { Library.CharacterSystem.CellKit }
using { AvatarSystem.TooltipKit }

# What it does: shows the remaining action cells (CellKit of the Library CharacterSystem; the body's character_action_cell_component) as small boxes orbiting the core
#   The child entities (one per cell, each with a mesh) are spaced evenly around the core, as many as there are cells left, and orbit it. When cells are used, the used ones shrink away and the rest re-space evenly. When cells are added or restored, they grow back in
#   Children beyond the capacity (GetCapacity) are not used (kept hidden)
# Placement: Char_Cells under Char_Look in PF_Character (an entity whose children are the cell boxes)
# Requires: character_action_cell_component on the ancestor body (the same entity as character_motor_component). Without it everything stays hidden
avatar_cell_orbit_component<public> := class<final_super>(component):

    # Radius of the orbit circle (cm; a horizontal circle at height CenterUpCm above the body's feet). Default 42
    @editable_number(float):
        ToolTip := CellOrbitRadiusToolTip
        Categories := array{CellCategory}
        MinValue := option{0.0}
        MaxValue := option{500.0}
    OrbitRadiusCm<public>:float = 42.0
    # Height of the circle's center (cm, from the feet; match it to the middle of the core). Default 55
    @editable_number(float):
        ToolTip := CellOrbitCenterToolTip
        Categories := array{CellCategory}
        MinValue := option{-500.0}
        MaxValue := option{500.0}
    CenterUpCm<public>:float = 55.0
    # Turns per second. Default 0.5
    @editable_number(float):
        ToolTip := CellOrbitTurnsToolTip
        Categories := array{CellCategory}
        MinValue := option{-10.0}
        MaxValue := option{10.0}
    TurnsPerSecond<public>:float = 0.5
    # Up-and-down bob range (cm). Default 6
    @editable_number(float):
        ToolTip := CellOrbitBobToolTip
        Categories := array{CellCategory}
        MinValue := option{0.0}
        MaxValue := option{100.0}
    BobCm<public>:float = 6.0
    # Size of one cell (Scale of the child mesh; SM_Box is 100 cm at 1). Default 0.09
    @editable_number(float):
        ToolTip := CellOrbitScaleToolTip
        Categories := array{CellCategory}
        MinValue := option{0.0}
        MaxValue := option{2.0}
    CellScale<public>:float = 0.09
    # How fast the size catches up when appearing or disappearing (fraction per second; larger is faster). Default 14
    @editable_number(float):
        ToolTip := CellOrbitSnapToolTip
        Categories := array{CellCategory}
        MinValue := option{0.1}
        MaxValue := option{100.0}
    SnapSpeed<public>:float = 14.0

    OnSimulate<override>()<suspends>:void =
        Slots := for (Child : Entity.GetEntities()):
            avatar_cell_orbit_slot{Entity := Child}
        for (Slot : Slots):
            Slot.Show(false)
        # Wait until the body's parts are all there
        Sleep(0.0)
        if (Motor := Entity.FindCharacterMotorAbove[], Cells := Motor.Entity.GetComponent[character_action_cell_component]):
            Run(Slots, Cells)

    Run<private>(Slots:[]avatar_cell_orbit_slot, Cells:character_action_cell_component)<suspends>:void =
        var Previous:float = GetSimulationElapsedTime()
        var Phase:float = 0.0
        loop:
            Now := GetSimulationElapsedTime()
            Dt := Clamp(Now - Previous, 0.0, 0.1)
            set Previous = Now
            set Phase += 2.0 * PiFloat * TurnsPerSecond * Dt
            if (Phase > 2.0 * PiFloat):
                set Phase -= 2.0 * PiFloat
            Count := Min(Cells.GetCells(), Slots.Length)
            Blend := Min(Dt * SnapSpeed, 1.0)
            for (Index -> Slot : Slots):
                # The remaining ones (the first Count) move to even spacing; the used ones shrink in place
                Target := if (Index < Count) then CellScale else 0.0
                set Slot.Scale = Slot.Scale + (Target - Slot.Scale) * Blend
                if (Index < Count):
                    Goal := 2.0 * PiFloat * (Index * 1.0) / (Count * 1.0)
                    set Slot.Offset = Slot.Offset + WrapRadians(Goal - Slot.Offset) * Blend
                Visible := logic{Slot.Scale > 0.004}
                Slot.Show(Visible)
                if (Visible?):
                    Angle := Phase + Slot.Offset
                    Position := vector3{Forward := Cos(Angle) * OrbitRadiusCm, Left := Sin(Angle) * OrbitRadiusCm, Up := CenterUpCm + Sin(Angle * 2.0 + Index * 1.3) * BobCm}
                    Spin := MakeRotationFromYawPitchRollDegrees(Angle * 180.0 / PiFloat * 2.0, 35.0, 20.0)
                    Slot.Entity.SetLocalTransform(transform{Translation := Position, Rotation := Spin, Scale := vector3{Forward := Slot.Scale, Left := Slot.Scale, Up := Slot.Scale}})
            Sleep(0.0)

# One orbiting cell box (avatar_cell_orbit_component makes one per child entity)
avatar_cell_orbit_slot<internal> := class<internal>:
    Entity<internal>:entity
    var Scale<internal>:float = 0.0
    # Position on the circle (radians; moves toward its evenly spaced spot)
    var Offset<internal>:float = 0.0
    var Shown<internal>:logic = true

    # Show / hide (enables / disables the meshes; does nothing if unchanged)
    Show<internal>(Visible:logic):void =
        if (Shown <> Visible):
            set Shown = Visible
            for (Component : Entity.GetComponents(), Mesh := mesh_component[Component]):
                if (Visible?) then Mesh.Enable() else Mesh.Disable()
