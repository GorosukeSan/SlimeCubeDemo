using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { Library.SceneGraphSystem }
using { /Fortnite.com/Characters }
using { /Fortnite.com/Game }
using { /Fortnite.com/Playspaces }
using { CourseSystem }
using { SaveSystem.TooltipKit }

# What it does: keeps the best times and the achieved missions in the player's save data (save_data.BestSeconds / MissionIds).
#   Times: when a player is first seen, the saved times are put into the record owner (course_record_component), so cleared maps and unlocks
#     carry over from earlier sessions; every new best is saved
#   Missions work the same way: loaded into the record owner when the player is first seen, saved when a new one is achieved
# Placement: the same entity as course_record_component (the game root)
# When: from start until it stops (looks for new players every CheckSeconds)
# Notes: every access goes through the save functions, which check Player.IsActive[]. Map ids to load come from the maps in the world, so a saved
#   time for a map that no longer exists is simply left alone in the save data
save_record_sync_component<public> := class<final_super>(component):

    # Seconds between looks for players who have not been loaded yet. Default 1
    @editable:
        ToolTip := SaveCheckSecondsToolTip
        Categories := array{SaveCategory}
    CheckSeconds<public>:float = 1.0

    var<private> Loaded:[player]logic = map{}
    var<private> Subscription:?cancelable = false
    var<private> MissionSubscription:?cancelable = false

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        if (Record := Entity.GetComponent[course_record_component]):
            set Subscription = option{Record.BestChangedEvent.Subscribe(OnBestChanged)}
            set MissionSubscription = option{Record.MissionAchievedEvent.Subscribe(OnMissionAchieved)}
        else:
            Print("[save_record_sync_component] No course_record_component on the same entity")

    OnEndSimulation<override>():void =
        Subscription.CancelIfSet()
        set Subscription = false
        MissionSubscription.CancelIfSet()
        set MissionSubscription = false
        (super:)OnEndSimulation()

    OnSimulate<override>()<suspends>:void =
        loop:
            if (Playspace := Entity.GetPlayspaceForEntity[], Record := Entity.GetComponent[course_record_component]):
                for (Player : Playspace.GetPlayers(), not Loaded[Player], Player.IsActive[]):
                    if (set Loaded[Player] = true) {}
                    Load(Player, Record)
            Sleep(Max(CheckSeconds, 0.1))

    # Puts the player's saved best times and achieved missions into the record owner
    Load<private>(Player:player, Record:course_record_component):void =
        if (Data := Player.GetSaveData[]):
            for (MapId -> Seconds : Data.BestSeconds):
                Record.RecordTime(Player, MapId, Seconds)
            for (SaveId : Data.MissionIds):
                Record.RecordMissionId(Player, SaveId)

    OnMissionAchieved<private>(Payload:tuple(agent, string)):void =
        if (Player := player[Payload(0)]):
            Player.AddMissionId(Payload(1))

    OnBestChanged<private>(Payload:tuple(agent, string, float)):void =
        if (Player := player[Payload(0)]):
            Player.SaveBestSeconds(Payload(1), Payload(2))
