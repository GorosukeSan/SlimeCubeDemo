using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/Colors }
using { /UnrealEngine.com/Temporary/UI }
using { /UnrealEngine.com/Temporary/SpatialMath }
using { /Fortnite.com/UI }
using { Library.SceneGraphSystem }
using { Library.WidgetSystem }
using { Library.WidgetSystem.CardKit }
using { Library.CollectionSystem }
using { UiSystem }
using { MapSelectSystem.TooltipKit }

# What it does: the "Collection" tab of the lobby menu. Shows the entries of one category of the collection (the Library's collection_component)
#   as a grid of tiles: unlocked ones by name, locked ones as "???". Pressing a tile shows its card below (picture, name, badge, what it does, description;
#   a locked entry only says how to find it). The count of unlocked entries is shown above the grid
# Placement: a direct child of the menu's entity (the lobby). The collection is found in the scope (FindScopedComponent)
# Action names: one per tile, "collect:<entry id>"
# Notes: one screen holds ThemeCollectionColumns x 3 tiles; with more entries, split them into categories and add one tab component per category
map_select_collection_tab_component<public> := class<final_super>(component, ui_menu_tab):

    # Category of the entries to show (collection_entry_component.Category). Default item
    @editable:
        ToolTip := CollectionTabCategoryToolTip
        Categories := array{MapSelectCategory}
    Category<public>:string = "item"
    # Text on the tab. Default: the theme's ThemeCollectionTabText
    @editable:
        ToolTip := CollectionTabTitleToolTip
        Categories := array{MapSelectCategory}
    TabTitle<public>:string = ""
    # Position in the tab bar. Default 10
    @editable:
        ToolTip := CollectionTabOrderToolTip
        Categories := array{MapSelectCategory}
    TabOrder<public>:int = 10

    # The entry each player is looking at (entry id)
    var<private> Selected:[agent]string = map{}

    GetTabId<override>()<transacts>:string = "collection_{Category}"
    GetTabTitle<override>()<transacts>:string = if (TabTitle <> "") then TabTitle else ThemeCollectionTabText
    GetTabOrder<override>()<transacts>:int = TabOrder

    BuildTab<override>(View:widget_view, Root:canvas):ui_menu_tab_page =
        Agent:agent = View.Player
        Builder := map_select_page_builder{View := View}
        PageX := ThemeTabPageX()
        if (Collection := Entity.FindScopedComponent[collection_component]):
            Entries := Collection.GetEntries(Category)
            Have := Collection.GetUnlockedCount(Agent, Category)
            Builder.AddAt(MakeStyledText(StringToMessage(ThemeCollectionCountText(Have, Entries.Length)), ThemeHintText()), PageX, ThemeCollectionCountY())
            # Grid of tiles, ThemeCollectionColumns per row
            Columns := Max(ThemeCollectionColumns(), 1)
            Gap := ThemeCollectionTileGapPx()
            var RowWidgets:[]widget = array{}
            var Line:[]widget = array{}
            for (Index -> Entry : Entries):
                Unlocked := logic{Collection.IsUnlocked[Agent, Entry.Id]}
                Name := if (Unlocked? or Entry.ShownWhileLocked?) then EntryTitle(Entry) else ThemeCollectionLockedName
                Made := Builder.MakeButton("{CollectionActionPrefix}{Entry.Id}", Name, ThemeCollectionTileWidthPx(), ThemeCollectionTileHeightPx(), logic{Selected[Agent] = Entry.Id})
                set Line += array{Made.Button}
                if (Line.Length >= Columns or Index = Entries.Length - 1):
                    set RowWidgets += array{MakeStack(Line, orientation.Horizontal, Gap)}
                    set Line = array{}
            Builder.AddAt(MakeStack(RowWidgets, orientation.Vertical, Gap), PageX, ThemeCollectionGridY())
            # The card of the entry being looked at (the first one until a tile is pressed)
            Shown := for (Entry : Entries, Selected[Agent] = Entry.Id) { Entry }
            if (Entry := (Shown + Entries)[0]):
                Builder.AddAt(MakeEntryCardPanel(MakeEntryCard(Collection, Agent, Entry), ThemeCollectionCardWidthPx(), ThemeCollectionCardHeightPx()), PageX, ThemeCollectionCardY())
        else:
            Builder.AddAt(MakeStyledText(StringToMessage(ThemeCollectionMissingText), ThemeHintText()), PageX, ThemeCollectionMissingY())
        Builder.Finish(Root)

    OnTabAction<override>(View:widget_view, ActionId:string)<suspends>:ui_menu_tab_result =
        if (Collection := Entity.FindScopedComponent[collection_component]):
            Picked := for (Entry : Collection.GetEntries(Category), ActionId = "{CollectionActionPrefix}{Entry.Id}") { Entry }
            if (Entry := Picked[0]):
                if (set Selected[View.Player] = Entry.Id) {}
                return ui_menu_tab_result.Rebuild
        ui_menu_tab_result.None

    EntryTitle<private>(Entry:collection_entry_component)<transacts>:string =
        if (Info := Entry.FindCardInfo[]) then Info.GetTitle(?Fallback := Entry.Id) else Entry.Id

    # What the card shows: everything once unlocked (Detail as the line under the name); while locked only "???" and the hint
    MakeEntryCard<private>(Collection:collection_component, Agent:agent, Entry:collection_entry_component)<transacts>:widget_card =
        Base := if (Info := Entry.FindCardInfo[]) then Info.GetCard(Entry.Id) else widget_card{Id := Entry.Id, Title := Entry.Id}
        if (Collection.IsUnlocked[Agent, Entry.Id]):
            Base.WithSubtitle(Entry.Detail)
        else if (Entry.ShownWhileLocked?):
            widget_card{Id := Entry.Id, Title := Base.Title, Image := Base.Image, AccentColor := Base.AccentColor, Description := ThemeCollectionLockedDescription, Enabled := false}
        else:
            widget_card{Id := Entry.Id, Title := ThemeCollectionLockedName, AccentColor := ThemeCollectionLockedColor(), Description := ThemeCollectionLockedDescription, Enabled := false}

# Collection tab action names: this prefix + the entry id
CollectionActionPrefix<public>:string = "collect:"
