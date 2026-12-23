using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/Colors }
using { WidgetSystem }

# Role: a line of text on the screen that a component can show to one person at a time (whose turn it is, the goals of a stage, a result).
#   Built on text_hud_component: MakeHudNotice puts a text HUD on a child entity of its own, so the owner may carry other widgets.
#   The text is per person: SetFor keeps it until changed, ShowForSeconds takes it away again (a newer text is never hidden by an older timer), ClearFor removes it
# Placement: not a component (created in code with Entity.MakeHudNotice). It goes away together with the entity it was made under
hud_notice<public> := class<internal>:
    # The text HUD that draws the line (on a child entity of the entity the notice was made under)
    Hud<public>:text_hud_component

    # Shows Text to Agent until it is changed or cleared
    SetFor<public>(Agent:agent, Text:message):void =
        # A HUD made at runtime is not showing until told to, and a player may have arrived after it was
        Hud.Activate()
        Hud.ShowFor(Agent)
        Hud.SetTextFor(Agent, Text)

    # Shows Text to Agent for Seconds (text_hud_component's SetTextForSeconds: a newer text is never cleared by an older timer)
    ShowForSeconds<public>(Agent:agent, Text:message, Seconds:float):void =
        Hud.Activate()
        Hud.ShowFor(Agent)
        Hud.SetTextForSeconds(Agent, Text, Seconds)

    # Takes Agent's text off the screen (an empty text draws nothing)
    ClearFor<public>(Agent:agent):void =
        Hud.SetTextFor(Agent, StringToMessage(""))

# Makes a notice under Parent: a line of text of TextSize (pixels at 1080p; 0 uses Fortnite's default size) at YRatio down the screen (0 top .. 1 bottom), centered.
#   TextColor is the text's color; BackgroundColor / BackgroundOpacity are the panel behind it (opacity 0 shows no panel)
(Parent:entity).MakeHudNotice<public>(YRatio:float, TextSize:float, ?TextColor:color = NamedColors.White, ?BackgroundColor:color = NamedColors.Black, ?BackgroundOpacity:float = 0.0):hud_notice =
    Holder := entity{}
    Parent.AddEntities(array{Holder})
    Made := text_hud_component{Entity := Holder, PositionYRatio := YRatio, TextColor := TextColor, TextSize := TextSize, BackgroundColor := BackgroundColor, BackgroundOpacity := BackgroundOpacity}
    Holder.AddComponents(array{Made})
    hud_notice{Hud := Made}
