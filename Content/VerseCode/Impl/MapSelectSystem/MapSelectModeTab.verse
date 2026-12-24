using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /UnrealEngine.com/Temporary/UI }
using { /Fortnite.com/UI }
using { Library.SceneGraphSystem }
using { Library.WidgetSystem }
using { UiSystem }
using { MapSelectSystem.TooltipKit }

# What it does: the tab of one extra game mode in the lobby menu (first use: Tag). Shows what the mode is, the choices a player can make
#   before playing (groups of options such as the rule and the difficulty; one option per group is selected), and one "Play" button per map
#   of that mode (course_map_component.Mode = Mode). Pressing Play sends the player there the same way a stage row does
#   (map_select_component.ChooseMap); the mode's own rules run on that map and read the player's choices from here (GetChoiceName)
# Placement: a direct child of the menu's entity (the lobby); the menu (map_select_component) is on the parent
# Choices: three lists describe them. OptionGroups names the groups; OptionNames lists every option; OptionGroupOf says, for each option,
#   which group it belongs to (position in OptionGroups); OptionDefaults gives each group's starting option (position within the group)
# Action names: "mode:<MapId>" for Play, "opt:<group>:<option>" for a choice
# From outside: Entity.FindModeTab[Mode], then GetChoiceName(Agent, GroupName)
map_select_mode_tab_component<public> := class<final_super>(component, ui_menu_tab):

    # The game mode whose maps this tab offers. Default tag
    @editable:
        ToolTip := ModeTabModeToolTip
        Categories := array{MapSelectCategory}
    Mode<public>:string = MapSelectTagMode
    # Text on the tab. Default Tag
    @editable:
        ToolTip := ModeTabTitleToolTip
        Categories := array{MapSelectCategory}
    TabTitle<public>:string = ThemeModeTabTitleText
    # What the mode is, shown on the tab's page
    @editable:
        ToolTip := ModeTabDescriptionToolTip
        Categories := array{MapSelectCategory}
    Description<public>:string = ThemeModeTabDescriptionText
    # Position in the tab bar. Default 20
    @editable:
        ToolTip := ModeTabOrderToolTip
        Categories := array{MapSelectCategory}
    TabOrder<public>:int = 20
    # Names of the choice groups, in the order shown
    @editable:
        ToolTip := ModeTabOptionGroupsToolTip
        Categories := array{MapSelectCategory}
    OptionGroups<public>:[]string = ThemeModeOptionGroups
    # Every option of every group
    @editable:
        ToolTip := ModeTabOptionNamesToolTip
        Categories := array{MapSelectCategory}
    OptionNames<public>:[]string = ThemeModeOptionNames
    # For each option, the group it belongs to (position in OptionGroups, from 0)
    @editable:
        ToolTip := ModeTabOptionGroupOfToolTip
        Categories := array{MapSelectCategory}
    OptionGroupOf<public>:[]int = array{0, 0, 0, 1, 1, 1, 2, 2, 3, 3, 3}
    # For each group, the option selected at first (position within the group, from 0)
    @editable:
        ToolTip := ModeTabOptionDefaultsToolTip
        Categories := array{MapSelectCategory}
    OptionDefaults<public>:[]int = array{0, 1, 0, 0}
    # One line per option explaining it, shown under the groups for the selected ones (same order as OptionNames; may be shorter)
    @editable:
        ToolTip := ModeTabOptionHintsToolTip
        Categories := array{MapSelectCategory}
    OptionHints<public>:[]string = ThemeModeOptionHints

    # Each player's selected option name per group (same order as OptionGroups)
    var<private> Chosen:[agent][]string = map{}

    GetTabId<override>()<transacts>:string = "mode_{Mode}"
    GetTabTitle<override>()<transacts>:string = TabTitle
    GetTabOrder<override>()<transacts>:int = TabOrder

    # The options of the group at GroupIndex, in order
    GetOptions<public>(GroupIndex:int)<transacts>:[]string =
        for (Index -> Name : OptionNames, OptionGroupOf[Index] = GroupIndex):
            Name

    # The option Agent has selected in the group called GroupName (the group's default until they choose). Empty if there is no such group
    GetChoiceName<public>(Agent:agent, GroupName:string)<transacts>:string =
        Found := for (Index -> Name : OptionGroups, Name = GroupName):
            Index
        if (GroupIndex := Found[0]):
            if (Picked := Chosen[Agent][GroupIndex], Picked <> ""):
                Picked
            else if (Default := GetOptions(GroupIndex)[if (Position := OptionDefaults[GroupIndex]) then Position else 0]):
                Default
            else:
                ""
        else:
            ""

    # Selects Option for Agent in the group at GroupIndex
    SetChoice<public>(Agent:agent, GroupIndex:int, Option:string):void =
        var Mine:[]string = for (Index -> Name : OptionGroups) { if (Old := Chosen[Agent][Index]) then Old else "" }
        if (set Mine[GroupIndex] = Option) {}
        if (set Chosen[Agent] = Mine) {}

    MaxOptionCount<private>()<transacts>:int =
        var Most:int = 0
        for (GroupIndex -> GroupName : OptionGroups):
            set Most = Max(Most, GetOptions(GroupIndex).Length)
        Most

    FindMenu<private>()<decides><transacts>:map_select_component =
        Entity.GetParent[].GetComponent[map_select_component]

    BuildTab<override>(View:widget_view, Root:canvas):ui_menu_tab_page =
        Agent:agent = View.Player
        Builder := map_select_page_builder{View := View}
        PageX := ThemeTabPageX()
        Builder.AddAt(MakePanel(MakeStyledText(StringToMessage(Description), ThemeHintText()), ThemePanelColor(), ThemePanelOpacity(), ThemeHintPanelPaddingPx()), PageX, ThemeModeDescriptionY())
        # One row per group: its name, then its options (the selected one lit)
        var Rows:[]widget = array{}
        var Hints:[]widget = array{}
        for (GroupIndex -> GroupName : OptionGroups):
            Selected := GetChoiceName(Agent, GroupName)
            var Line:[]widget = array{MakeRowLabel(GroupName, ThemeHintText(), ThemeModeGroupLabelWidthPx(), ThemeModeOptionHeightPx())}
            for (Option : GetOptions(GroupIndex)):
                Made := Builder.MakeButton("{ModeOptionPrefix}{GroupName}:{Option}", Option, ThemeModeOptionWidthPx(), ThemeModeOptionHeightPx(), logic{Option = Selected})
                set Line += array{Made.Button}
            # Groups with fewer options are filled up with empty boxes, so every row is as wide as the longest one
            for (Missing := GetOptions(GroupIndex).Length..MaxOptionCount() - 1):
                set Line += array{MakeRowLabel("", ThemeHintText(), ThemeModeOptionWidthPx(), ThemeModeOptionHeightPx())}
            set Rows += array{MakeStack(Line, orientation.Horizontal, ThemeModeOptionGapPx())}
            Found := for (Index -> Name : OptionNames, Name = Selected, OptionGroupOf[Index] = GroupIndex, Hint := OptionHints[Index]):
                Hint
            if (Hint := Found[0]):
                set Hints += array{MakeStyledText(StringToMessage(Hint), ThemeHintText())}
        if (Rows.Length > 0):
            Builder.AddAt(MakeStack(Rows, orientation.Vertical, ThemeModeGroupGapPx()), PageX, ThemeModeOptionsY())
        if (Hints.Length > 0):
            Builder.AddAt(MakePanel(MakeStack(Hints, orientation.Vertical, ThemeModeHintGapPx()), ThemePanelColor(), ThemePanelOpacity(), ThemeModeHintPanelPaddingPx()), PageX, ThemeModeHintsY())
        # One Play button per map of the mode
        Maps := if (Menu := FindMenu[]) then Menu.GetModeMaps(Mode) else array{}
        var Buttons:[]widget = array{}
        for (CourseMap : Maps):
            Made := Builder.MakeButton("{ModeActionPrefix}{CourseMap.MapId}", ThemeModePlayText(CourseMap.GetName()), ThemeModePlayWidthPx(), ThemeModePlayHeightPx(), false)
            set Buttons += array{Made.Button}
        if (Buttons.Length = 0):
            Builder.AddAt(MakeStyledText(StringToMessage(ThemeModeNoMapText), ThemeHintText()), PageX, ThemeModePlayY())
        else:
            Builder.AddAt(MakeStack(Buttons, orientation.Vertical, ThemeModePlayGapPx()), PageX, ThemeModePlayY())
        Builder.Finish(Root)

    OnTabAction<override>(View:widget_view, ActionId:string)<suspends>:ui_menu_tab_result =
        # A choice
        Picked := for (GroupIndex -> GroupName : OptionGroups, Option : GetOptions(GroupIndex), ActionId = "{ModeOptionPrefix}{GroupName}:{Option}"):
            (GroupIndex, Option)
        if (Choice := Picked[0]):
            SetChoice(View.Player, Choice(0), Choice(1))
            return ui_menu_tab_result.Rebuild
        # Play
        if (Menu := FindMenu[]):
            Maps := for (CourseMap : Menu.GetModeMaps(Mode), ActionId = "{ModeActionPrefix}{CourseMap.MapId}"):
                CourseMap
            if (CourseMap := Maps[0]):
                Sent := Menu.ChooseMap(View.Player, CourseMap)
                if (Sent?):
                    # Back on the stage list the next time the menu opens; close once the game has moved the player
                    Menu.SetTabFor(View.Player, "")
                    Menu.AwaitLeftLobby(View.Player)
                    return ui_menu_tab_result.Close
        ui_menu_tab_result.None

# The tab of the game mode called ModeName anywhere in the world. Fails if there is none
(InEntity:entity).FindModeTab<public>(ModeName:string)<decides><transacts>:map_select_mode_tab_component =
    Root := InEntity.GetSimulationEntity[]
    Found := for (Tab : Root.FindDescendantComponents(map_select_mode_tab_component), Tab.Mode = ModeName):
        Tab
    Found[0]

# The Mode value of tag maps (course_map_component.Mode); the mode's own rules (run by the game flow) use the same name
MapSelectTagMode<public>:string = "tag"

# Mode tab action names: Play = this prefix + the MapId; a choice = the option prefix + "<group>:<option>"
ModeActionPrefix<public>:string = "mode:"
ModeOptionPrefix<public>:string = "opt:"
