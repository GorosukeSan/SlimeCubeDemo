using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { Library.SceneGraphSystem }
using { CoreSystem }

# One player's record (map ID -> best time)
course_player_record<internal> := class:
    var BestSeconds<internal>:[string]float = map{}
    # Missions achieved, as MissionSaveId ("<MapId>/<mission id>")
    var Missions<internal>:[]string = array{}

# Role: owner of the per-player course records (best time per map) and of the map unlock check
#   Held here rather than on the body (the loadout's custom character), so it survives rebuilding the body. It knows nothing about save data: a component on the same entity may copy it to and from there (BestChangedEvent / MissionAchievedEvent, RecordTime / RecordMissionId)
# Placement: one in the world, on the game root entity (PF_Game). If missing, the game flow on that entity creates it at start
# How to find: Entity.FindCourseRecord[] (searches the world for the course_record_tag tag)
# From outside: RecordTime / GetBestSeconds / IsCleared / IsUnlocked / Forget
# Events: BestChangedEvent (the player, map ID, seconds)
course_record_component<public> := class<final_super>(component):

    BestChangedEventInternal<private><final>:event(tuple(agent, string, float)) = event(tuple(agent, string, float)){}

    # Fires with (the player, map ID, seconds) each time someone improves a best time (including a first clear) (Await / Subscribe; cannot be signaled from outside)
    BestChangedEvent<public><final>:listenable(tuple(agent, string, float)) = MakeProxyListenable(BestChangedEventInternal)

    MissionAchievedEventInternal<private><final>:event(tuple(agent, string)) = event(tuple(agent, string)){}

    # Fires with (the player, the mission's save id "<MapId>/<mission id>") each time a mission is achieved for the first time
    MissionAchievedEvent<public><final>:listenable(tuple(agent, string)) = MakeProxyListenable(MissionAchievedEventInternal)

    RoleTags<private>:core_entity_tags = core_entity_tags{}
    # Per-player records (Forget removes them when the player leaves)
    var<private> Records:[player]course_player_record = map{}

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        RoleTags.Add(Entity, course_record_tag{})

    OnEndSimulation<override>():void =
        RoleTags.RemoveAll()
        set Records = map{}
        (super:)OnEndSimulation()

    # Records that Agent cleared MapId in Seconds seconds. Returns true if the best time improved (including the first time)
    RecordTime<public>(Agent:agent, MapId:string, Seconds:float):logic =
        if (Player := player[Agent]):
            Record := GetRecord(Player)
            if (Best := Record.BestSeconds[MapId], Best <= Seconds):
                return false
            if (set Record.BestSeconds[MapId] = Seconds) {}
            BestChangedEventInternal.Signal((Agent, MapId, Seconds))
            true
        else:
            false

    # Records that Agent achieved Mission of MapId. true if it is new (then MissionAchievedEvent fires)
    RecordMission<public>(Agent:agent, MapId:string, Mission:course_mission):logic =
        RecordMissionId(Agent, MissionSaveId(MapId, Mission))

    # The same by save id ("<MapId>/<mission id>"); what loads earlier achievements uses this
    RecordMissionId<public>(Agent:agent, SaveId:string):logic =
        if (Player := player[Agent], Record := GetRecord(Player), not Record.Missions.Find[SaveId]):
            set Record.Missions += array{SaveId}
            MissionAchievedEventInternal.Signal((Agent, SaveId))
            true
        else:
            false

    # Succeeds once Agent may take on the missions of MapId: from the second play on, i.e. after the stage has been cleared once
    #   (the first play is for getting to know the stage)
    AreMissionsOpen<public>(Agent:agent, MapId:string)<decides><transacts>:void =
        GetBestSeconds[Agent, MapId]

    # Succeeds if Agent has achieved Mission of MapId
    IsMissionAchieved<public>(Agent:agent, MapId:string, Mission:course_mission)<decides><transacts>:void =
        Records[player[Agent]].Missions.Find[MissionSaveId(MapId, Mission)]

    # Agent's best time for MapId (seconds). Fails if not cleared yet
    GetBestSeconds<public>(Agent:agent, MapId:string)<decides><transacts>:float =
        Records[player[Agent]].BestSeconds[MapId]

    # Succeeds if Agent has ever cleared MapId
    IsCleared<public>(Agent:agent, MapId:string)<decides><transacts>:void =
        GetBestSeconds[Agent, MapId]

    # Succeeds if Agent can select Map (Map.RequiresMapId is empty, or that map is already cleared). The only place that decides unlocks
    IsUnlocked<public>(Agent:agent, Map:course_map_component)<decides><transacts>:void =
        Map.RequiresMapId = "" or IsCleared[Agent, Map.RequiresMapId]

    # Deletes Player's record (when they leave)
    Forget<public>(Player:player):void =
        set Records = Records.RemoveKey(Player)

    GetRecord<private>(Player:player)<transacts>:course_player_record =
        if (Found := Records[Player]):
            Found
        else:
            Made := course_player_record{}
            if (set Records[Player] = Made) {}
            Made

# The world's record owner (course_record_component on the course_record_tag entity). Fails if missing
(InEntity:entity).FindCourseRecord<public>()<decides><transacts>:course_record_component =
    Found := for (Tagged : InEntity.FindWorldTagged(course_record_tag), Record := Tagged.GetComponent[course_record_component]):
        Record
    Found[0]
