using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Fortnite.com/Devices }
using { Library.PlayerSystem }
using { Library.CharacterSystem }
using { Library.SceneGraphSystem }
using { CoreSystem }
using { LightingSystem.TooltipKit }
using { CourseSystem }

# Which preset to use when several players are in different maps (the Day Sequence is one per world, so everyone sees the same thing)
lighting_rule<public> := enum:
    # The brightest preset (day if even one player is in the lobby, the result or a normal stage). Default
    Brightest
    # The darkest preset (dark if even one player is in a dark stage)
    Darkest

# What it does: switches the time of day (preset). When the preset changes, transmits on that preset's channel_device (Transmit)
#   The level's Day Sequence Device cannot be driven from Verse (as of v43.00), so the channel_device's "on received"
#   is wired through editor events to FadeIn / FadeOut of the Day Sequence Devices (placed and wired in the level)
#   Choosing the preset: every PollSeconds, decide the preset each player needs and pick one by Rule
#     Per player: course_map_component.LightingPreset of the map they are in (CourseSystem's FindCourseMapOf; from joining the map's group until leaving).
#       If they are in no map (lobby, result) or the map's value is empty: LightingDefaultPresetName (day)
#     Several players: Rule (default Brightest). Day if there are no players
#     Priority: ForcePreset (@editable; for trying looks) > SetPresetOverride (code) > player locations
#   Preset names and their brightness order are in LightingSystem's LightingTheme.verse (LightingPresetNames / LightingPresetBrightness). Unknown names become day, with one Print
# Placement: the top-level entity Lighting (no children)
# When: sends the current preset one frame after start, then until it stops (sends only on change)
# Tags: lighting_tag on this entity
# From outside: GetPresetName / SetPresetOverride
# Requires / notes: set DayChannel / DuskChannel / DarkChannel to the level's channel_devices (Channel_Day etc.). Nothing is sent for a preset whose channel is not set
#   The Day Sequence look (time of day, sky light, stars, etc.) is decided in the editor (the values that come with the level are provisional)
lighting_component<public> := class<final_super>(component):

    # Channel to transmit on when switching to day (FadeOut the dusk and night Day Sequences)
    @editable:
        ToolTip := LightingDayChannelToolTip
        Categories := array{LightingCategory}
    DayChannel<public>:channel_device = channel_device{}
    # Channel to transmit on when switching to dusk
    @editable:
        ToolTip := LightingDuskChannelToolTip
        Categories := array{LightingCategory}
    DuskChannel<public>:channel_device = channel_device{}
    # Channel to transmit on when switching to night (dark)
    @editable:
        ToolTip := LightingDarkChannelToolTip
        Categories := array{LightingCategory}
    DarkChannel<public>:channel_device = channel_device{}
    # Interval for re-checking player locations (seconds). Default 0.25
    @editable_number(float):
        ToolTip := LightingPollSecondsToolTip
        Categories := array{LightingCategory}
        MinValue := option{0.05}
        MaxValue := option{5.0}
    PollSeconds<public>:float = 0.25
    # How to choose when several players are in different maps. Default Brightest
    @editable:
        ToolTip := LightingRuleToolTip
        Categories := array{LightingCategory}
    Rule<public>:lighting_rule = lighting_rule.Brightest
    # If not empty, always use the preset with this name (for trying looks). Default empty
    @editable:
        ToolTip := LightingForcePresetToolTip
        Categories := array{LightingCategory}
    ForcePreset<public>:string = ""

    RoleTags<private>:core_entity_tags = core_entity_tags{}
    # Name of the current preset (the last one sent)
    var<private> TargetName:string = ""
    var<private> Override:?string = false
    # So that an unknown name is Printed only once
    var<private> WarnedNames:[]string = array{}

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        RoleTags.Add(Entity, lighting_tag{})

    OnEndSimulation<override>():void =
        RoleTags.RemoveAll()
        set Override = false
        (super:)OnEndSimulation()

    OnSimulate<override>()<suspends>:void =
        # Wait until players and bodies are ready
        Sleep(0.0)
        set TargetName = DesiredName()
        Send(TargetName)
        GameLog("lighting: {TargetName}")
        # A Transmit right after start did not reach the Day Sequence (v43.00; dusk and night stayed enabled), so resend the current preset a little later
        spawn{ResendAtStart()}
        loop:
            Sleep(PollSeconds)
            Next := DesiredName()
            if (Next <> TargetName):
                set TargetName = Next
                GameLog("lighting: to {Next}")
                Send(Next)

    ResendAtStart<private>()<suspends>:void =
        for (Delay : array{1.0, 2.0, 4.0}):
            Sleep(Delay)
            Send(TargetName)

    # Name of the current preset
    GetPresetName<public>()<transacts>:string =
        TargetName

    # Sets the preset from code (takes priority over player locations; a non-empty ForcePreset wins). An empty name clears it. Sent on the next re-check (within PollSeconds)
    SetPresetOverride<public>(Name:string):void =
        if (Name = ""):
            set Override = false
        else:
            set Override = option{Name}

    # Transmits on the channel of preset Name (unknown names mean day)
    Send<private>(Name:string):void =
        NoAgent:?agent = false
        if (Name = "dark"):
            DarkChannel.Transmit(NoAgent)
        else if (Name = "dusk"):
            DuskChannel.Transmit(NoAgent)
        else:
            DayChannel.Transmit(NoAgent)

    # Name of the preset that should be active now (ForcePreset > SetPresetOverride > player locations and Rule)
    DesiredName<private>()<transacts>:string =
        if (ForcePreset <> ""):
            return KnownName(ForcePreset)
        if (Name := Override?):
            return KnownName(Name)
        Default := LightingDefaultPresetName()
        Needed := for (Slot : FindSlots()):
            KnownName(NeededFor(Slot.Player, Default))
        ChooseByRule(Needed, Default)

    FindSlots<private>()<transacts>:[]player_slot_component =
        if (Manager := Entity.FindScopedComponent[player_manager_component]) then Manager.GetSlots() else array{}

    # Preset Agent needs: LightingPreset of the map they are running (Default if empty or they are in no map)
    NeededFor<private>(Agent:agent, Default:string)<transacts>:string =
        if (Map := Entity.FindCourseMapOf[Agent], Map.LightingPreset <> ""):
            Map.LightingPreset
        else:
            Default

    # Picks one from Names (the preset each player needs) by Rule. Default if empty
    ChooseByRule<private>(Names:[]string, Default:string)<transacts>:string =
        var Best:string = Default
        var BestBrightness:float = 0.0
        var Found:logic = false
        for (Name : Names):
            Brightness := LightingPresetBrightness(Name)
            if (not Found? or (Rule = lighting_rule.Brightest and Brightness > BestBrightness) or (Rule = lighting_rule.Darkest and Brightness < BestBrightness)):
                set Best = Name
                set BestBrightness = Brightness
                set Found = true
        Best

    # Returns Name if it is a known preset, otherwise the default preset (one Print)
    KnownName<private>(Name:string)<transacts>:string =
        if (LightingPresetNames().Find[Name]):
            return Name
        if (not WarnedNames.Find[Name]):
            set WarnedNames += array{Name}
            Print("[lighting_component] Preset '{Name}' does not exist (see LightingPresetNames in LightingTheme.verse of LightingSystem). Using the default preset")
        LightingDefaultPresetName()
