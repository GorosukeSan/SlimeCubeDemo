using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { Library.PlayerSystem }
using { Library.SceneGraphSystem }
using { Library.CharacterSystem }
using { Library.CharacterSystem.MoveKit }
using { Library.WidgetSystem.HudKit }
using { CoreSystem }

# What it does: shows the reticle (the Library's reticle_hud_component) to the owner while their body can swing during a run (character_swing_component.CanSwing:
#   the Swing orb's effect), and lights it up while a press would shoot the rope: the body is in the air and the aim is on something
#   (FindTarget). On the ground it stays in the idle color, since the rope cannot be shot from there. Hidden otherwise
# Placement: the custom character's entity (same entity as character_swing_component). The reticle is made at start on a child entity
flow_swing_reticle_component<public> := class<final_super>(component):

    # The parts on the same entity, looked up once and kept (Find... below look again while one is still missing)
    var<private> SwingPart:?character_swing_component = false
    var<private> MotorPart:?character_motor_component = false

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        if (FindSwing[]) {}
        if (FindMotor[]) {}

    OnEndSimulation<override>():void =
        set SwingPart = false
        set MotorPart = false
        (super:)OnEndSimulation()

    # The rope swing on the same entity. Fails if there is none
    FindSwing<private>()<decides><transacts>:character_swing_component =
        if (not SwingPart?, Found := Entity.GetComponent[character_swing_component]):
            set SwingPart = option{Found}
        SwingPart?

    # The body on the same entity. Fails if there is none
    FindMotor<private>()<decides><transacts>:character_motor_component =
        if (not MotorPart?, Found := Entity.GetComponent[character_motor_component]):
            set MotorPart = option{Found}
        MotorPart?

    OnSimulate<override>()<suspends>:void =
        Holder := entity{}
        Entity.AddEntities(array{Holder})
        Reticle := reticle_hud_component{Entity := Holder}
        Holder.AddComponents(array{Reticle})
        if (Swing := FindSwing[]):
            var Shown:logic = false
            # Every frame (the lit state follows the aim), so the owner's state is simply read here as well
            loop:
                Sleep(0.0)
                if (Player := Entity.FindOwningPlayer[]):
                    Wanted := logic{Swing.CanSwing[], Player.HasPlayerTag[core_playing_tag]}
                    if (Wanted <> Shown):
                        set Shown = Wanted
                        if (Wanted?):
                            Reticle.ShowFor(Player)
                        else:
                            Reticle.HideFor(Player)
                    if (Wanted?):
                        # Lit only when a press would really shoot the rope: in the air (not standing, not clinging) with the aim on something
                        Ready := logic{Body := FindMotor[], not Body.IsGrounded[], not Body.IsClinging[], Swing.FindTarget[]}
                        Reticle.SetLocked(Player, logic{Swing.IsSwinging[] or Ready?})
        else:
            Print("[flow_swing_reticle_component] No character_swing_component on the same entity")
