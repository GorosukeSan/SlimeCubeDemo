using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { Library.SceneGraphSystem }
using { Library.PlayerSystem }
using { Library.CharacterSystem }
using { Library.WidgetSystem }
using { Library.WidgetSystem.HudKit }
using { CoreSystem }
using { UiSystem }
using { CourseSystem }
using { FlowSystem.TooltipKit }

# What it does: the missions of a map during play. When a player starts a map that has missions, they are listed at the bottom of the screen for
#   ShowSeconds (achieved ones with a filled star). Missions open from the second play of a stage on (course_record_component.AreMissionsOpen:
#   the stage has been cleared once); the first clear only announces that they are now open. At the clear each mission is checked against the run (time, respawns, items picked up:
#   flow_runner_component.GetRunStats); newly achieved ones are recorded with the record owner (course_record_component; the save system stores them) and announced
# Placement: the game root (same entity as flow_game_component)
# Events: AchievedEvent (player, map, mission) for every newly achieved mission
# Requires: flow_game_component on the same entity. The missions themselves are on each map (course_map_component.MissionIds / Kinds / Values)
flow_mission_component<public> := class<final_super>(component):

    # Seconds the mission list stays on screen at the start of a run and after a clear. Default 5
    @editable:
        ToolTip := MissionShowSecondsToolTip
        Categories := array{FlowMissionCategory}
    ShowSeconds<public>:float = 5.0

    AchievedEventInternal<private><final>:event(tuple(agent, course_map_component, course_mission)) = event(tuple(agent, course_map_component, course_mission)){}

    # Fires with (player, map, mission) each time a mission is achieved for the first time (Await / Subscribe; cannot be signaled from outside)
    AchievedEvent<public><final>:listenable(tuple(agent, course_map_component, course_mission)) = MakeProxyListenable(AchievedEventInternal)

    var<private> Subscriptions:[]cancelable = array{}
    var<private> Notice:?hud_notice = false
    # Players whose current run counts for missions (decided when the run starts)
    var<private> Counting:[agent]logic = map{}

    OnSimulate<override>()<suspends>:void =
        Made := Entity.MakeHudNotice(ThemeMissionNoticeYRatio(), ThemeMissionNoticeTextSize(), ?TextColor := ThemeWhite(), ?BackgroundColor := ThemePanelColor(), ?BackgroundOpacity := ThemePanelOpacity())
        set Notice = option{Made}
        Sleep(0.0)
        if (Game := Entity.GetComponent[flow_game_component]):
            set Subscriptions += array{Game.ClearedEvent.Subscribe(OnCleared), Game.StateChangedEvent.Subscribe(OnStateChanged)}
        else:
            Print("[flow_mission_component] No flow_game_component on the same entity")

    OnEndSimulation<override>():void =
        for (Each : Subscriptions):
            Each.Cancel()
        set Subscriptions = array{}
        set Notice = false
        (super:)OnEndSimulation()

    # Succeeds if Agent has achieved Mission of Map (asks the record owner, course_record_component)
    IsAchieved<public>(Agent:agent, Map:course_map_component, Mission:course_mission)<decides><transacts>:void =
        Entity.FindCourseRecord[].IsMissionAchieved[Agent, Map.MapId, Mission]

    # A run started: list the map's missions
    OnStateChanged<private>(Payload:tuple(agent, ?core_state_tag)):void =
        Agent := Payload(0)
        if (Agent.HasPlayerTag[core_playing_tag], Map := Entity.FindCourseMapOf[Agent], Map.GetMissions().Length > 0):
            Open := logic{Entity.FindCourseRecord[].AreMissionsOpen[Agent, Map.MapId]}
            if (set Counting[Agent] = Open) {}
            if (Open?):
                Show(Agent, "{MissionListHead}{ListText(Agent, Map, array{})}")

    OnCleared<private>(Payload:tuple(agent, course_map_component, float)):void =
        Agent := Payload(0)
        Map := Payload(1)
        Missions := Map.GetMissions()
        if (Missions.Length > 0, not Counting[Agent]?):
            # The first clear: nothing is checked, the missions are open from the next play
            Show(Agent, MissionsOpenedText)
        else if (Missions.Length > 0, Record := Entity.FindCourseRecord[]):
            Counted := if (Motor := Entity.FindCharacterMotorFor[Agent], Runner := Motor.Entity.GetComponent[flow_runner_component]) then Runner.GetRunStats() else course_run_stats{}
            Stats := course_run_stats{Seconds := Payload(2), Respawns := Counted.Respawns, Items := Counted.Items}
            var New:[]course_mission = array{}
            for (Mission : Missions, Mission.IsAchieved[Stats]):
                Added := Record.RecordMission(Agent, Map.MapId, Mission)
                if (Added?):
                    set New += array{Mission}
                    AchievedEventInternal.Signal((Agent, Map, Mission))
            Head := if (New.Length > 0) then MissionClearHead else MissionListHead
            Show(Agent, "{Head}{ListText(Agent, Map, New)}")

    # The missions in one line: a filled star for achieved ones (New ones marked), an empty star for the rest
    ListText<private>(Agent:agent, Map:course_map_component, New:[]course_mission)<transacts>:string =
        var Text:string = ""
        for (Mission : Map.GetMissions()):
            IsNew := logic{New.Find[Mission]}
            Mark := if (IsNew?) then "{ThemeMissionDoneMark} {MissionNewWord} " else if (IsAchieved[Agent, Map, Mission]) then "{ThemeMissionDoneMark} " else "{ThemeMissionOpenMark} "
            set Text = if (Text = "") then "{Mark}{Mission.GetText()}" else "{Text}     {Mark}{Mission.GetText()}"
        Text

    Show<private>(Agent:agent, Text:string):void =
        if (Found := Notice?):
            Found.ShowForSeconds(Agent, StringToMessage(Text), ShowSeconds)
