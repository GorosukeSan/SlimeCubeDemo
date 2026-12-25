using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/Colors }
using { /UnrealEngine.com/Temporary/UI }
using { /UnrealEngine.com/Temporary/SpatialMath }
using { /Fortnite.com/UI }
using { Library.PlayerSystem }
using { Library.WidgetSystem }
using { CoreSystem }
using { UiSystem }
using { CourseSystem }
using { MapSelectSystem.TooltipKit }
using { CoreSystem.TagKit }

# What it does: the lobby stage select menu (derived from WidgetSystem's player_widget_component. Mode = Menu, Audience = Chosen). Shows the stages as a vertical list of rows
#   Each time it opens, it builds the map list from the course_map_tag entities in the world (the map roots). Row contents (name, description, difficulty badge, thumbnail, color, order) come from the map root's card_info_component (nothing is stored here)
#   The right side of a row shows the player's best time (from the record owner course_record_component; "No Record" if none yet). If the map's card_info_component has a Subtitle, it is shown before the record
#   A row under the mouse or with gamepad focus gets a yellow frame. Looks (colors, sizes, wording) come from MapSelectTheme.verse and MapSelectStageList.verse. Adding maps needs no code change
#   When a core_in_lobby_tag player picks a row, it lights up (the others dim), ChosenEvent fires (the game flow listening to it covers the screen and starts the stage), and the menu closes once the lobby state is removed
#   If closed without picking, it reopens after ReopenSeconds while the player is still in the lobby
#   One page holds the theme's ThemeStageRowsPerPage rows. Beyond that, Prev / Next (button ids prev / next) turn the page. The page is remembered per player
#   A map that is not unlocked yet (course_map_component.RequiresMapId; decided by IsUnlocked of the record owner course_record_component) becomes a row that cannot be pressed and shows "Clear ... to unlock"
#   If a map_view_extension implementation (the 3D map) is found, a "3D Map" button (id map3d) is shown at the bottom right. Pressing it closes the list and opens the 3D map
#   Extra tabs: every ui_menu_tab implementation on this entity or a direct child gets a button in a tab bar at the top (ids tab:<tab id>; the stage list is tab:stages)
# Placement: the lobby entity (Lobby)
# When: the game flow shows it with OpenFor to players who enter the lobby
# Events: ChosenEvent (player who picked, map)
# Tags: checks core_in_lobby_tag on the player who pressed. Finds the maps by course_map_tag
# From outside: OpenFor / GetMaps / GetModeMaps / MakeMapCard / FindMap / IsCleared / IsUnlockedFor / ChooseMap (the 3D map and the mode tabs pick with the same check) /
#   AwaitLeftLobby / GetPageSize / GetPageFor / FindMapView / FindTabs / FindCurrentTab / SetTabFor
# Action names (widget_view.BindAction): rows use the map's MapId, paging prev / next, 3D map map3d, tab bar tab:<tab id>. Code can trigger the same names (View.PerformAction; tests, MCP)
# Requires: one player_manager_component in the scope (or the world if there is none) (a WidgetSystem requirement; put it on the game root)
map_select_component<public> := class<final_super>(player_widget_component):

    Mode<override>:player_widget_mode = player_widget_mode.Menu
    Audience<override>:player_widget_audience = player_widget_audience.Chosen
    ZOrder<override>:int = 1000

    # Menu heading. Hidden if empty
    @editable:
        ToolTip := MapSelectTitleToolTip
        Categories := array{MapSelectCategory}
    Title<public>:string = ThemeMapSelectTitleText
    # Text shown when there are no maps at all
    @editable:
        ToolTip := MapSelectEmptyTextToolTip
        Categories := array{MapSelectCategory}
    EmptyText<public>:string = ThemeMapSelectEmptyText
    # Seconds until the menu reopens after being closed without picking (only for players still in the lobby). Default 0.5
    @editable_number(float):
        ToolTip := MapSelectReopenToolTip
        Categories := array{MapSelectCategory}
        MinValue := option{0.0}
        MaxValue := option{60.0}
    ReopenSeconds<public>:float = 0.5
    # Position of the list (horizontal screen ratio, 0.0 to 1.0). Default 0.5
    @editable_number(float):
        ToolTip := MapSelectPositionXToolTip
        Categories := array{MapSelectCategory}
        MinValue := option{0.0}
        MaxValue := option{1.0}
    PositionXRatio<public>:float = 0.5
    # Position of the list (vertical screen ratio, 0.0 to 1.0). Default 0.5
    @editable_number(float):
        ToolTip := MapSelectPositionYToolTip
        Categories := array{MapSelectCategory}
        MinValue := option{0.0}
        MaxValue := option{1.0}
    PositionYRatio<public>:float = 0.5

    # Seconds from lighting up the picked row until the pick is notified. Default 0.25
    @editable_number(float):
        ToolTip := MapSelectChosenToolTip
        Categories := array{MapSelectCategory}
        MinValue := option{0.0}
        MaxValue := option{5.0}
    ChosenSeconds<public>:float = 0.25
    # Longest time in seconds to wait, after notifying, for the game root to cover the screen and remove the lobby state. Default 3
    @editable_number(float):
        ToolTip := MapSelectCloseTimeoutToolTip
        Categories := array{MapSelectCategory}
        MinValue := option{0.0}
        MaxValue := option{30.0}
    CloseTimeoutSeconds<public>:float = 3.0

    # Current tab per player ("" or missing = the stage list; otherwise a ui_menu_tab's GetTabId)
    var<private> Tabs:[agent]string = map{}
    # Current page per player (from 0). Reopening shows the same page
    var<private> Pages:[agent]int = map{}

    ChosenEventInternal<private><final>:event(tuple(agent, course_map_component)) = event(tuple(agent, course_map_component)){}

    # Fires with (player, map) each time a core_in_lobby_tag player picks a map (Await / Subscribe it; it cannot be signaled from outside)
    ChosenEvent<public><final>:listenable(tuple(agent, course_map_component)) = MakeProxyListenable(ChosenEventInternal)

    # Shows the menu to Agent (same as ShowFor)
    OpenFor<public>(Agent:agent):void =
        ShowFor(Agent)

    # The normal courses in the current world (course_map_component.Mode empty), by ascending card Order
    GetMaps<public>()<transacts>:[]course_map_component =
        GetModeMaps("")

    # The maps of one game mode (course_map_component.Mode = ModeName), by ascending card Order
    GetModeMaps<public>(ModeName:string)<transacts>:[]course_map_component =
        Found := for (Tagged : Entity.FindWorldTagged(course_map_tag), CourseMap := Tagged.GetComponent[course_map_component], CourseMap.Mode = ModeName):
            CourseMap
        SortMaps(Found)

    # Contents of CourseMap as shown to Agent (built from the map's card_info_component, with the player's record added to Subtitle. Id is the MapId)
    #   If not unlocked yet (IsUnlocked of the record owner course_record_component), it cannot be pressed (Enabled = false) and Subtitle becomes "Clear ... to unlock"
    MakeMapCard<public>(Agent:agent, CourseMap:course_map_component)<transacts>:widget_card =
        Base := if (Info := CourseMap.FindCardInfo[]) then Info.GetCard(CourseMap.MapId) else widget_card{Id := CourseMap.MapId, Title := CourseMap.MapId}
        if (not IsUnlockedFor[Agent, CourseMap]):
            Required := if (RequiredMap := FindMap[CourseMap.RequiresMapId]) then RequiredMap.GetName() else CourseMap.RequiresMapId
            return Base.WithSubtitle(ThemeLockedText(Required)).WithEnabled(false)
        Time := if (Found := Entity.FindCourseRecord[], Best := Found.GetBestSeconds[Agent, CourseMap.MapId]) then ThemeBestText(Best) else ThemeNoRecordText
        # Missions: one star each, filled when achieved (asks the record owner). Not shown until they are open (the stage cleared once)
        var Stars:string = ""
        for (Mission : CourseMap.GetMissions(), Entity.FindCourseRecord[].AreMissionsOpen[Agent, CourseMap.MapId]):
            Done := logic{Found := Entity.FindCourseRecord[], Found.IsMissionAchieved[Agent, CourseMap.MapId, Mission]}
            set Stars = "{Stars}{if (Done?) then ThemeMissionDoneMark else ThemeMissionOpenMark}"
        Record := if (Stars = "") then Time else "{Stars}  {Time}"
        Base.WithSubtitle(if (Base.Subtitle = "") then Record else "{Base.Subtitle}  /  {Record}")

    # The map with this MapId. Fails if there is none
    FindMap<public>(Id:string)<decides><transacts>:course_map_component =
        Found := for (CourseMap : GetMaps(), CourseMap.MapId = Id):
            CourseMap
        Found[0]

    # Succeeds if Agent has cleared CourseMap (the record owner has a best time)
    IsCleared<public>(Agent:agent, CourseMap:course_map_component)<decides><transacts>:void =
        Entity.FindCourseRecord[].IsCleared[Agent, CourseMap.MapId]

    # Succeeds if Agent can pick CourseMap (IsUnlocked of the record owner course_record_component; selectable if there is no record owner)
    IsUnlockedFor<public>(Agent:agent, CourseMap:course_map_component)<decides><transacts>:void =
        not IsLockedFor[Agent, CourseMap]

    # Number of rows per page (the theme's ThemeStageRowsPerPage)
    GetPageSize<public>()<transacts>:int =
        Max(ThemeStageRowsPerPage(), 1)

    # Page Agent is currently viewing (from 0)
    GetPageFor<public>(Agent:agent)<transacts>:int =
        if (Page := Pages[Agent]) then Page else 0

    # The 3D map for this entity (a map_view_extension implementation). Fails if there is none
    #   Searched on the same entity and on direct child entities (the 3D map is also a player_widget_component, so it cannot share the entity; it goes on the child Lobby_Map3D)
    FindMapView<public>()<decides><transacts>:map_view_extension =
        Here := for (Each : Entity.GetComponents(), View := map_view_extension[Each]):
            View
        Below := for (Child : Entity.GetEntities(), Each : Child.GetComponents(), View := map_view_extension[Each]):
            View
        (Here + Below)[0]

    # Notifies via ChosenEvent that Agent starts playing CourseMap (the listening game flow starts it) (only for a core_in_lobby_tag player and an unlocked map). Returns true if sent
    #   Called by the list rows and by "Play" on the 3D map. Closing the screen is up to the caller (after waiting for the game root to cover the screen and remove the lobby state)
    ChooseMap<public>(Agent:agent, CourseMap:course_map_component):logic =
        if (not Agent.HasPlayerTag[core_in_lobby_tag] or not IsUnlockedFor[Agent, CourseMap]):
            return false
        ChosenEventInternal.Signal((Agent, CourseMap))
        true

    # Waits until Agent's lobby state (core_in_lobby_tag) is removed (until the game root covers the screen and moves the player to the stage). Gives up after CloseTimeoutSeconds
    AwaitLeftLobby<public>(Agent:agent)<suspends>:void =
        race:
            Sleep(CloseTimeoutSeconds)
            Agent.AwaitPlayerTag(core_in_lobby_tag, false, 0.0)

    CreateWidget<override>(View:widget_view):widget =
        Root := canvas{}
        # Background (full screen, at the very back). Placed once; pages are swapped in front of it
        Root.AddWidget(MakeFullScreenSlot(MakeSpaceBackground()))
        First := BuildPage(View, Root)
        spawn{RunChoice(View, Root, First)}
        Root

    # Fills Root with the current page for View.Player (the tab bar, then the extra tab they are on or the stage list) and binds the actions.
    #   Returns what it added, so the page can be taken out again (ClearPage) without closing the screen
    BuildPage<private>(View:widget_view, Root:canvas):map_select_page =
        TabBar := BuildTabBar(View, Root)
        Page := if (Tab := FindCurrentTab[View.Player]):
            Made := Tab.BuildTab(View, Root)
            map_select_page{Rows := array{}, MapList := array{}, Widgets := Made.Widgets, ActionIds := Made.ActionIds}
        else:
            BuildStageList(View, Root)
        map_select_page{Rows := Page.Rows, MapList := Page.MapList, Widgets := TabBar.Widgets + Page.Widgets, ActionIds := TabBar.ActionIds + Page.ActionIds}

    # The stage list's current page: heading, rows, paging, hint and the 3D map button
    BuildStageList<private>(View:widget_view, Root:canvas):map_select_page =
        AllMaps := GetMaps()
        PageSize := GetPageSize()
        PageCount := if (Count := Quotient[AllMaps.Length + PageSize - 1, PageSize]) then Max(Count, 1) else 1
        Page := Clamp(GetPageFor(View.Player), 0, PageCount - 1)
        if (set Pages[View.Player] = Page) {}
        First := Page * PageSize
        # List only the maps of this page (button numbers are numbers within the page)
        MapList := for (Index -> CourseMap : AllMaps, Index >= First, Index < First + PageSize):
            CourseMap
        Rows := for (CourseMap : MapList):
            MakeStageRow(MakeMapCard(View.Player, CourseMap))
        # Top and bottom edges of the list (screen ratio). The heading goes above; paging and the hint go below
        #   With several pages the layout is that of a full page whatever this page holds: the heading, the paging buttons and the hint
        #   stay where they are when the last page has fewer rows, and the rows start at the same top edge
        Edges := StageRowListEdges(if (PageCount > 1) then PageSize else Rows.Length, PositionYRatio)
        TopY := Edges(0)
        BottomY := Edges(1)
        Builder := map_select_page_builder{View := View}
        if (Title <> ""):
            Builder.AddAt(MakeStyledText(StringToMessage(Title), ThemeHeadingText()), PositionXRatio, Max(TopY - ThemeListTitleGapY(), ThemeListTitleMinY()))
        if (MapList.Length = 0):
            Builder.AddAt(MakeHintPanel(EmptyText), PositionXRatio, PositionYRatio)
        else:
            RowsEdges := StageRowListEdges(Rows.Length, PositionYRatio)
            Builder.AddAt(MakeStageRowList(Rows), PositionXRatio, PositionYRatio + (TopY - RowsEdges(0)))
        NavY := Min(BottomY + ThemePageNavGapY(), ThemePageNavMaxY())
        var Nav:?map_select_nav = false
        if (PageCount > 1):
            Added := AddPageNav(Builder, Page, PageCount, NavY)
            set Nav = option{Added}
        HintY := if (PageCount > 1) then NavY + ThemeListHintAfterNavGapY() else BottomY + ThemeListHintGapY()
        Builder.AddAt(MakeHintPanel(ThemeMapSelectHintText), PositionXRatio, Min(HintY, ThemeListHintMaxY()))
        # 3D map button (bottom right; only when a 3D map is found)
        var MapViewButton:?map_select_flat_button = false
        if (FindMapView[]):
            Made := Builder.MakeButton(MapSelectMapViewAction, ThemeMap3DButtonText, ThemeCornerButtonWidthPx(), ThemeCornerButtonHeightPx(), false)
            Builder.AddAt(Made.Button, ThemeCornerButtonX(), ThemeCornerButtonY())
            set MapViewButton = option{Made}
        Builder.AddTo(Root)
        FocusFirst(View, Rows, Nav, MapViewButton)
        # Highlight (mouse hover / gamepad focus), started after the focus is set: the rows, then the 3D map button
        for (Row : Rows):
            spawn{Row.TrackHighlight(View)}
        Builder.StartHighlights()
        # A row's action name is the map's MapId (rows that cannot be pressed have a disabled Button, so they never fire)
        for (Row : Rows):
            Builder.Bind(Row.Card.Id, Row.Button, Row.Card.Title)
        Body := Builder.MakePage()
        map_select_page{Rows := Rows, MapList := MapList, Widgets := Body.Widgets, ActionIds := Body.ActionIds}

    # A line of text on a panel (the hint, and the text shown when there are no maps)
    MakeHintPanel<private>(Text:string):widget =
        MakePanel(MakeStyledText(StringToMessage(Text), ThemeHintText()), ThemePanelColor(), ThemePanelOpacity(), ThemeHintPanelPaddingPx())

    # Prev, the page number and Next at vertical screen ratio NavY
    AddPageNav<private>(Builder:map_select_page_builder, Page:int, PageCount:int, NavY:float):map_select_nav =
        Prev := button_quiet{DefaultText := StringToMessage(ThemePagePrevText)}
        Next := button_quiet{DefaultText := StringToMessage(ThemePageNextText)}
        Prev.SetEnabled(logic{Page > 0})
        Next.SetEnabled(logic{Page < PageCount - 1})
        # The page number sits in a box of a fixed width, so the two buttons do not move sideways as the number changes
        Label := MakeCenteredLabel(ThemePageText(Page + 1, PageCount), ThemeHintText(), ThemePageLabelWidthPx(), ThemePageLabelHeightPx())
        Builder.AddAt(MakeStack(array{Prev, Label, Next}, orientation.Horizontal, ThemePageNavSpacingPx()), PositionXRatio, NavY)
        Builder.BindText(MapSelectPrevAction, Prev)
        Builder.BindText(MapSelectNextAction, Next)
        map_select_nav{Prev := Prev, Next := Next}

    # Focus goes to the first pressable row (otherwise paging, then the 3D map button).
    #   SetDefaultFocus covers the first page (applied right after showing); Focus covers a page swapped in while shown
    FocusFirst<private>(View:widget_view, Rows:[]map_select_stage_row, Nav:?map_select_nav, MapViewButton:?map_select_flat_button):void =
        var Target:?widget = false
        for (Row : Rows, Row.Card.Enabled?, not Target?):
            set Target = option{Row.Button}
        if (not Target?, Found := Nav?):
            set Target = option{Found.Next}
        if (not Target?, Found := MapViewButton?):
            set Target = option{Found.Button}
        if (Found := Target?):
            View.SetDefaultFocus(Found)
            View.Focus(Found)

    # The extra tabs (ui_menu_tab implementations on this entity or a direct child), in tab order
    FindTabs<public>()<transacts>:[]ui_menu_tab =
        Here := for (Each : Entity.GetComponents(), Tab := ui_menu_tab[Each]):
            Tab
        Below := for (Child : Entity.GetEntities(), Each : Child.GetComponents(), Tab := ui_menu_tab[Each]):
            Tab
        Found := Here + Below
        Orders := for (Tab : Found):
            Tab.GetTabOrder()
        for (Index : AscendingIndices(Orders), Tab := Found[Index]):
            Tab

    # The extra tab Agent is on. Fails on the stage list
    FindCurrentTab<public>(Agent:agent)<decides><transacts>:ui_menu_tab =
        Id := Tabs[Agent]
        Id <> ""
        Found := for (Tab : FindTabs(), Tab.GetTabId() = Id):
            Tab
        Found[0]

    # Shows Agent this tab the next time a page is built ("" = the stage list)
    SetTabFor<public>(Agent:agent, TabId:string):void =
        if (set Tabs[Agent] = TabId) {}

    # The tab bar (only when there is at least one extra tab): "Stages" and one button per tab; the current one is lit. Action names are tab:<id>
    BuildTabBar<private>(View:widget_view, Root:canvas):ui_menu_tab_page =
        Extra := FindTabs()
        if (Extra.Length = 0):
            return ui_menu_tab_page{}
        Current := if (Tab := FindCurrentTab[View.Player]) then Tab.GetTabId() else MapSelectStagesTab
        Entries := array{(MapSelectStagesTab, ThemeTabStagesText)} + for (Tab : Extra) { (Tab.GetTabId(), Tab.GetTabTitle()) }
        Builder := map_select_page_builder{View := View}
        var Buttons:[]widget = array{}
        for (Entry : Entries):
            Made := Builder.MakeButton("{MapSelectTabActionPrefix}{Entry(0)}", Entry(1), ThemeTabWidthPx(), ThemeTabHeightPx(), logic{Entry(0) = Current})
            set Buttons += array{Made.Button}
        Builder.AddAt(MakeStack(Buttons, orientation.Horizontal, ThemeTabGapPx()), PositionXRatio, ThemeTabBarY())
        Builder.Finish(Root)

    # The tab id an action name of the tab bar stands for. Fails for other actions
    FindTabOfAction<private>(ActionId:string)<decides><transacts>:string =
        Ids := array{MapSelectStagesTab} + for (Tab : FindTabs()) { Tab.GetTabId() }
        Found := for (Id : Ids, ActionId = "{MapSelectTabActionPrefix}{Id}"):
            Id
        Found[0]

    # Takes a page out of Root again: releases its actions and removes its widgets (the screen itself stays up)
    ClearPage<private>(View:widget_view, Root:canvas, Page:map_select_page):void =
        for (Id : Page.ActionIds):
            View.UnbindAction(Id)
        for (Each : Page.Widgets):
            Root.RemoveWidget(Each)

    # Waits for actions. On picking a map: light up the picked row (dim the others) -> notify (the game flow covers the screen and moves to the stage) -> close once the lobby state is removed
    #   On paging, swap the page inside the same screen (the screen is not closed and reopened: taking a widget off the player's UI and
    #   adding it again recentres the mouse cursor). On 3D map, close the list and open the 3D map. If closed without picking, reopen for players still in the lobby
    RunChoice<private>(View:widget_view, Root:canvas, FirstPage:map_select_page)<suspends>:void =
        Agent:agent = View.Player
        var Current:map_select_page = FirstPage
        loop:
            Next := View.AwaitAction()
            if (Action := Next?):
                if (Action.Id = MapSelectMapViewAction):
                    View.Close()
                    OpenMapView(Agent)
                    return
                if (TabId := FindTabOfAction[Action.Id]):
                    SetTabFor(Agent, if (TabId = MapSelectStagesTab) then "" else TabId)
                    set Current = SwapPage(View, Root, Current)
                else if (Tab := FindCurrentTab[Agent]):
                    case (Tab.OnTabAction(View, Action.Id)):
                        ui_menu_tab_result.Rebuild =>
                            set Current = SwapPage(View, Root, Current)
                        ui_menu_tab_result.Close =>
                            View.Close()
                            break
                        _ =>
                            {}
                else if (Action.Id = MapSelectPrevAction):
                    TurnPage(Agent, -1)
                    set Current = SwapPage(View, Root, Current)
                else if (Action.Id = MapSelectNextAction):
                    TurnPage(Agent, 1)
                    set Current = SwapPage(View, Root, Current)
                else if (RowIndex := FindRow[Current, Action.Id]):
                    PlayRow(Agent, Current, RowIndex)
                    View.Close()
                    break
            else:
                break
        ReopenLater(Agent)

    # Replaces the page on the screen with a newly built one
    SwapPage<private>(View:widget_view, Root:canvas, Old:map_select_page):map_select_page =
        ClearPage(View, Root, Old)
        BuildPage(View, Root)

    TurnPage<private>(Agent:agent, Delta:int):void =
        if (set Pages[Agent] = GetPageFor(Agent) + Delta) {}

    # Opens the 3D map for a player in the lobby (the list again if there is no 3D map)
    OpenMapView<private>(Agent:agent):void =
        if (Agent.HasPlayerTag[core_in_lobby_tag]):
            if (Extension := FindMapView[]):
                Extension.OpenMapViewFor(Agent)
            else:
                ShowFor(Agent)

    # The position of the row whose action is ActionId. Fails if it is none of the page's rows
    FindRow<private>(Page:map_select_page, ActionId:string)<decides><transacts>:int =
        Found := for (Index -> Row : Page.Rows, Row.Card.Id = ActionId, Page.MapList[Index]):
            Index
        Found[0]

    # Lights up the picked row, notifies and waits until the player has left the lobby. Does nothing for a player who is not in the lobby
    PlayRow<private>(Agent:agent, Page:map_select_page, PickedIndex:int)<suspends>:void =
        if (Agent.HasPlayerTag[core_in_lobby_tag], CourseMap := Page.MapList[PickedIndex]):
            for (Index -> Row : Page.Rows):
                Row.Button.SetEnabled(false)
                if (Index = PickedIndex):
                    Row.SetChosen()
                else:
                    Row.SetDimmed(ThemeStageRowDimOpacity())
            Sleep(ChosenSeconds)
            # Notify (the game flow puts a cover over this screen) -> return once covered and moved to the stage
            Sent := ChooseMap(Agent, CourseMap)
            if (Sent?):
                AwaitLeftLobby(Agent)

    # Reopens after ReopenSeconds for a player who closed without picking (only while still in the lobby with no other menu or 3D map shown; never competes for the one menu per player)
    ReopenLater<private>(Agent:agent)<suspends>:void =
        Sleep(ReopenSeconds)
        if (Agent.HasPlayerTag[core_in_lobby_tag], not IsShownFor[Agent], not IsOtherMenuShownFor[Agent], not IsMapViewShown[Agent]):
            ShowFor(Agent)

    # Succeeds if the 3D map is shown to Agent
    IsMapViewShown<private>(Agent:agent)<decides><transacts>:void =
        Extension := FindMapView[]
        Extension.IsMapViewShownFor[Agent]

    # Succeeds if Agent cannot pick CourseMap yet (a record owner exists and its IsUnlocked fails)
    IsLockedFor<private>(Agent:agent, CourseMap:course_map_component)<decides><transacts>:void =
        Found := Entity.FindCourseRecord[]
        not Found.IsUnlocked[Agent, CourseMap]

