using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { Library.CharacterSystem }
using { AvatarSystem.TooltipKit }

# What it does: draws the body flat while it crouches. The entity this is on (Char_Look: the parent of the shell, the core and the cells) is
#   scaled toward CrouchScale while the body's IsCrouching holds, and back to its own scale when it stands up (eased, EaseSeconds).
#   The look's origin is at the feet, so it sinks toward the ground (or toward the wall / ceiling the body clings to: the look turns with the body)
# Placement: Char_Look of PF_Character (a descendant of the body = the entity with character_motor_component)
# Requires: character_crouch_component on the body (without it the body never crouches and this does nothing)
avatar_crouch_look_component<public> := class<final_super>(component):

    # Scale while crouching, as factors on the look's own scale. Default 1.12 wide, 0.55 tall
    @editable:
        ToolTip := CrouchLookScaleToolTip
        Categories := array{AvatarCategory}
    CrouchScale<public>:vector3 = vector3{Forward := 1.12, Left := 1.12, Up := 0.55}
    # Seconds to go between the two shapes. Default 0.08
    @editable:
        ToolTip := CrouchLookEaseToolTip
        Categories := array{AvatarCategory}
    EaseSeconds<public>:float = 0.08

    OnSimulate<override>()<suspends>:void =
        if (Motor := Entity.FindCharacterMotorAbove[]):
            Base := Entity.GetLocalTransform()
            var Amount:float = 0.0
            var Before:float = GetSimulationElapsedTime()
            loop:
                Sleep(0.0)
                Now := GetSimulationElapsedTime()
                Step := (Now - Before) / Max(EaseSeconds, 0.001)
                set Before = Now
                Target := if (Motor.IsCrouching[]) then 1.0 else 0.0
                Next := if (Target > Amount) then Min(Amount + Step, Target) else Max(Amount - Step, Target)
                if (Next <> Amount):
                    set Amount = Next
                    Factor := vector3{Forward := Lerp(1.0, CrouchScale.Forward, Amount), Left := Lerp(1.0, CrouchScale.Left, Amount), Up := Lerp(1.0, CrouchScale.Up, Amount)}
                    Entity.SetLocalTransform(transform{Translation := Base.Translation, Rotation := Base.Rotation, Scale := vector3{Forward := Base.Scale.Forward * Factor.Forward, Left := Base.Scale.Left * Factor.Left, Up := Base.Scale.Up * Factor.Up}})
        else:
            Print("[avatar_crouch_look_component] character_motor_component not found above this entity")
