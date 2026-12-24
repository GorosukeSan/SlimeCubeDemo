using { /Verse.org/Simulation }

# What happened in one run, as far as missions care (whoever runs the body's flow counts it)
course_run_stats<public> := struct:
    # Seconds the clear took
    Seconds<public>:float = 0.0
    # Times the runner was sent back to a checkpoint (falls, hazards, ghosts)
    Respawns<public>:int = 0
    # Items picked up during the run (effects a map gives from the start do not count)
    Items<public>:int = 0

# What a mission asks for. The name in brackets is the one maps use (course_map_component.MissionKinds, FindMissionKind)
course_mission_kind<public> := enum:
    # [time] Clear within Value seconds
    Time
    # [no_respawn] Clear without being sent back even once
    NoRespawn
    # [no_items] Clear without picking up any item
    NoItems
    # [items] Pick up at least Value items before clearing
    Items

# One mission of a map: an extra goal checked at the moment of the clear. Maps list them as three parallel arrays on course_map_component
#   (MissionIds / MissionKinds / MissionValues), which the level editor's push writes from the map JSON.
#   To add a kind: add it to course_mission_kind and FindMissionKind, then fill in IsAchieved and GetText; it works for every map
course_mission<public> := struct:
    # Name the mission is saved under, unique within its map; never change it after release
    Id<public>:string = ""
    Kind<public>:course_mission_kind = course_mission_kind.Time
    # The kind's number (seconds, count); unused by some kinds
    Value<public>:float = 0.0

# Succeeds if a clear with Stats achieves the mission
(Mission:course_mission).IsAchieved<public>(Stats:course_run_stats)<decides><transacts>:void =
    case (Mission.Kind):
        course_mission_kind.Time => Stats.Seconds <= Mission.Value
        course_mission_kind.NoRespawn => Stats.Respawns = 0
        course_mission_kind.NoItems => Stats.Items = 0
        course_mission_kind.Items => Stats.Items * 1.0 >= Mission.Value

# What the mission asks, as shown to players
(Mission:course_mission).GetText<public>()<transacts>:string =
    Whole := if (Number := Floor[Mission.Value]) then Number else 0
    case (Mission.Kind):
        course_mission_kind.Time => ThemeMissionTimeText(Whole)
        course_mission_kind.NoRespawn => ThemeMissionNoRespawnText
        course_mission_kind.NoItems => ThemeMissionNoItemsText
        course_mission_kind.Items => ThemeMissionItemsText(Whole)

# The name a mission is saved under across all maps
MissionSaveId<public>(MapId:string, Mission:course_mission)<transacts>:string =
    "{MapId}/{Mission.Id}"

# The kind a map's kind name stands for. Fails for a name nobody knows
FindMissionKind<public>(Name:string)<decides><transacts>:course_mission_kind =
    if (Name = "time"):
        course_mission_kind.Time
    else if (Name = "no_respawn"):
        course_mission_kind.NoRespawn
    else if (Name = "no_items"):
        course_mission_kind.NoItems
    else:
        Name = "items"
        course_mission_kind.Items
