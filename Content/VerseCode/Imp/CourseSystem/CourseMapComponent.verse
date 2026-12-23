using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { Library.PlayerSystem }
using { Library.SceneGraphSystem }
using { Library.SpawnSystem }
using { Library.CharacterSystem.SurfaceKit }
using { Library.WidgetSystem.CardKit }
using { CoreSystem }
using { CourseSystem.TooltipKit }

# What it does: the root of one map. Holds the map ID and groups the map's start, crystals and blocks (name, description, thumbnail and order belong to the card_info_component on the same entity, not here). Passes crystal-touched notices on to the game root.
#   Stage prefabs (StagePrefabs): if set, the blocks are not placed in the level. They are spawned as children of this entity when the first player enters
#   (LoadStage; JoinPlayer does it too) and removed UnloadDelaySeconds after the last player leaves. If empty, the blocks are the children placed in the level, as before
#   When the first player enters an empty map, resets the gimmicks (ResetGimmicks). Returns the height that counts as a fall (bottom of the lowest block - FallMarginCm)
#   Uses the player_group_component (PlayerSystem) on the same entity as the group of players currently playing this map (created at start if missing)
# Placement: one top-level entity per map (no parent; named Course_Map_<MapId>). On the same entity: card_info_component (WidgetSystem CardKit; written by the level editor's push). Children: one start (course_start_component), one or more crystals (course_crystal_component), and the blocks (gimmick_block_component)
# When: from start until it stops
# Tags: course_map_tag on this entity (the map select builds the map list from it). The children's core_block_tag is used to find what to reset and the fall height
# From outside: LoadStage / IsStageLoaded / FindCardInfo / GetName / GetOrder / FindStart / GetSpawnPosition / GetSpawnYawDegrees / GetFallHeightCm / ResetGimmicks / JoinPlayer / LeavePlayer / GetPlayerCount
# Events: ClearedEvent (the player who cleared, the crystal touched). The receiver (the game flow) subscribes. The map does not know who is listening
course_map_component<public> := class<final_super>(component):

    # Map ID (the id in the level editor JSON; the entity is named Course_Map_<MapId>)
    @editable:
        ToolTip := MapIdToolTip
        Categories := array{CourseCategory}
    MapId<public>:string = ""
    # Game mode this map belongs to. Empty = a normal course (listed on the Stages tab). Anything else (e.g. tag) keeps it off that list;
    #   the mode's own tab offers it. The level editor's push writes it from the map JSON's mode
    @editable:
        ToolTip := MapModeToolTip
        Categories := array{CourseCategory}
    Mode<public>:string = ""
    # Missions of this map (extra goals checked at the clear; see course_mission): three arrays of the same length, one mission per position.
    #   Ids are saved (never change one after release), kinds are time / no_respawn / no_items / items, values are the kind's number.
    #   The level editor's push writes them from the map JSON's mission_ids / mission_kinds / mission_values
    @editable:
        ToolTip := MapMissionIdsToolTip
        Categories := array{CourseCategory}
    MissionIds<public>:[]string = array{}
    @editable:
        ToolTip := MapMissionKindsToolTip
        Categories := array{CourseCategory}
    MissionKinds<public>:[]string = array{}
    @editable:
        ToolTip := MapMissionValuesToolTip
        Categories := array{CourseCategory}
    MissionValues<public>:[]float = array{}
    # Unlock condition for this map: the MapId of the map that must be cleared first (empty means selectable from the start). The level editor's push writes it from requires in the JSON
    #   The check lives in one place, course_record_component.IsUnlocked (the same check for the map select card and when the map is chosen)
    @editable:
        ToolTip := MapRequiresToolTip
        Categories := array{CourseCategory}
    RequiresMapId<public>:string = ""
    # Falling this far (cm) below the bottom of the lowest block counts as a fall and returns the runner to the checkpoint. Default 1000
    @editable_number(float):
        ToolTip := MapFallMarginToolTip
        Categories := array{CourseCategory}
        MinValue := option{0.0}
        MaxValue := option{100000.0}
    FallMarginCm<public>:float = 1000.0
    # Effects held from the start for the whole run on this map (PickupSystem effect prefabs). Granted at run start and on respawn, lasting until clear or retire (regardless of the effect's duration)
    #   For action effects, use the kind whose cells refill on landing (*_Timed); single-use ones disappear once used up. The level editor's push writes it from default_items in the JSON
    @editable:
        ToolTip := MapDefaultEffectsToolTip
        Categories := array{CourseCategory}
    DefaultEffects<public>:[]concrete_subtype(entity) = array{}
    # Name of the global lighting preset while running this map (read by whatever drives the global lighting; "day" / "dusk" / "dark" etc.). Empty means the default (day)
    #   The level editor's push writes it from lighting in the JSON
    @editable:
        ToolTip := MapLightingPresetToolTip
        Categories := array{CourseCategory}
    LightingPreset<public>:string = ""
    # The stage (start, crystals, blocks) as prefabs. Spawned as children of this entity when the first player enters, removed after the last one leaves.
    #   Empty means the stage is the children placed in the level. The level editor's push (target = stage) writes it
    @editable:
        ToolTip := MapStagePrefabsToolTip
        Categories := array{CourseCategory}
    StagePrefabs<public>:[]concrete_subtype(entity) = array{}
    # Seconds an empty stage is kept before it is removed (so a player who re-enters right away does not pay for a respawn of the stage). Default 2
    @editable_number(float):
        ToolTip := MapUnloadDelayToolTip
        Categories := array{CourseCategory}
        MinValue := option{0.0}
        MaxValue := option{600.0}
    UnloadDelaySeconds<public>:float = 2.0

    ClearedEventInternal<private><final>:event(tuple(agent, course_crystal_component)) = event(tuple(agent, course_crystal_component)){}

    # Prints when the mission lists do not line up or name a kind nobody knows (such missions are skipped)
    CheckMissions<private>():void =
        if (MissionKinds.Length <> MissionIds.Length or MissionValues.Length <> MissionIds.Length):
            Print("[course_map_component] {MapId}: MissionIds / MissionKinds / MissionValues have different lengths ({MissionIds.Length} / {MissionKinds.Length} / {MissionValues.Length})")
        for (Kind : MissionKinds, not FindMissionKind[Kind]):
            Print("[course_map_component] {MapId}: unknown mission kind {Kind}")

    # The map's missions (positions without a known kind are skipped; a missing value counts as 0).
    #   CheckMissions prints at start when the three lists do not line up or a kind is unknown
    GetMissions<public>()<transacts>:[]course_mission =
        for (Index -> Id : MissionIds, Kind := FindMissionKind[MissionKinds[Index]]):
            course_mission{Id := Id, Kind := Kind, Value := if (Value := MissionValues[Index]) then Value else 0.0}

    # Fires with (the player, the crystal touched) each time a playing player touches one of this map's crystals (Await / Subscribe; cannot be signaled from outside)
    ClearedEvent<public><final>:listenable(tuple(agent, course_crystal_component)) = MakeProxyListenable(ClearedEventInternal)

    RoleTags<private>:core_entity_tags = core_entity_tags{}
    var<private> Group:?player_group_component = false
    var<private> FallHeightCm:?float = false
    # What LoadStage spawned (empty while unloaded, or when StagePrefabs is empty)
    var<private> StageEntities:[]entity = array{}
    # Goes up on every load and unload, so a pending delayed unload can tell that it is out of date
    var<private> StageGeneration:int = 0

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        RoleTags.Add(Entity, course_map_tag{})
        CheckMissions()
        if (Found := Entity.GetComponent[player_group_component]):
            set Group = option{Found}
        else:
            Made := player_group_component{Entity := Entity, LeaveOthers := false}
            Entity.AddComponents(array{Made})
            set Group = option{Made}

    OnSimulate<override>()<suspends>:void =
        # Check after the child components are all ready
        Sleep(0.0)
        # Without card info the name falls back to MapId and the order to 0, so the map silently comes first in map select
        if (not FindCardInfo[]):
            Print("[course_map_component] {MapId}: no card_info_component (name, thumbnail and order are missing; the level editor's push writes it)")
        # A stage that is spawned later is checked when it is loaded
        if (StagePrefabs.Length = 0):
            CheckStage()

    # Spawns the stage prefabs as children of this entity if they are not there yet. Returns true if it spawned them now
    #   (the caller may want to wait a frame so the new components have started). Does nothing when StagePrefabs is empty
    LoadStage<public>():logic =
        set StageGeneration += 1
        if (StagePrefabs.Length > 0, StageEntities.Length = 0):
            Here := Entity.GetGlobalTransform()
            set StageEntities = for (Prefab : StagePrefabs):
                Entity.SpawnPrefab(Prefab, Here)
            set FallHeightCm = false
            CheckStage()
            true
        else:
            false

    # Succeeds while the stage's blocks exist (always, when the stage is placed in the level)
    IsStageLoaded<public>()<decides><transacts>:void =
        StagePrefabs.Length = 0 or StageEntities.Length > 0

    # Removes what LoadStage spawned
    UnloadStage<private>():void =
        for (Each : StageEntities):
            Each.RemoveFromParent()
        set StageEntities = array{}
        set FallHeightCm = false

    # Removes the stage after UnloadDelaySeconds, unless someone entered (or it was loaded again) in the meantime
    UnloadLater<private>(Generation:int)<suspends>:void =
        Sleep(UnloadDelaySeconds)
        if (Generation = StageGeneration, GetPlayerCount() = 0):
            UnloadStage()

    # Reports a stage that cannot be played (not exactly one start, no crystal)
    CheckStage<private>():void =
        Starts := Entity.FindDescendantComponents(course_start_component)
        Crystals := Entity.FindDescendantComponents(course_crystal_component)
        var StartCount:int = 0
        for (Start : Starts):
            set StartCount += 1
        var CrystalCount:int = 0
        for (Crystal : Crystals):
            set CrystalCount += 1
        if (StartCount <> 1):
            Print("[course_map_component] {GetName()}: found {StartCount} starts (course_start_component); there must be exactly 1")
        if (CrystalCount = 0):
            Print("[course_map_component] {GetName()}: no crystal (course_crystal_component); place at least 1")

    OnEndSimulation<override>():void =
        UnloadStage()
        RoleTags.RemoveAll()
        set Group = false
        set FallHeightCm = false
        (super:)OnEndSimulation()

    OnReceive<override>(SceneEvent:scene_event):logic =
        if (Touched := course_crystal_touched_event[SceneEvent]):
            # A one-to-one notice from a crystal to this map root, so stop it here (ClearedEvent tells the layers above)
            ClearedEventInternal.Signal((Touched.Agent, Touched.Crystal))
            true
        else:
            false

    # The map's card info (card_info_component on the same entity; owner of the name, description, thumbnail and order). Fails if missing
    FindCardInfo<public>()<decides><transacts>:card_info_component =
        Entity.GetComponent[card_info_component]

    # Map name (the card's Title; MapId if there is no card or it is empty)
    GetName<public>()<transacts>:string =
        if (Info := FindCardInfo[]) then Info.GetTitle(?Fallback := MapId) else MapId

    # Order in map select (the card's Order; 0 if there is no card)
    GetOrder<public>()<transacts>:int =
        if (Info := FindCardInfo[]) then Info.Order else 0

    # The map's start (the first course_start_component among descendants). Fails if missing
    FindStart<public>()<decides><transacts>:course_start_component =
        Starts := for (Start : Entity.FindDescendantComponents(course_start_component)):
            Start
        Starts[0]

    # Standing position at the start (world, cm). The map root's position if there is no start
    GetSpawnPosition<public>()<transacts>:vector3 =
        if (Start := FindStart[]) then Start.GetSpawnPosition() else Entity.GetGlobalTranslation()

    # Horizontal facing at the start (degrees)
    GetSpawnYawDegrees<public>()<transacts>:float =
        if (Start := FindStart[]) then Start.GetSpawnYawDegrees() else 0.0

    # Falling below this height (world Up, cm) counts as a fall. Computed from the blocks on the first call and cached (moving platforms count at their position before they start moving)
    GetFallHeightCm<public>():float =
        if (Known := FallHeightCm?):
            Known
        else:
            var Lowest:float = GetSpawnPosition().Up
            for (Tagged : Entity.FindDescendantEntitiesWithTag(core_block_tag), Surface := Tagged.GetComponent[character_surface_component]):
                set Lowest = Min(Lowest, Surface.GetBox().MinCm.Up)
            Height := Lowest - FallMarginCm
            set FallHeightCm = option{Height}
            Height

    # Returns every gimmick in the map (components implementing core_resettable on core_block_tag entities) to its initial state
    ResetGimmicks<public>():void =
        for:
            Tagged : Entity.FindDescendantEntitiesWithTag(core_block_tag)
            Each : Tagged.GetComponents()
            Resettable := core_resettable[Each]
        do:
            Resettable.Reset()

    # Adds Agent to the group of players playing this map (removing them from another map's group is up to the caller).
    #   Makes sure the stage is there (LoadStage)
    JoinPlayer<public>(Agent:agent):void =
        LoadStage()
        if (Found := Group?):
            Found.Join(Agent)

    # Removes Agent from this map's group. When the last player leaves a spawned stage, it is removed after UnloadDelaySeconds
    LeavePlayer<public>(Agent:agent):void =
        if (Found := Group?):
            Found.Leave(Agent)
        if (StageEntities.Length > 0, GetPlayerCount() = 0):
            set StageGeneration += 1
            spawn{UnloadLater(StageGeneration)}

    # Number of players currently playing this map
    GetPlayerCount<public>()<transacts>:int =
        if (Found := Group?) then Found.GetMemberCount() else 0

    # Succeeds if Agent is currently playing this map (is in the group)
    HasPlayer<public>(Agent:agent)<decides><transacts>:void =
        Group?.IsMember[Agent]

    # Players currently playing this map (in join order)
    GetPlayers<public>()<transacts>:[]agent =
        if (Found := Group?) then Found.GetMembers() else array{}

# The map Agent is currently playing (among the world's course_map_tag entities, the one whose group contains Agent). Fails if they are in no map
#   The way for Systems outside the map (Lighting etc.) to learn which map a player is in (without looking at the body's components)
(InEntity:entity).FindCourseMapOf<public>(Agent:agent)<decides><transacts>:course_map_component =
    Maps := for (Tagged : InEntity.FindWorldTagged(course_map_tag), Map := Tagged.GetComponent[course_map_component], Map.HasPlayer[Agent]):
        Map
    Maps[0]
