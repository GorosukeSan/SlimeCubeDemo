using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/Input }
using { /Verse.org/Assets }
using { /Fortnite.com/Input/Character }
using { Library.PlayerSystem }
using { Library.InputSystem }
using { Library.SceneGraphSystem }
using { Library.CharacterSystem }
using { Library.WidgetSystem }
using { Library.WidgetSystem.MenuKit }
using { Library.WidgetSystem.HudKit }
using { CoreSystem }
using { CourseSystem }
using { UiSystem }
using { FlowSystem.TooltipKit }

# What it does: quitting mid-run (retire). Pressing RetireAction during a run (core_playing_tag) opens a confirm menu (Retire / Continue); on Retire it asks the game root (flow_game_component.Retire): cover the screen -> leave the map -> lobby -> reveal
#   If RetireAction is empty, hold the standard Character input WeaponSecondary (right click / gamepad LT) for HoldSeconds. RangedWeaponMapping is leased only during a run (InputSystem's LeaseInputMapping, key ranged_weapon)
#   (Esc could not be used because the Fortnite menu takes it first: tested in-game on v43.00)
#   The confirm menu is a WidgetSystem choice_menu_component (Audience = Chosen, no close button) created on this entity at start
# Placement: the body entity of the loadout prefab (PF_Character). If missing, flow_runner_component creates it at start
# From outside: OpenConfirm(Agent) (same as the button; MCP's slimecube.retire calls Retire without confirming)
flow_retire_component<public> := class<final_super>(component):

    # Button that opens the retire confirm menu. If empty, WeaponSecondary (right click / gamepad LT)
    @editable:
        ToolTip := RetireActionToolTip
        Categories := array{FlowCategory}
    RetireAction<public>:?input_action(logic) = false
    # Seconds to hold before the confirm menu opens (prevents accidental presses; a shaking gauge fills meanwhile). 0 means on press. Default 1.2
    @editable_number(float):
        ToolTip := RetireHoldToolTip
        Categories := array{FlowCategory}
        MinValue := option{0.0}
        MaxValue := option{5.0}
    HoldSeconds<public>:float = 1.2
    # Title of the confirm menu
    @editable:
        ToolTip := RetireTitleToolTip
        Categories := array{FlowCategory}
    Title<public>:string = ThemeRetireTitleText

    var<private> Menu:?choice_menu_component = false
    var<private> Gauge:?hold_gauge_hud_component = false
    # The menu used on a tag map with two or more players: it also offers switching the NPCs
    var<private> TagMenu:?choice_menu_component = false
    var<private> TagSubscription:?cancelable = false
    var<private> Subscription:?cancelable = false

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        Made := choice_menu_component{Entity := Entity, Audience := player_widget_audience.Chosen, Title := Title, Options := array{ThemeRetireLeaveText, ThemeRetireStayText}, ShowCloseButton := false}
        Entity.AddComponents(array{Made})
        set Menu = option{Made}
        # The gauge that fills (and shakes) while the button is held
        Holder := entity{}
        Entity.AddEntities(array{Holder})
        Bar := hold_gauge_hud_component{Entity := Holder, Label := ThemeRetireHoldText, FillColor := ThemeYellow(), BackColor := ThemeInk(), LabelColor := ThemeWhite(), PanelColor := ThemePanelColor(), PanelOpacity := ThemePanelOpacity()}
        Holder.AddComponents(array{Bar})
        set Gauge = option{Bar}
        # Tag maps with company: the same menu plus the NPC switch (its own entity: one widget of a kind per entity)
        TagHolder := entity{}
        Entity.AddEntities(array{TagHolder})
        TagMade := choice_menu_component{Entity := TagHolder, Audience := player_widget_audience.Chosen, Title := Title, Options := array{ThemeRetireLeaveText, ThemeRetireNpcsText, ThemeRetireStayText}, ShowCloseButton := false}
        TagHolder.AddComponents(array{TagMade})
        set TagMenu = option{TagMade}
        set TagSubscription = option{TagMade.ChoiceEvent.Subscribe(OnTagChoice)}
        set Subscription = option{Made.ChoiceEvent.Subscribe(OnChoice)}

    OnEndSimulation<override>():void =
        Subscription.CancelIfSet()
        set Subscription = false
        TagSubscription.CancelIfSet()
        set TagSubscription = false
        (super:)OnEndSimulation()

    OnSimulate<override>()<suspends>:void =
        if (Player := Entity.FindOwningPlayer[], PlayerInput := GetPlayerInput[Player]):
            Action := if (Custom := RetireAction?) then Custom else WeaponSecondary
            Events := PlayerInput.GetInputEvents(Action)
            # Lease the weapon mapping (RangedWeaponMapping) only during a run (InputSystem's LeaseInputMapping; returned in the lobby and on the result screen)
            loop:
                Player.AwaitPlayerTag(core_playing_tag, true, 0.0)
                # The lease is returned both when the run ends and when the body disappears mid-run and OnSimulate is cancelled (block + defer)
                block:
                    MaybeLease:?input_mapping_lease = if (not RetireAction?) then Player.LeaseInputMapping(RangedWeaponMappingLeaseKey, RangedWeaponMapping) else false
                    defer:
                        if (Lease := MaybeLease?):
                            Lease.Release()
                    race:
                        Player.AwaitPlayerTag(core_playing_tag, false, 0.0)
                        WatchHold(Player, Events)
        else:
            Print("[flow_retire_component] Owner or input not found (the retire button will not work; place it on the body in the loadout prefab)")

    # The game root (flow_game_component on the entity tagged flow_game_tag). Fails if not found
    FindGame<private>()<decides><transacts>:flow_game_component =
        Entity.FindFlowGame[]

    # Watches the hold: opens the confirm menu after HoldSeconds of holding. If released earlier, it does not open
    WatchHold<private>(Player:player, Events:input_events(logic))<suspends>:void =
        loop:
            Events.BeginDetectEvent.Await()
            if (Bar := Gauge?):
                Bar.ShowFor(Player)
            Held:logic = race:
                block:
                    Events.EndDetectEvent.Await()
                    false
                block:
                    FillGauge(Player)
                    true
            if (Bar := Gauge?):
                Bar.HideFor(Player)
            if (Held?):
                OpenConfirm(Player)

    # Fills the gauge over HoldSeconds (returns when it is full)
    FillGauge<private>(Player:player)<suspends>:void =
        Start := GetSimulationElapsedTime()
        loop:
            Ratio := if (HoldSeconds > 0.0) then (GetSimulationElapsedTime() - Start) / HoldSeconds else 1.0
            if (Bar := Gauge?):
                Bar.SetProgress(Player, Ratio)
            if (Ratio >= 1.0):
                break
            Sleep(0.0)

    # Opens the confirm menu if Agent is running
    OpenConfirm<public>(Agent:agent):void =
        if (Agent.HasPlayerTag[core_playing_tag]):
            # On a tag map shared with other players, the menu that can also switch the NPCs
            if (Map := Entity.FindCourseMapOf[Agent], Map.Mode = TagModeName, Map.GetPlayerCount() >= 2, Found := TagMenu?):
                Found.OpenFor(Agent)
            else if (Found := Menu?):
                Found.OpenFor(Agent)

    OnTagChoice<private>(Choice:tuple(agent, int)):void =
        Agent := Choice(0)
        if (Agent.HasPlayerTag[core_playing_tag]):
            if (Choice(1) = 0, Game := FindGame[]):
                Game.Retire(Agent)
            else if (Choice(1) = 1, Map := Entity.FindCourseMapOf[Agent], Tag := FindGame[].Entity.GetComponent[flow_tag_mode_component]):
                Tag.ToggleNpcs(Map)

    OnChoice<private>(Choice:tuple(agent, int)):void =
        if (Choice(1) = 0, Agent := Choice(0), Agent.HasPlayerTag[core_playing_tag]):
            if (Game := FindGame[]):
                Game.Retire(Agent)
