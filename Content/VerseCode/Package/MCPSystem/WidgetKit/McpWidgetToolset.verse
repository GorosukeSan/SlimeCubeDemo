using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/Simulation/Tags }
using { Library.WidgetSystem }
using { Package.MCPSystem }
using { Package.MCPSystem.TooltipKit }

# Role: optional per-screen settings for MCP. Screens are visible to MCP's widget toolset without it; attach it only to give a screen a name of its own (ScreenId) or to limit what MCP may do with it
# Placement: on the same entity as the screen (a player_widget_component subclass). Not needed for MCP to work
mcp_widget_control_component<public> := class<final_super>(component):

    # Name used to address the screen from MCP (the screen of widget.screens). Empty means "screen"
    @editable:
        ToolTip := McpWidgetScreenIdToolTip
        Categories := array{McpCategory}
    ScreenId<public>:string = ""
    # When on, MCP can trigger the screen's actions (press buttons). Default on
    @editable:
        ToolTip := McpWidgetAllowPressToolTip
        Categories := array{McpCategory}
    AllowPress<public>:logic = true
    # When on, MCP can show and close the screen. Default on
    @editable:
        ToolTip := McpWidgetAllowShowHideToolTip
        Categories := array{McpCategory}
    AllowShowHide<public>:logic = true

    # Screen name used by MCP
    GetScreenName<public>()<transacts>:string =
        if (ScreenId = "") then "screen" else ScreenId

# One entity that carries screens, as MCP sees it
mcp_widget_screen<internal> := class<internal>:
    Entity<internal>:entity
    # Name MCP addresses it by: the ScreenId of mcp_widget_control_component, else the mcp_name_component name, else "#<entity id>"
    Name<internal>:string
    Widgets<internal>:[]player_widget_component
    AllowPress<internal>:logic = true
    AllowShowHide<internal>:logic = true

