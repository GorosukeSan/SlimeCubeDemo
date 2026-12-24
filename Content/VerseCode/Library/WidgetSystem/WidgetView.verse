using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /UnrealEngine.com/Temporary/UI }
using { /Fortnite.com/UI }

# The action name the menus of the menu components bind their close button with (starts with "__" so it cannot collide with an item's ID)
WidgetCloseActionId<public>:string = "__close"

# What a bound button stands for, delivered when this person triggers it (AwaitAction / ActionEvent)
widget_action<public> := struct:
    # The name the action was bound with (BindAction). Names say what the button means ("close", "next", an item ID ...), not where it is
    Id<public>:string = ""
    # The text shown for it (the button's own text, or the Label passed when binding; may be empty)
    Label<public>:string = ""
    # A number that came with it (the int of a BindValueEvent source, or the Value passed to PerformAction). 0 when the source carries none
    Value<public>:int = 0

# Role: the view of a widget shown on one person's screen. player_widget_component creates one each time it shows and passes it to CreateWidget (your code does not create it)
#   Has the closed notification (HiddenEvent), notifications forwarded by the creating component (ReceivedEvent), named actions (BindAction / AwaitAction / ActionEvent) and Close / Focus
#   Actions: in CreateWidget, give each thing the person can do a name that says what it means. When they do it, the name arrives (AwaitAction / ActionEvent).
#     Where an action comes from does not matter to the code that handles it:
#       BindAction      a button built in Verse (button_regular, button, a card ...)
#       BindEvent       a Verse event of a UMG widget (Widget Blueprint), or any other event() / listenable()
#       BindValueEvent  the same with an int (a Widget Blueprint that reports "button N" through one event(int))
#       BindClicks      a bare click listenable
#       DeclareAction   no source at all (triggered only from code: a shortcut, a test, a remote tool)
#     The same names can be triggered from code (PerformAction) and listed (GetActions): tests, shortcuts and remote tools use the same entry as a real click, so a screen needs no extra code for them
# Requirements: after closing (after IsShown fails), AwaitAction returns false immediately and every binding is released (no wait is left behind after closing)
widget_view<public> := class<internal>:
    # The person this display is shown to
    Player<public>:player
    # The component that showed this display
    Owner<public>:player_widget_component

    var<private> Shown:logic = true
    var<private> DefaultFocus:?widget = false
    # Actions bound with BindAction, in the order they were bound
    var<private> Bindings:[]widget_action_binding = array{}
    # How many AwaitAction calls are waiting right now
    var<private> AwaitingCount:int = 0

    ActionEventInternal<private><final>:event(widget_action) = event(widget_action){}

    # Delivered each time this person triggers a bound action (a real click, or PerformAction). For watching without owning the flow; the flow itself usually uses AwaitAction
    ActionEvent<public><final>:listenable(widget_action) = MakeProxyListenable(ActionEventInternal)

    HiddenEventInternal<private><final>:event() = event(){}
    SimulatedPointerEventInternal<private><final>:event(tuple(float, float, logic)) = event(tuple(float, float, logic)){}

    # A pointer simulated from code (screen ratio X, Y (top-left 0,0 to bottom-right 1,1), whether pressed). Delivered by SimulatePointer
    #   RunCardPointerPress treats it the same as a Virtual Pointer press (so pointer-driven screens can be tried without a mouse: tests, remote tools)
    SimulatedPointerEvent<public><final>:listenable(tuple(float, float, logic)) = MakeProxyListenable(SimulatedPointerEventInternal)

    # Simulate a pointer (X, Y are screen ratios; Down true = pressed, false = released). Does nothing if not on screen
    SimulatePointer<public>(X:float, Y:float, Down:logic):void =
        if (Shown?):
            SimulatedPointerEventInternal.Signal((X, Y, Down))
    ReceivedEventInternal<private><final>:event(scene_event) = event(scene_event){}

    # Delivered once when it disappears from the screen (Close, HideFor, Deactivate, leaving, menu swap, deactivation) (Await / Subscribe; cannot be Signaled from outside)
    HiddenEvent<public><final>:listenable(tuple()) = MakeProxyListenable(HiddenEventInternal)

    # Delivers notifications the Owner passed with SendToWidgets / SendToWidgetsFor, and the contents of player_events from the same person's other views
    ReceivedEvent<public><final>:listenable(scene_event) = MakeProxyListenable(ReceivedEventInternal)

    # Succeeds while still on screen
    IsShown<public>()<decides><transacts>:void =
        Shown?

    # Close this display on this person's screen (same as Owner.HideFor)
    Close<public>():void =
        Owner.HideFor(Player)

    # Move focus to Target (a menu button operated with a gamepad, etc. Pass the inner button, not the canvas). Does nothing if not on screen
    Focus<public>(Target:widget):void =
        if (Shown?, PlayerUI := GetPlayerUI[Player]):
            PlayerUI.SetFocus(Target)

    # Decide where focus goes right after showing (call inside CreateWidget. With Mode = Menu, Focus is called on the frame after showing)
    SetDefaultFocus<public>(Target:widget):void =
        set DefaultFocus = option{Target}

    # Give Button the name Id. When this person presses it, AwaitAction / ActionEvent deliver widget_action{Id, Label}
    #   Call it in CreateWidget (or any time while shown). The same Id may be bound to several sources (they all mean the same thing). Released when the view closes
    #   The text shown in GetActions is the button's own text
    BindAction<public>(Id:string, Button:text_button_base):void =
        AddClickBinding(widget_action_binding{View := Self, Id := Id, Target := option{Button}, TextButton := option{Button}}, Button.OnClick())

    # Same, for a button with free content (a card, an icon ...). It has no text of its own, so pass Label if you want one in GetActions
    BindAction<public>(Id:string, Button:button, ?Label:string = ""):void =
        AddClickBinding(widget_action_binding{View := Self, Id := Id, FixedLabel := Label, Target := option{Button}}, Button.OnClick())

    # Same, for anything that reports clicks as a listenable(widget_message) (clicks by other people are ignored)
    BindClicks<public>(Id:string, OnClick:listenable(widget_message), ?Label:string = ""):void =
        AddClickBinding(widget_action_binding{View := Self, Id := Id, FixedLabel := Label}, OnClick)

    # Give a Verse event the name Id: each time Source fires while this view is shown, the action is delivered
    #   For the Verse events of a UMG widget (a Widget Blueprint used as the widget of this view: Root := W_Menu{}; View.BindEvent("close", Root.CloseClicked)),
    #   and for any other event() / listenable() you want to treat as something this person did. The widget belongs to this view, so the event is taken as this person's
    #   (event() is a listenable() from v43.00 on, so both events and listenables are accepted)
    BindEvent<public>(Id:string, Source:listenable(tuple()), ?Label:string = ""):void =
        if (Shown?):
            Binding := widget_action_binding{View := Self, Id := Id, FixedLabel := Label}
            set Binding.Subscription = option{Source.Subscribe(Binding.OnFired)}
            set Bindings += array{Binding}

    # Same, for an event that carries an int (a Widget Blueprint that reports which of its buttons was pressed through one event(int)). The int arrives as widget_action.Value
    BindValueEvent<public>(Id:string, Source:listenable(int), ?Label:string = ""):void =
        if (Shown?):
            Binding := widget_action_binding{View := Self, Id := Id, FixedLabel := Label}
            set Binding.Subscription = option{Source.Subscribe(Binding.OnFiredWithValue)}
            set Bindings += array{Binding}

    # Name an action that has no source on screen. It can only be triggered from code (PerformAction): a keyboard shortcut you handle yourself, a test, a remote tool
    DeclareAction<public>(Id:string, ?Label:string = ""):void =
        if (Shown?):
            set Bindings += array{widget_action_binding{View := Self, Id := Id, FixedLabel := Label}}

    # Turn the action named Id on or off (off: PerformAction answers Disabled, events from its sources are dropped, GetActions shows Enabled = false)
    #   A Verse button already knows this from SetEnabled; use this for sources that are not a Verse button (a UMG event, a declared action), or to lock an action whatever its sources say
    SetActionEnabled<public>(Id:string, Enabled:logic):void =
        for (Binding : Bindings, Binding.Id = Id):
            set Binding.Allowed = Enabled

    # Release every binding named Id (when the buttons it was bound to leave the screen while the view stays: a panel that opens and closes, a page that is rebuilt)
    UnbindAction<public>(Id:string):void =
        for (Binding : Bindings, Binding.Id = Id):
            Binding.Release()
        set Bindings = for (Binding : Bindings, Binding.Id <> Id):
            Binding

    # Wait for the next action this person triggers. false if the view closes first (false immediately if already closed)
    #   Usage: loop: { Next := View.AwaitAction(); if (Action := Next?) { if (Action.Id = "close") ... } else { break } }
    #   (take the result into a variable first: a suspending call cannot sit inside an if condition)
    #   Actions triggered while nobody is waiting are not kept (a click during your own Sleep is dropped, the same as a disabled button)
    AwaitAction<public>()<suspends>:?widget_action =
        if (not Shown?):
            return false
        set AwaitingCount += 1
        defer:
            set AwaitingCount -= 1
        race:
            block:
                Action := ActionEventInternal.Await()
                option{Action}
            block:
                HiddenEventInternal.Await()
                false

    # Wait until this person triggers the action named Id (other actions are ignored). true if triggered, false if the view closes first
    #   For a screen with one button, or a helper that only cares about its own button
    AwaitActionNamed<public>(Id:string)<suspends>:logic =
        loop:
            Next := AwaitAction()
            if (Action := Next?):
                if (Action.Id = Id):
                    return true
            else:
                return false

    # Succeeds while some AwaitAction is waiting (a triggered action will be handled now)
    IsAwaitingAction<public>()<decides><transacts>:void =
        AwaitingCount > 0

    # The bound actions, in the order they were bound (the same Id bound to several buttons is listed once). Empty after closing
    GetActions<public>():[]widget_action_info =
        var Out:[]widget_action_info = array{}
        for (Binding : Bindings):
            Known := for (Info : Out, Info.Id = Binding.Id):
                Info
            if (Known.Length = 0):
                set Out += array{widget_action_info{Id := Binding.Id, Label := Binding.GetLabel(), Enabled := Binding.IsEnabled()}}
        Out

    # Trigger an action from code. It arrives at AwaitAction / ActionEvent exactly like a real click (tests, shortcuts, remote tools)
    #   Key is the action's Id, or its text, or its position in GetActions as text (from "0"). The first match is used
    #   Value is delivered as widget_action.Value (for actions that take a number: the same as a BindValueEvent source firing with that int)
    #   Result: Performed / NotShown (already closed) / NoAction (nothing matches Key) / Disabled (the action is off: a disabled button, or SetActionEnabled(false))
    PerformAction<public>(Key:string, ?Value:int = 0):widget_action_result =
        if (not Shown?):
            return widget_action_result.NotShown
        Found := FindBinding(Key)
        if (Binding := Found?):
            Enabled := Binding.IsEnabled()
            if (Enabled?):
                ActionEventInternal.Signal(Binding.MakeAction(Value))
                widget_action_result.Performed
            else:
                widget_action_result.Disabled
        else:
            widget_action_result.NoAction

    # The binding for Key: by Id, then by text, then by position in GetActions. false if nothing matches
    FindBinding<private>(Key:string):?widget_action_binding =
        for (Binding : Bindings, Binding.Id = Key):
            return option{Binding}
        for (Binding : Bindings):
            Label := Binding.GetLabel()
            if (Label <> "", Label = Key):
                return option{Binding}
        if (Index := WidgetParseIndex[Key]):
            Infos := GetActions()
            if (Info := Infos[Index]):
                for (Binding : Bindings, Binding.Id = Info.Id):
                    return option{Binding}
        false

    AddClickBinding<private>(Binding:widget_action_binding, OnClick:listenable(widget_message)):void =
        if (Shown?):
            set Binding.Subscription = option{OnClick.Subscribe(Binding.OnClicked)}
            set Bindings += array{Binding}

    # A source fired (called from the binding; clicks by other people are filtered there). Dropped if the view is closed or the action is off
    Dispatch<internal>(Binding:widget_action_binding, Value:int):void =
        if (Shown?):
            Enabled := Binding.IsEnabled()
            if (Enabled?):
                ActionEventInternal.Signal(Binding.MakeAction(Value))

    # Called from player_widget_view_component
    NotifyShown<internal>()<suspends>:void =
        if (Target := DefaultFocus?):
            Sleep(0.0)
            Focus(Target)

    NotifyHidden<internal>():void =
        if (Shown?):
            set Shown = false
            for (Binding : Bindings):
                Binding.Release()
            set Bindings = array{}
            HiddenEventInternal.Signal()

    NotifyReceived<internal>(SceneEvent:scene_event):void =
        ReceivedEventInternal.Signal(SceneEvent)

