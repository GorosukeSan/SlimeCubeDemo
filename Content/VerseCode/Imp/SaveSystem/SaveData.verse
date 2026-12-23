using { /Verse.org/Simulation }
using { /Fortnite.com/Characters }

# The save data of one player. THE ONLY persistable data of this game: keep everything saved in here.
#   Rules (a published island keeps reading old saves):
#     - never remove, rename or retype a member once the island is published; only add new members (with a default value)
#     - touch it only through the functions below: every one of them checks Player.IsActive[] first (save data of a player who left cannot be used)
#     - the Library never holds save data; this file belongs to the game
save_data<public> := class<final><persistable>:
    # Layout version, for later migrations. 1 = first release
    Version<public>:int = 1
    # Ids unlocked in collections (entry ids are unique in the game's one collection, so no category prefix is needed)
    CollectionIds<public>:[]string = array{}
    # Best clear time per map, in seconds, keyed by MapId
    BestSeconds<public>:[string]float = map{}
    # Missions achieved, as "<MapId>/<mission id>"
    MissionIds<public>:[]string = array{}

# The table the game saves (weak_map(player, ...) at module scope = save data). Do not add another one
var SaveTable<internal>:weak_map(player, save_data) = map{}

# Copy of Old with the members given here replaced (persistable classes cannot be changed in place)
MakeSaveData<constructor>(Old:save_data)<transacts> := save_data:
    Version := Old.Version
    CollectionIds := Old.CollectionIds
    BestSeconds := Old.BestSeconds
    MissionIds := Old.MissionIds

# The player's save data (a fresh one if nothing is saved yet). Fails if the player is not active
(Player:player).GetSaveData<public>()<decides><transacts>:save_data =
    Player.IsActive[]
    if (Found := SaveTable[Player]) then Found else save_data{}

# Succeeds if Id is among the player's unlocked collection ids. Fails if the player is not active
(Player:player).HasCollectionId<public>(Id:string)<decides><transacts>:void =
    Player.GetSaveData[].CollectionIds.Find[Id]

# Adds Id to the player's unlocked collection ids. true if it was added now (false if already there, or the player is not active)
(Player:player).AddCollectionId<public>(Id:string)<transacts>:logic =
    if (Player.IsActive[], Old := Player.GetSaveData[], not Old.CollectionIds.Find[Id]):
        Updated := save_data:
            CollectionIds := Old.CollectionIds + array{Id}
            MakeSaveData<constructor>(Old)
        if (set SaveTable[Player] = Updated) then true else false
    else:
        false

# Succeeds if the mission saved under Id ("<MapId>/<mission id>") is achieved. Fails if the player is not active
(Player:player).HasMissionId<public>(Id:string)<decides><transacts>:void =
    Player.GetSaveData[].MissionIds.Find[Id]

# Remembers the mission saved under Id as achieved. true if it is new (false if already there, or the player is not active)
(Player:player).AddMissionId<public>(Id:string)<transacts>:logic =
    if (Player.IsActive[], Old := Player.GetSaveData[], not Old.MissionIds.Find[Id]):
        Updated := save_data:
            MissionIds := Old.MissionIds + array{Id}
            MakeSaveData<constructor>(Old)
        if (set SaveTable[Player] = Updated) then true else false
    else:
        false

# The player's saved best time on MapId (seconds). Fails if there is none or the player is not active
(Player:player).GetSavedBestSeconds<public>(MapId:string)<decides><transacts>:float =
    Player.GetSaveData[].BestSeconds[MapId]

# Saves Seconds as the player's best on MapId if it is better than what is saved. true if it was saved
(Player:player).SaveBestSeconds<public>(MapId:string, Seconds:float)<transacts>:logic =
    if (Player.IsActive[], Old := Player.GetSaveData[], not (Old.BestSeconds[MapId] <= Seconds)):
        var Times:[string]float = Old.BestSeconds
        if (set Times[MapId] = Seconds):
            Updated := save_data:
                BestSeconds := Times
                MakeSaveData<constructor>(Old)
            if (set SaveTable[Player] = Updated) then true else false
        else:
            false
    else:
        false
