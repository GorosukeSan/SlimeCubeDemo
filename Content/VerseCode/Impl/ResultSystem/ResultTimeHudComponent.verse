using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/Colors }
using { /UnrealEngine.com/Temporary/UI }
using { /Fortnite.com/UI }
using { Library.WidgetSystem }
using { CoreSystem }
using { UiSystem }

# What it does: the result time display (per player). Counts the time up from 0 over CountUpSeconds,
#   then for a new record pops in the "NEW RECORD!" label (NewRecordEvent; the stage flashes the cube yellow briefly),
#   or otherwise shows the best time small and gray under the time (nothing if there is no record yet)
# Placement: the result stage (result_stage_component) creates it at start if the same entity has none (Audience = Chosen; called directly only, no scene events)
# From outside: ShowResultFor (show), HideFor (hide), NewRecordEvent
result_time_hud_component<public> := class<final_super>(player_widget_component):

    Audience<override>:player_widget_audience = player_widget_audience.Chosen
    ZOrder<override>:int = 60

    # Position (screen ratio)
    PositionXRatio<public>:float = 0.3
    PositionYRatio<public>:float = 0.45

    NewRecordEventInternal<private><final>:event(agent) = event(agent){}
    # Fires for that agent the moment the new-record label appears
    NewRecordEvent<public><final>:listenable(agent) = MakeProxyListenable(NewRecordEventInternal)

    var<private> Pending:[agent]result_time_request = map{}

    # Show the time Seconds to Agent (starting with the count-up). If IsNewBest, show the new-record label; otherwise show a small best time when Best is set
    ShowResultFor<public>(Agent:agent, Seconds:float, IsNewBest:logic, Best:?float):void =
        if (set Pending[Agent] = result_time_request{Seconds := Seconds, IsNewBest := IsNewBest, Best := Best}) {}
        # Show again (restart the count-up even if a previous result is still up)
        HideFor(Agent)
        ShowFor(Agent)

    CreateWidget<override>(View:widget_view):widget =
        Request := if (Found := Pending[View.Player]) then Found else result_time_request{}
        TimeStyle := ThemeResultTimeText()
        TimeText := MakeStyledText(ResultTimeMessage(FormatSeconds(0.0)), TimeStyle)
        Label := MakeStyledText(StringToMessage(ResultNewRecordText()), ResultNewRecordStyle())
        Label.SetTextOpacity(ToOpacity(0.0))
        BestText := MakeStyledText(StringToMessage(if (Best := Request.Best?) then ThemeBestText(Best) else ""), ResultBestStyle())
        BestText.SetTextOpacity(ToOpacity(0.0))
        Column := stack_box{Orientation := orientation.Vertical}
        Column.AddWidget(stack_box_slot{Widget := TimeText, HorizontalAlignment := horizontal_alignment.Left})
        # The label and the best time overlap in the same spot (under the time). Only the one in use is shown
        Below := overlay{}
        Below.AddWidget(overlay_slot{Widget := BestText, HorizontalAlignment := horizontal_alignment.Left, VerticalAlignment := vertical_alignment.Top})
        Below.AddWidget(overlay_slot{Widget := Label, HorizontalAlignment := horizontal_alignment.Left, VerticalAlignment := vertical_alignment.Top})
        Column.AddWidget(stack_box_slot{Widget := Below, HorizontalAlignment := horizontal_alignment.Left, Padding := margin{Top := 4.0}})
        Root := canvas{}
        Root.AddWidget(MakeScreenSlot(MakePanel(Column, ThemePanelColor(), ThemePanelOpacity(), 20.0), PositionXRatio, PositionYRatio))
        spawn{Animate(View, Request, TimeText, Label, BestText)}
        Root

    # Count-up -> new-record label (pop) or small best time
    Animate<private>(View:widget_view, Request:result_time_request, TimeText:text_block, Label:text_block, BestText:text_block)<suspends>:void =
        race:
            View.HiddenEvent.Await()
            block:
                # Wait for the screen cover to reveal
                Sleep(ResultCountDelaySeconds())
                Duration := Max(ResultCountUpSeconds(), 0.01)
                Start := GetSimulationElapsedTime()
                loop:
                    T := Min((GetSimulationElapsedTime() - Start) / Duration, 1.0)
                    # Ease out (slows to a stop at the end)
                    Eased := 1.0 - (1.0 - T) * (1.0 - T) * (1.0 - T)
                    TimeText.SetText(ResultTimeMessage(FormatSeconds(Request.Seconds * Eased)))
                    if (T >= 1.0):
                        break
                    Sleep(0.0)
                if (Request.IsNewBest?):
                    NewRecordEventInternal.Signal(View.Player)
                    PopLabel(Label)
                else if (Request.Best?):
                    FadeIn(BestText, ResultBestStyle().Size)
                Sleep(Inf)

    # Pop the label in large, then shrink slightly to settle (overshoot and return)
    PopLabel<private>(Label:text_block)<suspends>:void =
        BaseSize := ResultNewRecordStyle().Size
        Duration := Max(ResultLabelPopSeconds(), 0.01)
        Start := GetSimulationElapsedTime()
        loop:
            T := Min((GetSimulationElapsedTime() - Start) / Duration, 1.0)
            U := T - 1.0
            Overshoot := ResultLabelPopOvershoot()
            Back := 1.0 + (Overshoot + 1.0) * U * U * U + Overshoot * U * U
            Label.SetTextSize(Max(BaseSize * (0.3 + 0.7 * Back), 1.0))
            Label.SetTextOpacity(ToOpacity(Min(T * 3.0, 1.0)))
            if (T >= 1.0):
                break
            Sleep(0.0)

    # Fades the text in over ResultBestFadeSeconds
    FadeIn<private>(Text:text_block, Size:float)<suspends>:void =
        Start := GetSimulationElapsedTime()
        loop:
            T := Min((GetSimulationElapsedTime() - Start) / Max(ResultBestFadeSeconds(), 0.01), 1.0)
            Text.SetTextOpacity(ToOpacity(T))
            if (T >= 1.0):
                break
            Sleep(0.0)

# What ShowResultFor passes to CreateWidget
result_time_request<internal> := struct:
    Seconds:float = 0.0
    IsNewBest:logic = false
    Best:?float = false
