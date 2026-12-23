using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/Colors }
using { /UnrealEngine.com/Temporary/UI }
using { /Fortnite.com/UI }
using { SceneGraphSystem }
using { WidgetSystem }
using { WidgetSystem.TooltipKit }

# Request to change the text of the text HUD
# Direction: from your component to the text_hud_component's entity (SendDown, or SendDown from an ancestor)
# Sender: your component. Receiver: text_hud_component. Not consumed
hud_text_request_event<public> := class(scene_event):
    # Whose text to change. false means everyone (including people shown later)
    Agent<public>:?agent = false
    # Text to show
    Text<public>:message

# Role: HUD that shows one line of text at a fixed screen position (does not take input). Shows the same text for everyone (SetText) or per-person text (SetTextFor). Empty text is invisible
# Placement: in the editor, attach to an entity. Who sees it and when is set on player_widget_component (Audience, ActiveOnBegin, activation signals)
# Notifications received: changes the text via hud_text_request_event (to change from other parts without writing code)
# From outside: SetText / SetTextFor / SetTextForSeconds / ClearTextFor
text_hud_component<public> := class<final_super>(player_widget_component):

    # Text shown at first
    @editable:
        ToolTip := TextHudTextToolTip
        Categories := array{TextHudCategory}
    Text<public>:string = ""
    # Position (horizontal screen ratio 0.0-1.0). Default 0.5
    @editable_number(float):
        ToolTip := WidgetPositionXToolTip
        Categories := array{TextHudCategory}
        MinValue := option{0.0}
        MaxValue := option{1.0}
    PositionXRatio<public>:float = 0.5
    # Position (vertical screen ratio 0.0-1.0). Default 0.15
    @editable_number(float):
        ToolTip := WidgetPositionYToolTip
        Categories := array{TextHudCategory}
        MinValue := option{0.0}
        MaxValue := option{1.0}
    PositionYRatio<public>:float = 0.15
    # Text color. Default white
    @editable:
        ToolTip := TextHudColorToolTip
        Categories := array{TextHudCategory}
    TextColor<public>:color = NamedColors.White
    # Text size (pixels at 1080p). 0 uses Fortnite's default size. Default 0
    @editable_number(float):
        ToolTip := TextHudSizeToolTip
        Categories := array{TextHudCategory}
        MinValue := option{0.0}
        MaxValue := option{400.0}
    TextSize<public>:float = 0.0
    # Opacity of the panel behind the text (0.0-1.0). 0 shows no panel. Default 0
    @editable_number(float):
        ToolTip := TextHudBackgroundOpacityToolTip
        Categories := array{TextHudCategory}
        MinValue := option{0.0}
        MaxValue := option{1.0}
    BackgroundOpacity<public>:float = 0.0
    # Color of the panel behind the text. Default black
    @editable:
        ToolTip := TextHudBackgroundColorToolTip
        Categories := array{TextHudCategory}
    BackgroundColor<public>:color = NamedColors.Black

    var<private> SharedText:?message = false
    var<private> AgentTexts:[agent]message = map{}
    var<private> Blocks:[agent]text_block = map{}
    # The panel behind each person's text (only with a BackgroundOpacity above 0): hidden while that person's text is empty
    var<private> Backs:[agent]color_block = map{}
    # Goes up each time an agent's own text changes, so a waiting "clear later" (SetTextForSeconds) can tell it is out of date
    var<private> TextStamps:[agent]int = map{}

    # Set everyone's text to Value (per-person text is cleared). People shown later also get this text
    SetText<public>(Value:message):void =
        set SharedText = option{Value}
        set AgentTexts = map{}
        for (Agent -> Block : Blocks):
            Show(Agent, Block, Value)

    # Set only Agent's text to Value (takes priority over everyone's text)
    SetTextFor<public>(Agent:agent, Value:message):void =
        Touch(Agent)
        if (set AgentTexts[Agent] = Value) {}
        if (Block := Blocks[Agent]):
            Show(Agent, Block, Value)

    # Clear Agent's per-person text and go back to everyone's text
    ClearTextFor<public>(Agent:agent):void =
        Touch(Agent)
        set AgentTexts = AgentTexts.RemoveKey(Agent)
        if (Block := Blocks[Agent]):
            Show(Agent, Block, CurrentTextFor(Agent))

    # Set only Agent's text to Value for Seconds, then clear it again (back to everyone's text). A text set meanwhile is left alone
    SetTextForSeconds<public>(Agent:agent, Value:message, Seconds:float):void =
        SetTextFor(Agent, Value)
        if (Stamp := TextStamps[Agent]):
            spawn{ClearLater(Agent, Stamp, Seconds)}

    Touch<private>(Agent:agent):void =
        Next := (if (Old := TextStamps[Agent]) then Old else 0) + 1
        if (set TextStamps[Agent] = Next) {}

    ClearLater<private>(Agent:agent, Stamp:int, Seconds:float)<suspends>:void =
        Sleep(Seconds)
        if (TextStamps[Agent] = Stamp):
            ClearTextFor(Agent)

    OnReceive<override>(SceneEvent:scene_event):logic =
        if (Request := hud_text_request_event[SceneEvent]):
            if (Agent := Request.Agent?):
                SetTextFor(Agent, Request.Text)
            else:
                SetText(Request.Text)
        (super:)OnReceive(SceneEvent)

    CreateWidget<override>(View:widget_view):widget =
        Current := CurrentTextFor(View.Player)
        Block := MakeStyledText(Current, widget_text_style{Color := TextColor, Size := TextSize})
        if (set Blocks[View.Player] = Block) {}
        spawn{ForgetWhenHidden(View)}
        if (BackgroundOpacity <= 0.0):
            return MakeScreenCanvas(Block, PositionXRatio, PositionYRatio)
        # The panel is built here (not with MakePanel) so that it can be hidden while the text is empty: an empty text draws nothing,
        #   but its panel would stay on screen as a small box
        Back := color_block{DefaultColor := BackgroundColor, DefaultOpacity := ToOpacity(0.0)}
        if (set Backs[View.Player] = Back) {}
        Panel := overlay{}
        Panel.AddWidget(overlay_slot{Widget := Back, HorizontalAlignment := horizontal_alignment.Fill, VerticalAlignment := vertical_alignment.Fill})
        Panel.AddWidget(overlay_slot{Widget := Block, HorizontalAlignment := horizontal_alignment.Center, VerticalAlignment := vertical_alignment.Center, Padding := margin{Left := 16.0, Top := 16.0, Right := 16.0, Bottom := 16.0}})
        Show(View.Player, Block, Current)
        MakeScreenCanvas(Panel, PositionXRatio, PositionYRatio)

    # Writes Value into Agent's text and shows the panel behind it only when there is something to read
    Show<private>(Agent:agent, Block:text_block, Value:message):void =
        Block.SetText(Value)
        if (Back := Backs[Agent]):
            Back.SetOpacity(ToOpacity(if (Localize(Value) = "") then 0.0 else BackgroundOpacity))

    CurrentTextFor<private>(Agent:agent):message =
        if (Value := AgentTexts[Agent]) then Value
        else if (Value := SharedText?) then Value
        else StringToMessage(Text)

    ForgetWhenHidden<private>(View:widget_view)<suspends>:void =
        View.HiddenEvent.Await()
        set Blocks = Blocks.RemoveKey(View.Player)
        set Backs = Backs.RemoveKey(View.Player)
