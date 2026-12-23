using { /UnrealEngine.com/Temporary/UI }
using { Library.WidgetSystem }

# What a tab asks the menu to do after one of its actions
ui_menu_tab_result<public> := enum:
    # Nothing
    None
    # Build this tab's page again (something it shows changed)
    Rebuild
    # Close the menu (the tab started something that takes the player elsewhere)
    Close

# What a tab put on the menu's canvas: the widgets (so the menu can take them off again) and the action names it bound (so the menu can unbind them)
ui_menu_tab_page<public> := class:
    Widgets<public>:[]widget = array{}
    ActionIds<public>:[]string = array{}

# A tab of the lobby menu besides the stage list (collection, another game mode, settings, ...). Implemented by a component on the menu's
#   entity or one of its direct children; the menu (map_select_component) finds every implementation, shows a tab bar and hands the page area over.
#   The menu only knows this interface, so adding a tab needs no change to the menu
ui_menu_tab<public> := interface:
    # Name of the tab in action names ("tab:<id>") and for remembering the player's current tab. Unique among the tabs; not "stages"
    GetTabId<public>()<transacts>:string
    # Text on the tab
    GetTabTitle<public>()<transacts>:string
    # Position in the tab bar (ascending; the stage list is always first)
    GetTabOrder<public>()<transacts>:int
    # Fills Root with this tab's page for View.Player: add widgets as canvas slots, bind actions with View.BindAction, and return both
    BuildTab<public>(View:widget_view, Root:canvas):ui_menu_tab_page
    # One of this tab's actions fired
    OnTabAction<public>(View:widget_view, ActionId:string)<suspends>:ui_menu_tab_result
