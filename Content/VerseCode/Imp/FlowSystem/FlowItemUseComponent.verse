using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/Input }
using { /Verse.org/Assets }
using { /Fortnite.com/Input/Character }
using { Library.PlayerSystem }
using { Library.InputSystem }
using { Library.SceneGraphSystem }
using { Library.CharacterSystem }
using { Library.CharacterSystem.MoveKit }
using { Library.CharacterSystem.CellKit }
using { Library.WidgetSystem }
using { Library.WidgetSystem.HudKit }
using { CoreSystem }
using { UiSystem }
using { FlowSystem.TooltipKit }

# What the use button does right now
flow_item_action<public> := enum:
    # Nothing to do (no item that acts on the button)
    None
    # Shoots the swing rope while held, lets go when released (the Swing item)
    Rope
    # Dashes (the Boost items: an action cell or a dash grant)
    Dash

# What it does: the use button (default: Primary, the fire button) performs the action of the item the player has. Items take effect the
#   moment they are picked up, as always; the ones that are an action are done with this button:
#     Swing -> hold to shoot the rope at what the reticle covers, release to let go (character_swing_component.TryGrab / Release)
#     Boost -> dash (character_dash_component.Dash: spends an action cell, or uses a dash grant)
#   With both, the rope comes first while the body is in the air and the reticle is on something; otherwise the dash.
#   A line at the bottom of the screen says what the button does now (nothing is shown when it does nothing)
# Placement: the custom character's entity (same entity as character_swing_component and character_dash_component; part of the prefab)
# From outside: Press() / LetGo() (the same as the button), GetAction() (what a press would do now)
# Notes: the fire button comes from Fortnite's RangedWeaponMapping, leased only during a run (InputSystem's LeaseInputMapping; shared with the leave gauge)
flow_item_use_component<public> := class<final_super>(component):

    # Button that performs the item's action. If empty, WeaponPrimary (left click / gamepad RT)
    @editable:
        ToolTip := ItemUseActionToolTip
        Categories := array{FlowItemCategory}
    UseAction<public>:?input_action(logic) = false

    var<private> Notice:?hud_notice = false
    var<private> Shown:flow_item_action = flow_item_action.None
    # The rope is out because of this button (released when the button is let go)
    var<private> RopeHeld:logic = false
    # The parts on the same entity, looked up once and kept (Find... below look again while one is still missing)
    var<private> SwingPart:?character_swing_component = false
    var<private> DashPart:?character_dash_component = false
    var<private> CellPart:?character_action_cell_component = false
    var<private> MotorPart:?character_motor_component = false

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        if (FindSwing[]) {}
        if (FindDash[]) {}
        if (FindCells[]) {}
        if (FindMotor[]) {}

    OnEndSimulation<override>():void =
        set Notice = false
        set SwingPart = false
        set DashPart = false
        set CellPart = false
        set MotorPart = false
        (super:)OnEndSimulation()

    # The rope swing on the same entity. Fails if there is none
    FindSwing<private>()<decides><transacts>:character_swing_component =
        if (not SwingPart?, Found := Entity.GetComponent[character_swing_component]):
            set SwingPart = option{Found}
        SwingPart?

    # The dash on the same entity. Fails if there is none
    FindDash<private>()<decides><transacts>:character_dash_component =
        if (not DashPart?, Found := Entity.GetComponent[character_dash_component]):
            set DashPart = option{Found}
        DashPart?

    # The action cells on the same entity. Fails if there are none
    FindCells<private>()<decides><transacts>:character_action_cell_component =
        if (not CellPart?, Found := Entity.GetComponent[character_action_cell_component]):
            set CellPart = option{Found}
        CellPart?

    # The body on the same entity. Fails if there is none
    FindMotor<private>()<decides><transacts>:character_motor_component =
        if (not MotorPart?, Found := Entity.GetComponent[character_motor_component]):
            set MotorPart = option{Found}
        MotorPart?

    OnSimulate<override>()<suspends>:void =
        Made := Entity.MakeHudNotice(ThemeItemNoticeYRatio(), ThemeItemNoticeTextSize(), ?TextColor := ThemeWhite(), ?BackgroundColor := ThemePanelColor(), ?BackgroundOpacity := ThemePanelOpacity())
        set Notice = option{Made}
        if (Player := Entity.FindOwningPlayer[], PlayerInput := GetPlayerInput[Player]):
            Action := if (Custom := UseAction?) then Custom else WeaponPrimary
            Events := PlayerInput.GetInputEvents(Action)
            loop:
                Player.AwaitPlayerTag(core_playing_tag, true, ThemeItemStatePollSeconds())
                # The weapon mapping is leased only during a run (returned when the run ends or this body disappears)
                block:
                    MaybeLease:?input_mapping_lease = if (not UseAction?) then Player.LeaseInputMapping(RangedWeaponMappingLeaseKey, RangedWeaponMapping) else false
                    defer:
                        if (Lease := MaybeLease?):
                            Lease.Release()
                        LetGo()
                        ShowAction(Player, flow_item_action.None)
                    race:
                        Player.AwaitPlayerTag(core_playing_tag, false, ThemeItemStatePollSeconds())
                        loop:
                            Events.BeginDetectEvent.Await()
                            Press()
                        loop:
                            Events.EndDetectEvent.Await()
                            LetGo()
                        # Keep the line at the bottom in step with what the button does
                        loop:
                            ShowAction(Player, GetAction())
                            Sleep(ThemeItemNoticeRefreshSeconds())

    # What pressing the button would do now
    GetAction<public>()<transacts>:flow_item_action =
        HasRope := logic{FindSwing[].CanSwing[]}
        HasDash := logic{CanDash[]}
        if (HasRope?, not HasDash?):
            flow_item_action.Rope
        else if (HasRope?, Swing := FindSwing[], (Swing.IsSwinging[] or Swing.FindTarget[]), Body := FindMotor[], not Body.IsGrounded[]):
            flow_item_action.Rope
        else if (HasDash?):
            flow_item_action.Dash
        else:
            flow_item_action.None

    # Succeeds if the body has something to dash with: a Boost action cell or a dash grant (a Boost item)
    CanDash<private>()<decides><transacts>:void =
        FindDash[]
        FindCells[].CanUse[character_cell_action.Dash] or FindMotor[].IsDashGranted[]

    # The button went down (only during a run). true if something was done
    Press<public>():logic =
        if (Player := Entity.FindOwningPlayer[], Player.HasPlayerTag[core_playing_tag]):
            case (GetAction()):
                flow_item_action.Rope =>
                    if (Swing := FindSwing[]):
                        Grabbed := Swing.TryGrab()
                        set RopeHeld = Grabbed
                        Grabbed
                    else:
                        false
                flow_item_action.Dash =>
                    if (Dash := FindDash[]) then Dash.Dash() else false
                flow_item_action.None => false
        else:
            false

    # The button came up: a rope shot with it is let go
    LetGo<public>():void =
        if (RopeHeld?):
            set RopeHeld = false
            if (Swing := FindSwing[]):
                Swing.Release()

    ShowAction<private>(Player:player, Action:flow_item_action):void =
        if (Action <> Shown, Line := Notice?):
            set Shown = Action
            case (Action):
                flow_item_action.Rope => Line.SetFor(Player, ItemRopeMessage)
                flow_item_action.Dash => Line.SetFor(Player, ItemDashMessage)
                flow_item_action.None => Line.ClearFor(Player)