# One binding: remembers the name of an action and forwards its source (a button's clicks, a Verse event, or nothing) to the view
widget_action_binding<internal> := class<unique><internal>:
    View<internal>:widget_view
    Id<internal>:string
    # Text passed when binding (sources that have no text of their own)
    FixedLabel<internal>:string = ""
    # The button checked for whether it can be pressed (none for events and declared actions)
    Target<internal>:?widget = false
    # A text button (its own text is the label)
    TextButton<internal>:?text_button_base = false
    # SetActionEnabled
    var Allowed<internal>:logic = true
    var Subscription<internal>:?cancelable = false

    GetLabel<internal>():string =
        if (Button := TextButton?) then Button.GetText() else FixedLabel

    IsEnabled<internal>():logic =
        if (not Allowed?):
            false
        else if (Widget := Target?):
            Widget.IsEnabled()
        else:
            true

    MakeAction<internal>(Value:int):widget_action =
        widget_action{Id := Id, Label := GetLabel(), Value := Value}

    OnClicked<internal>(Message:widget_message):void =
        if (Message.Player = View.Player):
            View.Dispatch(Self, 0)

    # A Verse event fired (no payload)
    OnFired<internal>():void =
        View.Dispatch(Self, 0)

    # A Verse event that carries an int fired
    OnFiredWithValue<internal>(Value:int):void =
        View.Dispatch(Self, Value)

    Release<internal>():void =
        if (Found := Subscription?):
            Found.Cancel()
        set Subscription = false

# Result of PerformAction
widget_action_result<public> := enum:
    # Triggered (delivered to AwaitAction / ActionEvent)
    Performed
    # Already gone from the screen
    NotShown
    # No bound action matches Key
    NoAction
    # The action is off (a disabled button, or SetActionEnabled(false))
    Disabled

# Info about one bound action (GetActions)
widget_action_info<public> := struct:
    # The name it was bound with
    Id<public>:string = ""
    # The text shown for it (empty if it has none)
    Label<public>:string = ""
    # Whether it can be triggered (false for a disabled button or after SetActionEnabled(false))
    Enabled<public>:logic = true

# Turn an index string "0" to "999" into an int. Fails if it is not a number
WidgetParseIndex<internal>(Key:string)<decides><transacts>:int =
    Key.Length > 0
    Key.Length <= 3
    var N:int = 0
    var Bad:int = 0
    for (C : Key):
        var Digit:int = -1
        for (Index -> D : "0123456789", D = C):
            set Digit = Index
        if (Digit >= 0):
            set N = N * 10 + Digit
        else:
            set Bad += 1
    Bad = 0
    N
