using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/Random }
using { /Verse.org/SpatialMath }
using { /UnrealEngine.com/Temporary/UI }
using { /UnrealEngine.com/Temporary/SpatialMath }
using { /Fortnite.com/Characters }
using { Library.SceneGraphSystem }
using { Library.MovementSystem }
using { Library.WidgetSystem }
using { Library.WidgetSystem.PointerKit }
using { VerseAsset.UI }
using { UiSystem.TooltipKit }

# What it does: the transition that covers the screen (respawn, entering a map, clear to result screen). Drives Progress of the full-screen material (M_Transition) 0 -> 1 to cover and 1 -> 0 to reveal
#   Cover / Reveal: each cover picks a random pattern (Pattern; the 10 in the theme's TransitionRandomPatterns), never the same twice in a row. Centered on the screen center. Not a plain opacity fade
#   CoverFrom / RevealFrom: cover / reveal with a given center (the material's CenterX / CenterY; screen ratio), pattern and duration. Used for the clear transition (covers with the burst from the crystal's position, reveals in a circle from the result stand position)
#   The center is derived from a world position with ScreenRatioFor (the player's current camera) / ScreenRatioInView (a camera defined in code), using WidgetWorldToScreen from the Library's WidgetSystem/PointerKit
#   Progress is set every frame (Sleep(0.0)) from elapsed time. When a new cover / reveal starts for the same player, the previous one stops there (an interrupted Reveal does not remove the widget)
#   Pattern numbers and center rules are in UiTransitionTheme.verse
# Placement: an entity with an owner (inside the loadout character). If missing, the game flow creates it there at start. Audience = Chosen, Hud (does not take input), frontmost
#   Created at runtime, so scene_event does not reach it (v43.00). Call the functions below directly from outside
# From outside: Cover(Agent) / Reveal(Agent) / CoverFrom(Agent, Center, ?Pattern, ?Seconds) / RevealFrom(Agent, Center, ?Pattern, ?Seconds) (all <suspends>; they wait until done). After Reveal / RevealFrom the widget is removed from the screen
#   ScreenRatioFor(Agent, WorldPosition) / ScreenRatioInView(View, FieldOfViewDegrees, WorldPosition): compute the screen ratio to pass as the center (the screen center if it cannot be computed)
# Unverified: whether DeprojectViewportToWorld (ScreenRatioFor) returns the orientation of the custom character's camera (Orbit). If not, it falls back to the viewpoint (fort_character) calculation or the screen center
ui_screen_transition_component<public> := class<final_super>(player_widget_component):

    Mode<override>:player_widget_mode = player_widget_mode.Hud
    Audience<override>:player_widget_audience = player_widget_audience.Chosen
    ZOrder<override>:int = 20000

    # Seconds taken to cover (Cover, and CoverFrom without Seconds). Default 0.3
    @editable_number(float):
        ToolTip := TransitionCoverSecondsToolTip
        Categories := array{UiCategory}
        MinValue := option{0.05}
        MaxValue := option{5.0}
    CoverSeconds<public>:float = 0.3
    # Seconds taken to reveal (Reveal, and RevealFrom without Seconds). Default 0.35
    @editable_number(float):
        ToolTip := TransitionRevealSecondsToolTip
        Categories := array{UiCategory}
        MinValue := option{0.05}
        MaxValue := option{5.0}
    RevealSeconds<public>:float = 0.35

    var<private> Materials:[agent]M_Transition = map{}
    var<private> LastPattern:int = -1
    # Per-player motion token. Incremented when a new cover / reveal starts, which stops the old one
    var<private> Tokens:[agent]int = map{}

    CreateWidget<override>(View:widget_view):widget =
        Made := M_Transition{}
        set Made.Progress = 0.0
        CoverColor := ThemeTransitionColor()
        set Made.ColorR = CoverColor.R
        set Made.ColorG = CoverColor.G
        set Made.ColorB = CoverColor.B
        set Made.CenterX = 0.5
        set Made.CenterY = 0.5
        if (set Materials[View.Player] = Made) {}
        Root := canvas{}
        Root.AddWidget(MakeFullScreenSlot(material_block{DefaultImage := Made}))
        spawn{ForgetWhenHidden(View)}
        Root

    # Cover Agent's screen (random pattern, centered on the screen center, Progress 0 -> 1 over CoverSeconds). Waits until fully covered
    Cover<public>(Agent:agent)<suspends>:void =
        CoverFrom(Agent, ScreenCenter())

    # Cover Agent's screen around the screen ratio Center (top left 0,0 to bottom right 1,1). Waits until fully covered
    #   Pattern: pattern number (TransitionPattern... in UiTransitionTheme). Random if omitted. Seconds: duration. CoverSeconds if omitted
    CoverFrom<public>(Agent:agent, Center:vector2, ?Pattern:?int = false, ?Seconds:?float = false)<suspends>:void =
        ShowFor(Agent)
        # Wait (a few frames) until the widget is added and CreateWidget has been called
        var Tries:int = 0
        loop:
            if (Materials[Agent] or Tries >= 10):
                break
            set Tries += 1
            Sleep(0.0)
        if (Made := Materials[Agent]):
            Token := NextToken(Agent)
            Chosen := if (Given := Pattern?) then Given else PickPattern()
            set Made.Pattern = Chosen * 1.0
            SetCenter(Made, Center)
            Duration := if (Given := Seconds?) then Given else CoverSeconds
            Animate(Agent, Token, Made, 0.0, 1.0, Duration)

    # Reveal Agent's screen (same pattern and center as the cover, Progress 1 -> 0 over RevealSeconds). Removes the widget when done
    Reveal<public>(Agent:agent)<suspends>:void =
        if (Made := Materials[Agent]):
            Token := NextToken(Agent)
            Finished := Animate(Agent, Token, Made, 1.0, 0.0, RevealSeconds)
            if (Finished?):
                HideFor(Agent)
        else:
            HideFor(Agent)

    # Reveal Agent's screen around the screen ratio Center. Removes the widget when done
    #   Pattern: pattern number. Keeps the cover's pattern if omitted. Seconds: duration. RevealSeconds if omitted
    #   Call after the cover has completed (Progress = 1). The whole screen is the cover color then, so changing the pattern / center is not visible
    RevealFrom<public>(Agent:agent, Center:vector2, ?Pattern:?int = false, ?Seconds:?float = false)<suspends>:void =
        if (Made := Materials[Agent]):
            Token := NextToken(Agent)
            if (Given := Pattern?):
                set Made.Pattern = Given * 1.0
            SetCenter(Made, Center)
            Duration := if (Given := Seconds?) then Given else RevealSeconds
            Finished := Animate(Agent, Token, Made, 1.0, 0.0, Duration)
            if (Finished?):
                HideFor(Agent)
        else:
            HideFor(Agent)

    # Screen ratio where WorldPosition appears in Agent's current camera (pulled inward by TransitionCenterMargin)
    #   1. The player's camera (orientation and field of view derived from DeprojectViewportToWorld; works for any camera)
    #   2. Failing that, the viewpoint (fort_character's view origin / direction, horizontal field of view TransitionFallbackFovDegrees, 16:9)
    #   3. If neither works (behind the camera etc.), the screen center
    ScreenRatioFor<public>(Agent:agent, WorldPosition:(/Verse.org/SpatialMath:)vector3)<transacts>:vector2 =
        Margin := TransitionCenterMargin()
        if (Player := player[Agent], Ratio := Player.ProjectToScreenRatio[WorldPosition]):
            ClampScreenRatio(Ratio, ?Margin := Margin)
        else if (Character := Agent.GetFortCharacter[], Ratio := ProjectToScreenRatioAlong[Character.GetViewOrigin(), Character.GetViewDirection(), TransitionFallbackFovDegrees(), WorldPosition]):
            ClampScreenRatio(Ratio, ?Margin := Margin)
        else:
            ScreenCenter()

    # Screen ratio where WorldPosition appears for a camera at View with a horizontal field of view of FieldOfViewDegrees (16:9), pulled inward by TransitionCenterMargin. The screen center if behind the camera
    #   Use this right after switching to a fixed camera you placed yourself (the result stage): ScreenRatioFor gets the server's camera info late and would compute with the camera from before the switch
    ScreenRatioInView<public>(View:(/Verse.org/SpatialMath:)transform, FieldOfViewDegrees:float, WorldPosition:(/Verse.org/SpatialMath:)vector3)<transacts>:vector2 =
        if (Ratio := ProjectToScreenRatioInView[View, FieldOfViewDegrees, WorldPosition]):
            ClampScreenRatio(Ratio, ?Margin := TransitionCenterMargin())
        else:
            ScreenCenter()

    # Every frame (Sleep(0.0)), set Progress from elapsed time (smoothstep: slow start, slow end)
    #   Returns true if it ran to the end. If a new motion starts for the same player (the token changes), it stops there and returns false
    Animate<private>(Agent:agent, Token:int, Made:M_Transition, From:float, To:float, Seconds:float)<suspends>:logic =
        Start := GetSimulationElapsedTime()
        var Finished:logic = false
        loop:
            if (not IsCurrentToken[Agent, Token]):
                break
            T := if (Seconds > 0.0) then Min((GetSimulationElapsedTime() - Start) / Seconds, 1.0) else 1.0
            Eased := SmoothStep(T)
            set Made.Progress = From + (To - From) * Eased
            if (T >= 1.0):
                set Finished = true
                break
            Sleep(0.0)
        Finished

    SetCenter<private>(Made:M_Transition, Center:vector2):void =
        set Made.CenterX = Center.X
        set Made.CenterY = Center.Y

    ScreenCenter<private>()<computes>:vector2 = vector2{X := 0.5, Y := 0.5}

    # Advance Agent's motion token by one and return it (stops the previous motion)
    NextToken<private>(Agent:agent)<transacts>:int =
        Next := (Tokens[Agent] or 0) + 1
        if (set Tokens[Agent] = Next) {}
        Next

    IsCurrentToken<private>(Agent:agent, Token:int)<decides><transacts>:void =
        Tokens[Agent] = Token

    # Pick a pattern from the theme's TransitionRandomPatterns that differs from the last one (the only one if there is one; 0 if empty)
    PickPattern<private>()<transacts>:int =
        RandomPatterns := TransitionRandomPatterns()
        Count := RandomPatterns.Length
        if (Count <= 1):
            return RandomPatterns[0] or 0
        var Index:int = GetRandomInt(0, Count - 1)
        if (RandomPatterns[Index] = LastPattern):
            set Index = Mod[Index + 1, Count] or 0
        Picked := RandomPatterns[Index] or 0
        set LastPattern = Picked
        Picked

    ForgetWhenHidden<private>(View:widget_view)<suspends>:void =
        View.HiddenEvent.Await()
        set Materials = Materials.RemoveKey(View.Player)