# Sorts MapList by ascending card Order (equal Order keeps the order found. Verse strings have no ordering comparison, so names are not used)
SortMaps<internal>(MapList:[]course_map_component)<transacts>:[]course_map_component =
    Orders := for (CourseMap : MapList):
        CourseMap.GetOrder()
    for (Index : AscendingIndices(Orders), CourseMap := MapList[Index]):
        CourseMap

# The positions of Orders from the smallest value to the largest (insertion sort; equal values keep the order they came in; a few dozen items at most)
#   Usage: Orders := for (Item : Items) { Item.GetOrder() }, then for (Index : AscendingIndices(Orders), Item := Items[Index]) { Item }
AscendingIndices<internal>(Orders:[]int)<transacts>:[]int =
    var Sorted:[]int = array{}
    for (Index -> Order : Orders):
        var Inserted:[]int = array{}
        var Placed:logic = false
        for (Other : Sorted):
            if (not Placed?, Order < Orders[Other]):
                set Inserted += array{Index}
                set Placed = true
            set Inserted += array{Other}
        if (not Placed?):
            set Inserted += array{Index}
        set Sorted = Inserted
    Sorted

# Map select action names (rows use the map's MapId; do not give a map one of these as its MapId)
MapSelectPrevAction<public>:string = "prev"
MapSelectNextAction<public>:string = "next"
MapSelectMapViewAction<public>:string = "map3d"
# Tab bar: action names are this prefix + the tab id; the stage list's id is MapSelectStagesTab
MapSelectTabActionPrefix<public>:string = "tab:"
MapSelectStagesTab<public>:string = "stages"

# One page of the list as it sits on the screen: what was added to the canvas and which actions were bound, so it can be swapped out
map_select_page<internal> := class<internal>:
    Rows:[]map_select_stage_row
    MapList:[]course_map_component
    Widgets:[]widget
    ActionIds:[]string

# Map select paging buttons (made by AddPageNav; used for the initial focus)
map_select_nav<internal> := class<internal>:
    Prev<internal>:button_quiet
    Next<internal>:button_quiet
