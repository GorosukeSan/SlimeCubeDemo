using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { Library.PlayerSystem }
using { Package.MCPSystem }
using { Library.InputSystem }
using { Package.CharacterSystem }
using { CoreSystem }
using { CourseSystem }
using { LightingSystem }
using { ResultSystem }
using { MapSelectSystem }
using { GimmickSystem }
using { OrbSystem }
using { CoreSystem.TagKit }
using { CourseSystem.TagKit }
using { GimmickSystem.TagKit }
using { OrbSystem.TagKit }

# What it does: the window into SlimeCube from MCP (the MCPSystem). Toolset "slimecube"
#   Publishes tag names (mcp_tag_provider): entity.find's tag accepts course_goal_tag (crystal), course_start_tag, course_map_tag and so on. player.list's tags show core_in_lobby_tag and so on
#   Tools: state (each player's state tag), maps (map list with crystal and start positions), retire, use_item (the item button), swing, crouch,
#     tag_bots (the tag NPCs and their items), input (input mapping leases), lighting (time-of-day preset), map3d (rotate the 3D map camera; screen positions of the bubbles),
#     result_set (preselect the next result combination = background x motion x toy; for capture and testing. result_show_component.ForceNext on the result stage)
# Placement: anywhere (the inbox collects by tag). The MCP setup puts it on MCP_Inbox next to the inbox, so the session gate there removes it together outside Edit
# Tags: mcp_controllable_tag on this entity (the inbox collects by this tag)
flow_mcp_component<public> := class<final_super>(component, mcp_controllable, mcp_tag_provider):

    RoleTags<private>:mcp_role_tags = mcp_role_tags{}

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        RoleTags.Add(Entity, mcp_controllable_tag{})

    OnEndSimulation<override>():void =
        RoleTags.RemoveAll()
        (super:)OnEndSimulation()

    McpToolset<override>()<transacts>:string = "slimecube"

    McpId<override>()<transacts>:string = ""

    McpTagEntries<override>()<transacts>:[]mcp_tag_entry =
        array:
            McpFindOnlyTagEntry("core_state_tag", core_state_tag)
            McpFindOnlyTagEntry("core_in_lobby_tag", core_in_lobby_tag)
            McpFindOnlyTagEntry("core_playing_tag", core_playing_tag)
            McpFindOnlyTagEntry("core_clearing_tag", core_clearing_tag)
            McpFindOnlyTagEntry("core_result_tag", core_result_tag)
            McpFindOnlyTagEntry("flow_game_tag", flow_game_tag)
            McpFindOnlyTagEntry("flow_lobby_tag", flow_lobby_tag)
            McpFindOnlyTagEntry("result_stage_tag", result_stage_tag)
            McpFindOnlyTagEntry("course_map_tag", course_map_tag)
            McpFindOnlyTagEntry("map_diorama_tag", map_diorama_tag)
            McpFindOnlyTagEntry("core_block_tag", core_block_tag)
            McpFindOnlyTagEntry("course_start_tag", course_start_tag)
            McpFindOnlyTagEntry("course_goal_tag", course_goal_tag)
            McpFindOnlyTagEntry("gimmick_hazard_tag", gimmick_hazard_tag)
            McpFindOnlyTagEntry("gimmick_checkpoint_tag", gimmick_checkpoint_tag)
            McpFindOnlyTagEntry("orb_tag", orb_tag)

    McpTools<override>()<transacts>:[]mcp_tool =
        array:
            McpTool("state", "State of each player (lobby / playing / clearing / result / none)", array{})
            McpTool("maps", "List of maps (map_id, name, Order, start position, crystal positions)", array{})
            McpTool("use_item", "The item button (the fire button; flow_item_use_component): action press (default) does the item's action now (rope / dash), release lets the rope go. data has \{used\}", array{McpArg("player", "player", "Player number"), McpOptArg("action", "string", "press / release")})
            McpTool("tag_bots", "The tag NPCs: name, traits, whether IT is shown, the item carried, items taken / used, and how much they want items. data is a list", array{})
            McpTool("crouch", "Crouch of a player's body (character_crouch_component): on true / false holds or lets go of the crouch from code, omitted only reports. data has \{crouching,height\}", array{McpArg("player", "player", "Player number"), McpOptArg("on", "string", "true / false")})
            McpTool("swing", "Rope swing of a player's body (character_swing_component): action grab shoots the rope up and ahead of the body, grab_view where the player looks (like the button), release lets go, omitted only reports. data has \{can_swing,swinging,target\}", array{McpArg("player", "player", "Player number"), McpOptArg("action", "string", "grab / grab_view / release (omit to only read the state)")})
            McpTool("retire", "Retires a runner (no confirm menu; covers the screen and returns to the lobby)", array{McpArg("player", "player", "Player number")})
            McpTool("input", "Number of input mapping leases held (LeaseInputMapping of InputSystem; touch = Virtual Pointer, ranged_weapon = weapon). 0 means this mechanism added none", array{McpArg("player", "player", "Player number")})
            McpTool("map3d", "Rotates the camera of the 3D map (the 3D Map view of map select; yaw / pitch in degrees, same as dragging) and returns the current view. data has \{yaw,pitch,distance,panel,measured,diorama,pins:[\{map_id,x,y,drawn_x,drawn_y,shown,cleared,locked\}]\} (x, y: screen ratio of the bubble tip computed from the rotated camera; drawn_x / drawn_y: the position currently drawn. To press a bubble with widget.pointer, use drawn_x, and drawn_y reduced by about 0.05)",
                array{McpArg("player", "player", "Player number"), McpOptArg("yaw", "float", "Horizontal rotation (degrees; positive is counterclockwise seen from above. Default 0)"), McpOptArg("pitch", "float", "Vertical rotation (degrees; positive looks up. Default 0)")})
            McpTool("lighting", "Current preset of the time-of-day switch (lighting_component). Passing preset switches to it (SetPresetOverride; an empty string clears it). data has \{preset\}", array{McpOptArg("preset", "string", "Preset name (day / dusk / dark; empty clears, omitted leaves it unchanged)")})
            McpTool("result_set", "Preselects the next result combination (background x show cube motion x toy), used once the next time a result screen starts (omitted or empty means random; choosing only a toy sets motion to curious). With no arguments, only returns the current state. While someone is watching, the current combination stays (the choice is used the next time it starts from 0 viewers). data has \{running,current:\{background,motion,toy\},next:\{background,motion,toy\},backgrounds:[...],motions:[...],toys:[...]\}",
                array{McpOptArg("background", "string", "Background (space / sea; the name of a set on the stage)"), McpOptArg("motion", "string", "Motion (fall / hop / curious)"), McpOptArg("toy", "string", "Toy for curious (block / orb / crystal)")})

    # Hands the call to the method of its tool (one Tool... method per tool below)
    McpHandle<override>(Call:mcp_call):mcp_reply =
        Tool := Call.Tool
        if (Tool = "state"):
            ToolState()
        else if (Tool = "maps"):
            ToolMaps(Call)
        else if (Tool = "input"):
            ToolInput(Call)
        else if (Tool = "retire"):
            ToolRetire(Call)
        else if (Tool = "use_item"):
            ToolUseItem(Call)
        else if (Tool = "tag_bots"):
            ToolTagBots()
        else if (Tool = "crouch"):
            ToolCrouch(Call)
        else if (Tool = "swing"):
            ToolSwing(Call)
        else if (Tool = "map3d"):
            ToolMap3d(Call)
        else if (Tool = "lighting"):
            ToolLighting(Call)
        else if (Tool = "result_set"):
            ToolResultSet(Call)
        else:
            McpFail("unknown_tool", Tool)

    # ---- Shared by the tools ----

    # The reply when the "player" argument names nobody (or that player has no body / no such part on the body)
    NoPlayer<private>(Call:mcp_call)<transacts>:mcp_reply =
        McpFail("no_player", Call.GetStringOr("player", ""))

    # The body (custom character) of the player named by the "player" argument. Fails if there is no such player or they have no body
    FindBody<private>(Call:mcp_call)<decides><transacts>:character_motor_component =
        Entity.FindCharacterMotorFor[Call.FindPlayer["player"]]

    # The show (result_show_component) on the result stage (tagged result_stage_tag). Fails if missing
    FindResultShow<private>()<decides><transacts>:result_show_component =
        Stages := Entity.FindWorldTagged(result_stage_tag)
        Stages[0].GetComponent[result_show_component]

    # The 3D map of the lobby's map select (map_view_extension). Fails if missing
    FindMapView<private>()<decides><transacts>:map_view_extension =
        Lobbies := Entity.FindWorldTagged(flow_lobby_tag)
        MapSelect := Lobbies[0].GetComponent[map_select_component]
        MapSelect.FindMapView[]

    # {background, motion, toy} of one result combination
    ResultComboJson<private>(Combo:tuple(string, string, string))<transacts>:string =
        McpObject(array{McpField("background", McpQuote(Combo(0))), McpField("motion", McpQuote(Combo(1))), McpField("toy", McpQuote(Combo(2)))})

    # ---- One method per tool ----

    # state: each player's state tag
    ToolState<private>():mcp_reply =
        Items := for (Index -> Player : Entity.McpGetPlayers()):
            McpObject(array{McpField("player", "{Index}"), McpField("state", McpQuote(StateName(Player)))})
        McpOkData("{Items.Length} players", McpArray(Items))

    # maps: the map list with start and crystal positions
    ToolMaps<private>(Call:mcp_call):mcp_reply =
        Inbox := Call.Inbox
        Items := for (Tagged : Entity.FindWorldTagged(course_map_tag), Map := Tagged.GetComponent[course_map_component]):
            Crystals := for (Goal : Tagged.FindDescendantEntitiesWithTag(course_goal_tag)):
                McpVector(Goal.GetGlobalTransform().Translation)
            McpObject(array{McpField("id", "{Inbox.GetHandle(Tagged)}"), McpField("map_id", McpQuote(Map.MapId)), McpField("name", McpQuote(Map.GetName())), McpField("order", "{Map.GetOrder()}"),
                McpField("start", McpVector(Map.GetSpawnPosition())), McpField("crystals", McpArray(Crystals))})
        McpOkData("{Items.Length} maps", McpArray(Items))

    # input: how many input mapping leases the player holds
    ToolInput<private>(Call:mcp_call):mcp_reply =
        if (Player := Call.FindPlayer["player"]):
            Touch := Player.GetInputMappingLeaseCount(TouchMappingLeaseKey)
            Ranged := Player.GetInputMappingLeaseCount(RangedWeaponMappingLeaseKey)
            McpOkData("touch={Touch} ranged_weapon={Ranged}", McpObject(array{McpField("touch", "{Touch}"), McpField("ranged_weapon", "{Ranged}")}))
        else:
            NoPlayer(Call)

    # retire: quits the run without the confirm menu
    ToolRetire<private>(Call:mcp_call):mcp_reply =
        if (Player := Call.FindPlayer["player"]):
            if (not Player.HasPlayerTag[core_playing_tag]):
                McpFail("not_playing", StateName(Player))
            else if (Game := Entity.FindFlowGame[]):
                Game.Retire(Player)
                McpOk("retire")
            else:
                McpFail("no_target", "flow_game_component")
        else:
            NoPlayer(Call)

    # use_item: the item button (press does the action, release lets the rope go)
    ToolUseItem<private>(Call:mcp_call):mcp_reply =
        if (Items := FindBody[Call].Entity.GetComponent[flow_item_use_component]):
            var Used:logic = false
            if (Call.GetStringOr("action", "press") = "release"):
                Items.LetGo()
            else:
                set Used = Items.Press()
            McpOkData("use_item", McpObject(array{McpField("used", McpLogic(Used))}))
        else:
            NoPlayer(Call)

    # tag_bots: the tag NPCs and their items
    ToolTagBots<private>():mcp_reply =
        Rows := for (Bot : Entity.GetSimulationEntity[].FindDescendantComponents(flow_tag_bot_component)):
            var Names:string = ""
            for (Trait : Bot.GetTraits()):
                set Names = if (Names = "") then McpTraitName(Trait) else "{Names}+{McpTraitName(Trait)}"
            Counts := Bot.GetItemCounts()
            Item := if (Carried := Bot.FindHeldItem[]) then McpItemName(Carried) else ""
            McpObject(array{McpField("name", McpQuote(Bot.DisplayName)), McpField("traits", McpQuote(Names)), McpField("item", McpQuote(Item)), McpField("taken", "{Counts(0)}"), McpField("used", "{Counts(1)}"), McpField("fetch", "{Bot.GetFetchWeight()}")})
        McpOkData("tag_bots", McpArray(Rows))

    # crouch: holds / lets go of the crouch, or only reports
    ToolCrouch<private>(Call:mcp_call):mcp_reply =
        if (Motor := FindBody[Call], Crouch := Motor.Entity.GetComponent[character_crouch_component]):
            Wanted := Call.GetStringOr("on", "")
            if (Wanted = "true"):
                Crouch.SetCrouchInput(true)
            else if (Wanted = "false"):
                Crouch.SetCrouchInput(false)
            Crouching := logic{Motor.IsCrouching[]}
            McpOkData("crouch", McpObject(array{McpField("crouching", McpLogic(Crouching)), McpField("height", "{Motor.GetHeightCm()}")}))
        else:
            NoPlayer(Call)

    # swing: shoots / lets go of the rope, or only reports
    #   action grab aims by itself (TryGrabAuto); grab_view shoots at what the view covers, like the button (TryGrab)
    ToolSwing<private>(Call:mcp_call):mcp_reply =
        if (Swing := FindBody[Call].Entity.GetComponent[character_swing_component]):
            Action := Call.GetStringOr("action", "state")
            if (Action = "grab"):
                Swing.TryGrabAuto()
            else if (Action = "grab_view"):
                Swing.TryGrab()
            else if (Action = "release"):
                Swing.Release()
            CanSwing := logic{Swing.CanSwing[]}
            Swinging := logic{Swing.IsSwinging[]}
            HasTarget := logic{Swing.FindTarget[]}
            McpOkData("swing", McpObject(array{McpField("can_swing", McpLogic(CanSwing)), McpField("swinging", McpLogic(Swinging)), McpField("target", McpLogic(HasTarget))}))
        else:
            NoPlayer(Call)

    # map3d: rotates the 3D map camera and returns the current view
    ToolMap3d<private>(Call:mcp_call):mcp_reply =
        if (Player := Call.FindPlayer["player"]):
            if (MapView := FindMapView[]):
                YawDelta := Call.GetFloatOr("yaw", 0.0)
                PitchDelta := Call.GetFloatOr("pitch", 0.0)
                if (YawDelta <> 0.0 or PitchDelta <> 0.0):
                    Rotated := MapView.RotateMapViewFor(Player, YawDelta, PitchDelta)
                    if (not Rotated?):
                        return McpFail("not_shown", "map3d")
                if (Info := MapView.GetMapViewInfoFor[Player]):
                    Pins := for (Pin : Info.Pins):
                        McpObject(array{McpField("map_id", McpQuote(Pin.MapId)), McpField("x", McpNumber(Pin.X)), McpField("y", McpNumber(Pin.Y)), McpField("drawn_x", McpNumber(Pin.DrawnX)), McpField("drawn_y", McpNumber(Pin.DrawnY)),
                            McpField("shown", McpLogic(Pin.Shown)), McpField("cleared", McpLogic(Pin.Cleared)), McpField("locked", McpLogic(Pin.Locked))})
                    McpOkData("map3d yaw={Info.YawDegrees} pitch={Info.PitchDegrees}", McpObject(array{McpField("yaw", McpNumber(Info.YawDegrees)), McpField("pitch", McpNumber(Info.PitchDegrees)),
                        McpField("distance", McpNumber(Info.DistanceCm)), McpField("panel", McpQuote(Info.PanelMapId)), McpField("measured", McpLogic(Info.Measured)), McpField("diorama", McpLogic(Info.Diorama)), McpField("pins", McpArray(Pins))}))
                else:
                    McpFail("not_shown", "map3d")
            else:
                McpFail("no_target", "map_view_extension (map_overview_component of the lobby)")
        else:
            NoPlayer(Call)

    # lighting: reports the time-of-day preset; switches it when preset is passed
    ToolLighting<private>(Call:mcp_call):mcp_reply =
        if (Light := Entity.FindWorldTagged(lighting_tag)[0].GetComponent[lighting_component]):
            if (Call.HasArg["preset"]):
                Light.SetPresetOverride(Call.GetStringOr("preset", ""))
            PresetName := Light.GetPresetName()
            McpOkData("lighting {PresetName}", McpObject(array{McpField("preset", McpQuote(PresetName))}))
        else:
            McpFail("no_target", "lighting_component (lighting_tag)")

    # result_set: preselects the next result combination, or only reports
    ToolResultSet<private>(Call:mcp_call):mcp_reply =
        if (Show := FindResultShow[]):
            BackgroundName := Call.GetStringOr("background", "")
            MotionName := Call.GetStringOr("motion", "")
            ToyName := Call.GetStringOr("toy", "")
            if (BackgroundName <> "" or MotionName <> "" or ToyName <> ""):
                Problem := Show.ForceNext(BackgroundName, MotionName, ToyName)
                if (Problem <> ""):
                    return McpFail("bad_arg", Problem)
            Next := Show.GetForced()
            Running := logic{Show.IsRunning[]}
            Backgrounds := for (Name : Show.GetBackgrounds()):
                McpQuote(Name)
            Motions := for (Motion : ResultMotions()):
                McpQuote(ResultMotionName(Motion))
            Toys := for (Name : Show.GetToyIds()):
                McpQuote(Name)
            McpOkData("next={Next(0)}/{Next(1)}/{Next(2)} running={McpLogic(Running)}", McpObject(array{
                McpField("running", McpLogic(Running)),
                McpField("current", ResultComboJson(Show.GetCurrent())),
                McpField("next", ResultComboJson(Next)),
                McpField("backgrounds", McpArray(Backgrounds)), McpField("motions", McpArray(Motions)), McpField("toys", McpArray(Toys))}))
        else:
            McpFail("no_target", "result_show_component (result stage Result)")

# Name of the player's state tag
StateName<internal>(Agent:agent)<transacts>:string =
    if (Agent.HasPlayerTag[core_in_lobby_tag]) then "lobby"
    else if (Agent.HasPlayerTag[core_playing_tag]) then "playing"
    else if (Agent.HasPlayerTag[core_clearing_tag]) then "clearing"
    else if (Agent.HasPlayerTag[core_result_tag]) then "result"
    else "none"

McpTraitName<internal>(Trait:flow_tag_trait)<transacts>:string =
    case (Trait):
        flow_tag_trait.Pure => "Pure"
        flow_tag_trait.Tricky => "Tricky"
        flow_tag_trait.Challenger => "Challenger"
        flow_tag_trait.Team => "Team"
        flow_tag_trait.Coward => "Coward"
        flow_tag_trait.Sleepy => "Sleepy"

McpItemName<internal>(Item:flow_tag_item)<transacts>:string =
    case (Item):
        flow_tag_item.Speed => "Speed"
        flow_tag_item.Dash => "Dash"
        flow_tag_item.Leap => "Leap"