# Role: Widget toolset (destination "widget"). Lists screens, triggers their actions (reaches AwaitAction / ActionEvent like a real click), shows and closes screens
#   Every screen in the world (every player_widget_component subclass) is a target: placing this toolset is all a game needs to do. Screens need no MCP-specific code;
#   whatever they bind with widget_view.BindAction is what MCP can press. mcp_widget_control_component on a screen's entity is optional (a name of its own, or limits)
#   Screens only show during a round (a WidgetSystem rule). Outside a round, screens is empty, press gives not_shown and show gives not_in_round
# Placement: best attached to the same entity as the inbox (one only)
# Tags: mcp_controllable_tag on its own entity
mcp_widget_toolset_component<public> := class<final_super>(component, mcp_controllable):

    # Name used when the same toolset is placed more than once (when empty, "widget" alone reaches it)
    @editable:
        ToolTip := McpToolsetIdToolTip
        Categories := array{McpCategory}
    InstanceId<public>:string = ""

    RoleTags<private>:mcp_role_tags = mcp_role_tags{}

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        RoleTags.Add(Entity, mcp_controllable_tag{})

    OnEndSimulation<override>():void =
        RoleTags.RemoveAll()
        (super:)OnEndSimulation()

    McpToolset<override>()<transacts>:string = "widget"

    McpId<override>()<transacts>:string = InstanceId

    McpTools<override>()<transacts>:[]mcp_tool =
        array:
            McpTool("list", "List of screens (whether shown or not). data: [\{screen,entity,widgets:[\{widget,mode,audience,shown_to\}]\}]", array{})
            McpTool("screens", "Screens currently shown and their actions (bound buttons). data: [\{player,screen,widget,mode,awaiting,buttons:[\{id,index,label,enabled\}]\}]", array{McpOptArg("player", "player", "only this player")})
            McpTool("press", "Triggers an action (a bound button) by id, label or index, exactly like a real click", array{McpArg("player", "player", "player index"), McpArg("screen", "string", "screen name (ScreenId)"), McpArg("button", "string", "button id, label or index"), McpOptArg("widget", "int", "widget index when the entity has several screens (default: search all shown ones)"), McpOptArg("value", "int", "number delivered with the action (widget_action.Value; default 0)")})
            McpTool("pointer", "Simulates a pointer on the screen (widget_view.SimulatePointer; treated like a Virtual Pointer press, so a card sinks where pressed). x, y are screen fractions (top-left 0,0 to bottom-right 1,1)", array{McpArg("player", "player", "player index"), McpArg("screen", "string", "screen name (ScreenId)"), McpArg("x", "float", "horizontal fraction 0-1"), McpArg("y", "float", "vertical fraction 0-1"), McpOptArg("down", "bool", "pressed (default true; false releases)"), McpOptArg("widget", "int", "widget index (default: all shown ones)")})
            McpTool("show", "Shows the screen (ShowFor)", array{McpArg("player", "player", "player index"), McpArg("screen", "string", "screen name"), McpOptArg("widget", "int", "widget index (default 0)")})
            McpTool("close", "Closes the screen (HideFor)", array{McpArg("player", "player", "player index"), McpArg("screen", "string", "screen name"), McpOptArg("widget", "int", "widget index (default: all)")})
            McpTool("state", "Number of screens and of screens currently shown", array{})

    McpHandle<override>(Call:mcp_call):mcp_reply =
        Tool := Call.Tool
        Inbox := Call.Inbox
        if (Tool = "list"):
            Items := for (Screen : FindScreens(Inbox)):
                Widgets := for (Index -> Widget : Screen.Widgets):
                    Shown := for (Player : Entity.McpGetPlayers(), Widget.IsShownFor[Player]):
                        "{Entity.McpGetPlayerIndex(Player)}"
                    McpObject(array{McpField("widget", "{Index}"), McpField("mode", McpQuote(ModeName(Widget.Mode))), McpField("audience", McpQuote(AudienceName(Widget.Audience))),
                        McpField("outside_round", if (Widget.IsOutsideRound[]) then "true" else "false"), McpField("shown_to", McpArray(Shown))})
                McpObject(array{McpField("screen", McpQuote(Screen.Name)), McpField("entity", "{Inbox.GetHandle(Screen.Entity)}"), McpField("widgets", McpArray(Widgets))})
            McpOkData("{Items.Length} screens", McpArray(Items))
        else if (Tool = "screens"):
            var OnlyPlayer:?player = false
            if (Call.HasArg["player"]):
                if (P := Call.FindPlayer["player"]):
                    set OnlyPlayer = option{P}
                else:
                    return McpFail("no_player", Call.GetStringOr("player", ""))
            Found := for (Screen : FindScreens(Inbox), Index -> Widget : Screen.Widgets, Player : Entity.McpGetPlayers(), (not OnlyPlayer? or OnlyPlayer? = Player), View := Widget.FindView[Player]):
                (Player, Screen, Index, Widget, View)
            var Items:[]string = array{}
            for (Entry : Found):
                set Items += array{ScreenJson(Entity.McpGetPlayerIndex(Entry(0)), Entry(1).Name, Entry(2), Entry(3), Entry(4))}
            McpOkData("{Items.Length} shown", McpArray(Items))
        else if (Tool = "state"):
            Screens := FindScreens(Inbox)
            var Shown:int = 0
            for (Screen : Screens, Widget : Screen.Widgets, Player : Entity.McpGetPlayers(), Widget.IsShownFor[Player]):
                set Shown += 1
            McpOkData("screens={Screens.Length} shown={Shown}", McpObject(array{McpField("screens", "{Screens.Length}"), McpField("shown", "{Shown}")}))
        else if (Player := Call.FindPlayer["player"]):
            if (Screen := FindScreen[Call]):
                HandleScreen(Call, Player, Screen)
            else if (Call.HasArg["screen"]):
                McpFail("no_target", "screen {Call.GetStringOr("screen", "")} (a name from widget.list, an mcp_name_component name or an entity id)")
            else:
                McpBadArg("screen")
        else:
            McpFail("no_player", Call.GetStringOr("player", ""))

    HandleScreen<private>(Call:mcp_call, Player:player, Screen:mcp_widget_screen):mcp_reply =
        Tool := Call.Tool
        Widgets := Screen.Widgets
        WidgetIndex := Call.GetIntOr("widget", -1)
        if (Tool = "press"):
            if (not Screen.AllowPress?):
                return McpFail("disabled", "AllowPress is off")
            Key := Call.GetStringOr("button", "")
            var Result:string = "not_shown"
            var Done:logic = false
            Views := for (Index -> Widget : Widgets, WidgetIndex < 0 or WidgetIndex = Index, View := Widget.FindView[Player]):
                View
            for (View : Views):
                if (not Done?):
                    Performed := View.PerformAction(Key, ?Value := Call.GetIntOr("value", 0))
                    set Result = ActionResultName(Performed)
                    if (Performed = widget_action_result.Performed or Performed = widget_action_result.Disabled):
                        set Done = true
            if (Result = "pressed"):
                McpOk("pressed {Key}")
            else if (Result = "not_shown", First := Widgets[0], First.IsOutsideRound[]):
                McpFail("not_shown", "between rounds")
            else:
                McpFail(Result, Key)
        else if (Tool = "pointer"):
            if (not Screen.AllowPress?):
                return McpFail("disabled", "AllowPress is off")
            X := Call.GetFloatOr("x", 0.5)
            Y := Call.GetFloatOr("y", 0.5)
            Down := Call.GetLogicOr("down", true)
            Views := for (Index -> Widget : Widgets, WidgetIndex < 0 or WidgetIndex = Index, View := Widget.FindView[Player]):
                View
            for (View : Views):
                View.SimulatePointer(X, Y, Down)
            if (Views.Length > 0) then McpOk("fed {Views.Length} ({X}, {Y}) {if (Down?) then "down" else "up"}") else McpFail("not_shown", Screen.Name)
        else if (Tool = "show" or Tool = "close"):
            if (not Screen.AllowShowHide?):
                return McpFail("disabled", "AllowShowHide is off")
            if (Tool = "show"):
                Target := if (W := Widgets[Max(WidgetIndex, 0)]) then W else return McpFail("bad_args", "widget")
                if (Target.IsOutsideRound[]):
                    return McpFail("not_in_round", "")
                Target.ShowFor(Player)
                if (Target.IsShownFor[Player]) then McpOk("shown") else McpFail("failed", "not shown (filtered out, overlapping menu etc.)")
            else:
                var Closed:int = 0
                for (Index -> Widget : Widgets, WidgetIndex < 0 or WidgetIndex = Index, Widget.IsShownFor[Player]):
                    Widget.HideFor(Player)
                    set Closed += 1
                McpOk("closed {Closed}")
        else:
            McpFail("unknown_tool", Tool)

    # Every entity in the world that carries screens (player_widget_component subclasses), with the name MCP addresses it by
    FindScreens<private>(Inbox:mcp_inbox_component)<transacts>:[]mcp_widget_screen =
        if (World := Entity.GetSimulationEntity[]):
            var Seen:[]entity = array{}
            var Out:[]mcp_widget_screen = array{}
            for (Widget : World.FindDescendantComponents(player_widget_component)):
                Owner := Widget.Entity
                Known := for (Each : Seen, Each = Owner):
                    Each
                if (Known.Length = 0):
                    set Seen += array{Owner}
                    set Out += array{MakeScreen(Inbox, Owner)}
            Out
        else:
            array{}

    MakeScreen<private>(Inbox:mcp_inbox_component, Owner:entity)<transacts>:mcp_widget_screen =
        Widgets := Owner.GetPlayerWidgets()
        if (Control := Owner.GetComponent[mcp_widget_control_component]):
            mcp_widget_screen{Entity := Owner, Name := Control.GetScreenName(), Widgets := Widgets, AllowPress := Control.AllowPress, AllowShowHide := Control.AllowShowHide}
        else:
            Named := Owner.GetMcpName()
            mcp_widget_screen{Entity := Owner, Name := if (Named = "") then "#{Inbox.GetHandle(Owner)}" else Named, Widgets := Widgets}

    # The screen the "screen" argument addresses: a name from widget.list, or an entity (id or mcp_name_component name) that carries screens
    FindScreen<private>(Call:mcp_call)<decides><transacts>:mcp_widget_screen =
        Screens := FindScreens(Call.Inbox)
        Key := Call.GetStringOr("screen", "")
        ByName := for (Screen : Screens, Key <> "", Screen.Name = Key):
            Screen
        if (Found := ByName[0]):
            Found
        else:
            Target := Call.FindEntity["screen"]
            ByEntity := for (Screen : Screens, Screen.Entity = Target):
                Screen
            ByEntity[0]

