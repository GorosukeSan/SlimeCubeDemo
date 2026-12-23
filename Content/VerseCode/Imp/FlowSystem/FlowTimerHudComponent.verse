using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { Library.SceneGraphSystem }
using { Library.WidgetSystem }
using { Library.WidgetSystem.HudKit }
using { CoreSystem }
using { UiSystem }
using { FlowSystem.TooltipKit }

# Timer text during a run (e.g. "TIME 12.34")
TimerMessage<public><localizes>(Time:string):message = "TIME {Time}"

# Role: shows the time on the owner's screen during a run ("TIME 12.34"). Visual only. The time is owned by flow_runner_component on the same entity
#   Shown and hidden on run start and stop (flow_runner_component.RunningChangedEvent). While shown, rewritten every IntervalSeconds
# Placement: the custom character's body entity (same entity as flow_runner_component). May be created at runtime (receives no scene events). If not in PF_Character, flow_runner_component creates it at start
# Same entity: flow_runner_component (if missing, Prints and shows nothing), and the text_hud_component that draws the text (created at start if missing; styled by ThemeTimerText in FlowTheme.verse)
flow_timer_hud_component<public> := class<final_super>(component):

    # Interval for rewriting the timer text (seconds). Default 0.1
    @editable_number(float):
        ToolTip := RunnerTimerIntervalToolTip
        Categories := array{FlowCategory}
        MinValue := option{0.02}
        MaxValue := option{5.0}
    IntervalSeconds<public>:float = 0.1
    # Timer position (vertical screen ratio, 0.0 to 1.0). Used only when the text_hud_component is created at start. Default 0.08
    @editable_number(float):
        ToolTip := RunnerTimerYToolTip
        Categories := array{FlowCategory}
        MinValue := option{0.0}
        MaxValue := option{1.0}
    YRatio<public>:float = 0.08

    var<private> Runner:?flow_runner_component = false
    var<private> Hud:?text_hud_component = false

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        if (Found := Entity.GetComponent[flow_runner_component]):
            set Runner = option{Found}
        else:
            Print("[flow_timer_hud_component] No flow_runner_component on the same entity (the time will not show)")
        if (Found := Entity.GetComponent[text_hud_component]):
            set Hud = option{Found}
        else:
            Timer := ThemeTimerText()
            Made := text_hud_component{Entity := Entity, PositionYRatio := YRatio, TextColor := Timer.Color, TextSize := Timer.Size, BackgroundColor := ThemePanelColor(), BackgroundOpacity := ThemePanelOpacity()}
            Entity.AddComponents(array{Made})
            set Hud = option{Made}

    OnEndSimulation<override>():void =
        set Runner = false
        set Hud = false
        (super:)OnEndSimulation()

    OnSimulate<override>()<suspends>:void =
        if (FoundRunner := Runner?, FoundHud := Hud?):
            loop:
                if (FoundRunner.IsRunning[]):
                    FoundHud.SetText(TimerMessage(FormatSeconds(FoundRunner.GetElapsedSeconds())))
                    FoundHud.Activate()
                    # Keep rewriting until it stops
                    race:
                        AwaitRunning(FoundRunner, false)
                        loop:
                            Sleep(IntervalSeconds)
                            FoundHud.SetText(TimerMessage(FormatSeconds(FoundRunner.GetElapsedSeconds())))
                    FoundHud.Deactivate()
                else:
                    AwaitRunning(FoundRunner, true)

    # Waits until running (Value is true) or stopped (false)
    AwaitRunning<private>(Target:flow_runner_component, Value:logic)<suspends>:void =
        loop:
            Now := Target.RunningChangedEvent.Await()
            if (Now = Value):
                break
