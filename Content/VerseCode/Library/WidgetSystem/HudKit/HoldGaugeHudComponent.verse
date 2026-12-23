using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/Colors }
using { /Verse.org/Random }
using { /UnrealEngine.com/Temporary/UI }
using { /UnrealEngine.com/Temporary/SpatialMath }
using { /Fortnite.com/UI }
using { SceneGraphSystem }
using { WidgetSystem }
using { WidgetSystem.TooltipKit }

# The widgets of one person's hold gauge that change while it fills
hold_gauge_hud_parts<internal> := class:
    Fill:color_block
    Left:color_block
    Right:color_block
    Top:color_block
    Bottom:color_block

# Role: a "keep holding" gauge HUD: a labelled bar that fills up while a button is held and shakes harder the fuller it gets, so the
#   player sees that something is about to happen (and can let go). Does not take input. It only draws: whoever watches the button shows it (ShowFor),
#   feeds the progress every frame (SetProgress, 0 .. 1) and hides it again (HideFor)
# Placement: any entity (in the editor, or made at runtime by its user on a child entity). Mode is Hud and Audience is Chosen (shown only to the people it is shown for)
# From outside: ShowFor / HideFor (player_widget_component), SetProgress
# Requirements / notes: watching the button and measuring the hold is your code's job. The shake is done by resizing invisible spacers around the bar
#   (the bar itself is never taken off the screen)
hold_gauge_hud_component<public> := class<final_super>(player_widget_component):

    Mode<override>:player_widget_mode = player_widget_mode.Hud
    Audience<override>:player_widget_audience = player_widget_audience.Chosen

    # Text above the bar. Default "Keep holding..."
    @editable:
        ToolTip := HoldGaugeLabelToolTip
        Categories := array{HoldGaugeHudCategory}
    Label<public>:string = "Keep holding..."
    # Bar width (screen pixels). Default 420
    @editable_number(float):
        ToolTip := HoldGaugeWidthToolTip
        Categories := array{HoldGaugeHudCategory}
        MinValue := option{10.0}
        MaxValue := option{2000.0}
    WidthPx<public>:float = 420.0
    # Bar height (screen pixels). Default 26
    @editable_number(float):
        ToolTip := HoldGaugeHeightToolTip
        Categories := array{HoldGaugeHudCategory}
        MinValue := option{2.0}
        MaxValue := option{500.0}
    HeightPx<public>:float = 26.0
    # Position (horizontal screen ratio 0.0-1.0). Default 0.5
    @editable_number(float):
        ToolTip := WidgetPositionXToolTip
        Categories := array{HoldGaugeHudCategory}
        MinValue := option{0.0}
        MaxValue := option{1.0}
    PositionXRatio<public>:float = 0.5
    # Position (vertical screen ratio 0.0-1.0). Default 0.78
    @editable_number(float):
        ToolTip := WidgetPositionYToolTip
        Categories := array{HoldGaugeHudCategory}
        MinValue := option{0.0}
        MaxValue := option{1.0}
    PositionYRatio<public>:float = 0.78
    # Largest shake (screen pixels) when the bar is full. 0 does not shake. Default 14
    @editable_number(float):
        ToolTip := HoldGaugeMaxShakeToolTip
        Categories := array{HoldGaugeHudCategory}
        MinValue := option{0.0}
        MaxValue := option{200.0}
    MaxShakePx<public>:float = 14.0
    # Fill color. Default white
    @editable:
        ToolTip := HoldGaugeFillColorToolTip
        Categories := array{HoldGaugeHudCategory}
    FillColor<public>:color = NamedColors.White
    # Color of the bar's background. Default black
    @editable:
        ToolTip := HoldGaugeBackColorToolTip
        Categories := array{HoldGaugeHudCategory}
    BackColor<public>:color = NamedColors.Black
    # Opacity of the bar's background (0.0-1.0). Default 0.85
    @editable_number(float):
        ToolTip := HoldGaugeBackOpacityToolTip
        Categories := array{HoldGaugeHudCategory}
        MinValue := option{0.0}
        MaxValue := option{1.0}
    BackOpacity<public>:float = 0.85
    # Color of the label. Default white
    @editable:
        ToolTip := HoldGaugeLabelColorToolTip
        Categories := array{HoldGaugeHudCategory}
    LabelColor<public>:color = NamedColors.White
    # Size of the label (pixels at 1080p). 0 uses Fortnite's default size. Default 26
    @editable_number(float):
        ToolTip := HoldGaugeLabelSizeToolTip
        Categories := array{HoldGaugeHudCategory}
        MinValue := option{0.0}
        MaxValue := option{400.0}
    LabelSize<public>:float = 26.0
    # Color of the panel behind the label and the bar. Default black
    @editable:
        ToolTip := HoldGaugePanelColorToolTip
        Categories := array{HoldGaugeHudCategory}
    PanelColor<public>:color = NamedColors.Black
    # Opacity of the panel behind the label and the bar (0.0-1.0). 0 shows no panel. Default 0.55
    @editable_number(float):
        ToolTip := HoldGaugePanelOpacityToolTip
        Categories := array{HoldGaugeHudCategory}
        MinValue := option{0.0}
        MaxValue := option{1.0}
    PanelOpacity<public>:float = 0.55

    # Space between the label and the bar, and the panel's inner padding (screen pixels)
    LabelGapPx<private>:float = 8.0
    PanelPaddingPx<private>:float = 14.0

    var<private> Parts:[agent]hold_gauge_hud_parts = map{}

    # Sets Agent's gauge to Ratio (0 .. 1) and moves it to a new shake position (call every frame while held). Does nothing while it is not shown to Agent
    SetProgress<public>(Agent:agent, Ratio:float):void =
        if (Found := Parts[Agent]):
            Value := Clamp(Ratio, 0.0, 1.0)
            Found.Fill.SetDesiredSize(vector2{X := WidthPx * Value, Y := HeightPx})
            Reach := MaxShakePx * Value * Value
            Dx := GetRandomFloat(-Reach, Reach)
            Dy := GetRandomFloat(-Reach, Reach)
            Found.Left.SetDesiredSize(vector2{X := MaxShakePx + Dx, Y := 1.0})
            Found.Right.SetDesiredSize(vector2{X := MaxShakePx - Dx, Y := 1.0})
            Found.Top.SetDesiredSize(vector2{X := 1.0, Y := MaxShakePx + Dy})
            Found.Bottom.SetDesiredSize(vector2{X := 1.0, Y := MaxShakePx - Dy})

    CreateWidget<override>(View:widget_view):widget =
        Back := color_block{DefaultColor := BackColor, DefaultOpacity := ToOpacity(BackOpacity), DefaultDesiredSize := vector2{X := WidthPx, Y := HeightPx}}
        Fill := color_block{DefaultColor := FillColor, DefaultDesiredSize := vector2{X := 0.0, Y := HeightPx}}
        Bar := overlay{}
        Bar.AddWidget(overlay_slot{Widget := Back, HorizontalAlignment := horizontal_alignment.Left, VerticalAlignment := vertical_alignment.Center})
        Bar.AddWidget(overlay_slot{Widget := Fill, HorizontalAlignment := horizontal_alignment.Left, VerticalAlignment := vertical_alignment.Center})
        Text := MakeStyledText(StringToMessage(Label), widget_text_style{Color := LabelColor, Size := LabelSize})
        Column := MakeStack(array{Text, Bar}, orientation.Vertical, LabelGapPx)
        Made := hold_gauge_hud_parts{Fill := Fill, Left := MakeSpacer(), Right := MakeSpacer(), Top := MakeSpacer(), Bottom := MakeSpacer()}
        Row := MakeStack(array{Made.Left, MakePanel(Column, PanelColor, PanelOpacity, PanelPaddingPx), Made.Right}, orientation.Horizontal, 0.0)
        Whole := MakeStack(array{Made.Top, Row, Made.Bottom}, orientation.Vertical, 0.0)
        if (set Parts[View.Player] = Made) {}
        spawn{ForgetWhenHidden(View)}
        MakeScreenCanvas(Whole, PositionXRatio, PositionYRatio)

    # An invisible block; resizing it pushes the bar around
    MakeSpacer<private>():color_block =
        color_block{DefaultColor := BackColor, DefaultOpacity := 0.0, DefaultDesiredSize := vector2{X := MaxShakePx, Y := MaxShakePx}}

    ForgetWhenHidden<private>(View:widget_view)<suspends>:void =
        View.HiddenEvent.Await()
        set Parts = Parts.RemoveKey(View.Player)
