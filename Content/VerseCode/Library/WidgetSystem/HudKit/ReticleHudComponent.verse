using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/Colors }
using { /UnrealEngine.com/Temporary/UI }
using { /UnrealEngine.com/Temporary/SpatialMath }
using { /Fortnite.com/UI }
using { SceneGraphSystem }
using { WidgetSystem }
using { WidgetSystem.TooltipKit }

# Role: a reticle HUD in the middle of the screen: a dot with four short ticks around it (does not take input). It only draws:
#   whoever needs it shows it (ShowFor), tells it whether the aim is on something (SetLocked: the parts turn LockedColor) and hides it again (HideFor)
# Placement: any entity (in the editor, or made at runtime by its user on a child entity). Mode is Hud and Audience is Chosen (shown only to the people it is shown for)
# From outside: ShowFor / HideFor (player_widget_component), SetLocked
# Requirements: deciding what the aim is on is your code's job (this part does not know what is aimed at)
reticle_hud_component<public> := class<final_super>(player_widget_component):

    Mode<override>:player_widget_mode = player_widget_mode.Hud
    Audience<override>:player_widget_audience = player_widget_audience.Chosen

    # Gap from the center to each tick (screen pixels). Default 14
    @editable_number(float):
        ToolTip := ReticleGapToolTip
        Categories := array{ReticleHudCategory}
        MinValue := option{0.0}
        MaxValue := option{500.0}
    GapPx<public>:float = 14.0
    # Length of each tick (screen pixels). Default 12
    @editable_number(float):
        ToolTip := ReticleTickToolTip
        Categories := array{ReticleHudCategory}
        MinValue := option{0.0}
        MaxValue := option{500.0}
    TickPx<public>:float = 12.0
    # Thickness of the ticks and size of the center dot (screen pixels). Default 4
    @editable_number(float):
        ToolTip := ReticleThickToolTip
        Categories := array{ReticleHudCategory}
        MinValue := option{1.0}
        MaxValue := option{100.0}
    ThickPx<public>:float = 4.0
    # Color while the aim is on nothing. Default white
    @editable:
        ToolTip := ReticleIdleColorToolTip
        Categories := array{ReticleHudCategory}
    IdleColor<public>:color = NamedColors.White
    # Color while the aim is on something (SetLocked). Default a light green-blue
    @editable:
        ToolTip := ReticleLockedColorToolTip
        Categories := array{ReticleHudCategory}
    LockedColor<public>:color = color{R := 0.3, G := 1.0, B := 0.9}

    # Opacity of the parts while the aim is on nothing / on something
    IdleOpacity<private>:widget_opacity = 0.6
    LockedOpacity<private>:widget_opacity = 1.0

    var<private> Parts:[agent][]color_block = map{}
    var<private> Locked:[agent]logic = map{}

    # Lights Agent's reticle up (Value true: the aim is on something) or back to idle. Does nothing while it is not shown to Agent
    SetLocked<public>(Agent:agent, Value:logic):void =
        if (Locked[Agent] = Value) {} else:
            if (set Locked[Agent] = Value) {}
            if (Blocks := Parts[Agent]):
                for (Block : Blocks):
                    Block.SetColor(if (Value?) then LockedColor else IdleColor)
                    Block.SetOpacity(if (Value?) then LockedOpacity else IdleOpacity)

    CreateWidget<override>(View:widget_view):widget =
        Reach := GapPx + TickPx
        Dot := MakeBlock(ThickPx, ThickPx)
        Up := MakeBlock(ThickPx, TickPx)
        Down := MakeBlock(ThickPx, TickPx)
        Left := MakeBlock(TickPx, ThickPx)
        Right := MakeBlock(TickPx, ThickPx)
        Layers := overlay{}
        # An invisible square fixes the size; each part is pushed to its side of it
        Layers.AddWidget(overlay_slot{Widget := color_block{DefaultColor := IdleColor, DefaultOpacity := 0.0, DefaultDesiredSize := vector2{X := Reach * 2.0, Y := Reach * 2.0}}})
        Layers.AddWidget(overlay_slot{Widget := Dot, HorizontalAlignment := horizontal_alignment.Center, VerticalAlignment := vertical_alignment.Center})
        Layers.AddWidget(overlay_slot{Widget := Up, HorizontalAlignment := horizontal_alignment.Center, VerticalAlignment := vertical_alignment.Top})
        Layers.AddWidget(overlay_slot{Widget := Down, HorizontalAlignment := horizontal_alignment.Center, VerticalAlignment := vertical_alignment.Bottom})
        Layers.AddWidget(overlay_slot{Widget := Left, HorizontalAlignment := horizontal_alignment.Left, VerticalAlignment := vertical_alignment.Center})
        Layers.AddWidget(overlay_slot{Widget := Right, HorizontalAlignment := horizontal_alignment.Right, VerticalAlignment := vertical_alignment.Center})
        if (set Parts[View.Player] = array{Dot, Up, Down, Left, Right}) {}
        if (set Locked[View.Player] = false) {}
        spawn{ForgetWhenHidden(View)}
        MakeScreenCanvas(Layers, 0.5, 0.5)

    MakeBlock<private>(WidthPx:float, HeightPx:float):color_block =
        color_block{DefaultColor := IdleColor, DefaultOpacity := IdleOpacity, DefaultDesiredSize := vector2{X := WidthPx, Y := HeightPx}}

    ForgetWhenHidden<private>(View:widget_view)<suspends>:void =
        View.HiddenEvent.Await()
        set Parts = Parts.RemoveKey(View.Player)
        set Locked = Locked.RemoveKey(View.Player)
