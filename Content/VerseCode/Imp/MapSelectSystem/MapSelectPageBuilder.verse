using { /Verse.org/Simulation }
using { /UnrealEngine.com/Temporary/UI }
using { /Fortnite.com/UI }
using { Library.WidgetSystem }
using { UiSystem }

# What it does: collects what one page of the lobby menu puts on the screen, so every page is built the same way:
#   widgets placed at a screen ratio (AddAt), flat buttons bound to an action (MakeButton: made, lit or tracked for the highlight, bound,
#   id remembered), other bindings (Bind / BindText). At the end the slots go onto the canvas and the result is handed over as a
#   ui_menu_tab_page (the widgets and action ids, so the menu can take the page out again)
# Placement: code only (used by the stage list, the tab bar, the tabs and the 3D map's panel)
# Usage: Builder := map_select_page_builder{View := View}, AddAt / MakeButton / Bind ..., then Builder.Finish(Root)
#   (or AddTo -> StartHighlights -> MakePage one by one when something has to happen in between, such as setting the focus)
map_select_page_builder<public> := class<internal>:
    # The screen the page is built for (actions are bound on it)
    View<public>:widget_view

    var<private> Slots:[]canvas_slot = array{}
    var<private> ActionIds:[]string = array{}
    # Buttons whose highlight follows the mouse / gamepad focus once StartHighlights is called
    var<private> Tracked:[]map_select_flat_button = array{}

    # Places Widget centered at screen ratio (XRatio, YRatio), sized to its content
    AddAt<public>(Widget:widget, XRatio:float, YRatio:float):void =
        set Slots += array{MakeScreenSlot(Widget, XRatio, YRatio)}

    # Binds Button to the action ActionId (Label is its text in the action list) and remembers the id
    Bind<public>(ActionId:string, Button:button, Label:string):void =
        View.BindAction(ActionId, Button, ?Label := Label)
        set ActionIds += array{ActionId}

    # Same, for a button that carries its own text
    BindText<public>(ActionId:string, Button:text_button_base):void =
        View.BindAction(ActionId, Button)
        set ActionIds += array{ActionId}

    # A flat button with Text (WidthPx x HeightPx) bound to the action ActionId. Selected = it shows the current choice and stays lit;
    #   otherwise it lights up under the mouse / gamepad focus (from StartHighlights on). Place it yourself (AddAt, or inside a stack)
    MakeButton<public>(ActionId:string, Text:string, WidthPx:float, HeightPx:float, Selected:logic):map_select_flat_button =
        Made := MakeFlatButton(Text, WidthPx, HeightPx)
        if (Selected?):
            Made.SetHighlighted(true)
        else:
            set Tracked += array{Made}
        Bind(ActionId, Made.Button, Made.Label)
        Made

    # Puts everything placed so far onto Root
    AddTo<public>(Root:canvas):void =
        for (Slot : Slots):
            Root.AddWidget(Slot)

    # Starts following the highlight of the buttons made so far (until the screen closes)
    StartHighlights<public>():void =
        for (Each : Tracked):
            spawn{Each.TrackHighlight(View)}
        set Tracked = array{}

    # What was placed and bound so far, for taking the page out again
    MakePage<public>():ui_menu_tab_page =
        ui_menu_tab_page{Widgets := for (Slot : Slots) { Slot.Widget }, ActionIds := ActionIds}

    # The usual ending: onto Root, highlights on, and the page
    Finish<public>(Root:canvas):ui_menu_tab_page =
        AddTo(Root)
        StartHighlights()
        MakePage()
