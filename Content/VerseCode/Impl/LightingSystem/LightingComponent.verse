using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Fortnite.com/Devices }
using { Library.PlayerSystem }
using { Package.CharacterSystem }
using { Library.SceneGraphSystem }
using { CoreSystem }
using { LightingSystem.TooltipKit }
using { CourseSystem }
using { Package.DaySkySystem }

# Which preset to use when several players are in different maps (the Day Sequence is one per world, so everyone sees the same thing)
lighting_rule<public> := enum:
    # The brightest preset (day if even one player is in the lobby, the result or a normal stage). Default
    Brightest
    # The darkest preset (dark if even one player is in a dark stage)
    Darkest

# What it does: switches the time of day (preset). When the preset changes, writes its look (LightingLookOf in LightingLook.verse) to the level's
#   one Day Sequence Device. The device sends the values to every player
#   Choosing the preset: every PollSeconds, decide the preset each player needs and pick one by Rule
#     Per player: course_map_component.LightingPreset of the map they are in (CourseSystem's FindCourseMapOf; from joining the map's group until leaving).
#       If they are in no map (lobby, result) or the map's value is empty: LightingDefaultPresetName (day)
#     Several players: Rule (default Brightest). Day if there are no players
#     Priority: ForcePreset (@editable; for trying looks) > SetPresetOverride (code) > player locations
#   Preset names and their brightness order are in LightingSystem's LightingTheme.verse (LightingPresetNames / LightingPresetBrightness). Unknown names become day, with one Print
# Placement: the top-level entity Lighting (no children)
# When: writes the current preset one frame after start, then until it stops (writes only on change)
# Tags: lighting_tag on this entity
# From outside: GetPresetName / SetPresetOverride
# Requires / notes: set DaySequence to the level's Day Sequence Device (DaySeq_Day). Give that device the day look in the Details panel, so the level already
#   looks right before the first write. No other Day Sequence Device may be active in the level: its settings would cover the parts a look leaves out
lighting_component<public> := class<final_super>(component):

    # The Day Sequence Device the looks are written to
    @editable:
        ToolTip := LightingDaySequenceToolTip
        Categories := array{LightingCategory}
    DaySequence<public>:day_sequence_device = day_sequence_device{}
    # Not used. The three channels stay so that placed values keep loading
    @editable:
        ToolTip := LightingDayChannelToolTip
        Categories := array{LightingCategory}
    DayChannel<public>:channel_device = channel_device{}
    @editable:
        ToolTip := LightingDuskChannelToolTip
        Categories := array{LightingCategory}
    DuskChannel<public>:channel_device = channel_device{}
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
    # Name of the current preset (the last one written)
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
        DaySequence.ShowLook(LightingLookOf(TargetName))
        GameLog("lighting: {TargetName}")
        loop:
            Sleep(PollSeconds)
            Next := DesiredName()
            if (Next <> TargetName):
                set TargetName = Next
                GameLog("lighting: to {Next}")
                DaySequence.ShowLook(LightingLookOf(Next))

    # Name of the current preset
    GetPresetName<public>()<transacts>:string =
        TargetName

    # Sets the preset from code (takes priority over player locations; a non-empty ForcePreset wins). An empty name clears it. Written on the next re-check (within PollSeconds)
    SetPresetOverride<public>(Name:string):void =
        if (Name = ""):
            set Override = false
        else:
            set Override = option{Name}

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