# One shown screen ({"player","screen","widget","mode","awaiting","buttons"})
ScreenJson<internal>(PlayerIndex:int, ScreenName:string, WidgetIndex:int, Widget:player_widget_component, View:widget_view):string =
    Infos := View.GetActions()
    Buttons := for (Index -> Info : Infos):
        McpObject(array{McpField("id", McpQuote(Info.Id)), McpField("index", "{Index}"), McpField("label", McpQuote(Info.Label)), McpField("enabled", McpLogic(Info.Enabled))})
    McpObject(array{McpField("player", "{PlayerIndex}"), McpField("screen", McpQuote(ScreenName)), McpField("widget", "{WidgetIndex}"),
        McpField("mode", McpQuote(ModeName(Widget.Mode))), McpField("awaiting", if (View.IsAwaitingAction[]) then "true" else "false"), McpField("buttons", McpArray(Buttons))})

ModeName<internal>(Mode:player_widget_mode)<computes>:string =
    case (Mode):
        player_widget_mode.Hud => "Hud"
        player_widget_mode.Menu => "Menu"

AudienceName<internal>(Audience:player_widget_audience)<computes>:string =
    case (Audience):
        player_widget_audience.Everyone => "Everyone"
        player_widget_audience.Chosen => "Chosen"

# Maps a PerformAction result to a reply error code
ActionResultName<internal>(Result:widget_action_result)<computes>:string =
    case (Result):
        widget_action_result.Performed => "pressed"
        widget_action_result.NotShown => "not_shown"
        widget_action_result.NoAction => "no_button"
        widget_action_result.Disabled => "disabled"
