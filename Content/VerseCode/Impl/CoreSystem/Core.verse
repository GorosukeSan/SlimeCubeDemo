using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/Simulation/Tags }
using { /Fortnite.com/Game }
using { /Fortnite.com/Playspaces }
using { Library.PlayerSystem }
using { Package.CharacterSystem }

# SlimeCube (an obstacle course built only from cubes) shared parts: player state tags, the block tag, adding/removing entity tags, the gimmick reset interface, finding tagged entities in the world, time formatting, the game log, finding the playing bodies
# What it does: holds the types and functions shared by the other Systems. No components in this file. CoreSystem knows no other System of the game (the foundation)
# Placement: this file only. Nothing is placed in the level
# Tags: only the ones several Systems look at are defined here
#   Player (agent) state    core_in_lobby_tag / core_playing_tag / core_clearing_tag / core_result_tag ... only the game flow (the component on the game root) adds/removes them (one per player)
#   Things placed in a map  core_block_tag ... the block marker and the gimmicks add it (per-kind derived tags are in the owning System's <System>Tags.verse)
#   Tags owned by one System (the map root, the game root, the result stage, the lighting, ...) are in that System's <System>Tags.verse
#   The map, lobby, result and game roots are all top-level entities (to keep Lore checkouts small). They cannot be found through ancestors, so find them in the world by tag (FindWorldTagged)

# ---- Player (agent) state tags. These tags are the source of truth for state. Only the game flow adds/removes them ----

# Base of the SlimeCube states. Exactly one is attached (Agent.HasPlayerTag[core_state_tag] means "in some SlimeCube state")
core_state_tag<public> := class<abstract>(player_state_tag):
# Choosing a map in the lobby (shows the map select menu; the body is held at the lobby standing spot)
core_in_lobby_tag<public> := class(core_state_tag):
# Playing a map (the timer runs; gimmicks and the goal only affect players with this tag)
core_playing_tag<public> := class(core_state_tag):
# In the clear sequence (the body is held)
core_clearing_tag<public> := class(core_state_tag):
# Viewing the result (held at the stage standing spot for ResultSeconds seconds)
core_result_tag<public> := class(core_state_tag):

# Waits until Agent carries a TagType tag (Wanted = true) or no longer carries one (Wanted = false). Returns at once if that is already so
#   Tags have no change event, so this looks every PollSeconds (0.0 = every frame). Race it with a Sleep for a timeout
#   Example: Player.AwaitPlayerTag(core_playing_tag, true, 0.2) waits for the run to start
(Agent:agent).AwaitPlayerTag<public>(TagType:castable_subtype(tag), Wanted:logic, PollSeconds:float)<suspends>:void =
    loop:
        Carried := logic{Agent.HasPlayerTag[TagType]}
        if (Carried = Wanted):
            break
        Sleep(PollSeconds)

# ---- Entity role tags. A component adds one to its own entity at start and removes it when it stops (never forgotten, and removing the component removes the tag) ----

# A block in a map (platform or wall). Derived tags tell the kind (an entity with a derived tag is also found by core_block_tag)
core_block_tag<public> := class(tag):
# Remembers the tags one component added to entities and removes only its own when it stops (the entity version of the Library's player_tag_holder)
# Usage: hold RoleTags:core_entity_tags = core_entity_tags{}, call RoleTags.Add(Entity, core_block_tag{}) in OnBeginSimulation and RoleTags.RemoveAll() in OnEndSimulation
core_entity_tags<public> := class:
    var<private> Keys:[]tuple(entity, tag_key) = array{}

    # Adds Tag to Target (pass a newly made Tag on every call)
    Add<public>(Target:entity, Tag:tag)<transacts>:void =
        set Keys += array{(Target, Target.AddTag(Tag))}

    # Removes every tag added through this holder
    RemoveAll<public>()<transacts>:void =
        for (Pair : Keys):
            if (Pair(0).RemoveTag[Pair(1)]) {}
        set Keys = array{}

# The gimmick reset interface. The map root calls Reset on every component that implements this on the map's core_block_tag entities (when the first player enters an empty map, and when a stage is reset)
core_resettable<public> := interface:
    # Returns to the initial state (e.g. brings back a vanished platform)
    Reset<public>():void

# Finds every entity in the world (descendants of the simulation entity) that has a TagType tag. The order is unspecified. Use it to connect top-level entities (do not call it every frame)
(InEntity:entity).FindWorldTagged<public>(TagType:castable_subtype(tag))<transacts>:[]entity =
    if (World := InEntity.GetSimulationEntity[]):
        for (Found : World.FindDescendantEntitiesWithTag(TagType)):
            Found
    else:
        array{}

# Formats seconds as "12.34" ("1:02.34" from 60 seconds up). Negative values become 0
FormatSeconds<public>(Seconds:float)<transacts>:string =
    Clamped := Max(Seconds, 0.0)
    if (Centis := Round[Clamped * 100.0], Whole := Quotient[Centis, 100], Rest := Mod[Centis, 100], Minutes := Quotient[Whole, 60], Secs := Mod[Whole, 60]):
        RestText := if (Rest < 10) then "0{Rest}" else "{Rest}"
        if (Minutes > 0):
            SecsText := if (Secs < 10) then "0{Secs}" else "{Secs}"
            "{Minutes}:{SecsText}.{RestText}"
        else:
            "{Secs}.{RestText}"
    else:
        "0.00"

# Log for the normal game flow (so the timeline of a play session can be read from the Verse output; lines start with [SlimeCube])
GameLog<public>(Text:string):void = Print("[SlimeCube] {Text}")

# The bodies of the other players who are playing a map (core_playing_tag), seen from this body. Empty if this body has no owner
#   (looks through the playspace's players, so call it now and then and keep the result rather than every frame)
(Motor:character_motor_component).FindOtherPlayingBodies<public>()<transacts>:[]character_motor_component =
    if (Owner := Motor.FindOwner[], Playspace := Motor.Entity.GetPlayspaceForEntity[]):
        for (Player : Playspace.GetPlayers(), Player <> Owner, Player.HasPlayerTag[core_playing_tag], Body := Motor.Entity.FindCharacterMotorFor[Player]):
            Body
    else:
        array{}

# Returns the owner of the body (custom character) if they are playing a map (core_playing_tag). Fails if there is no owner or they are not playing
(Motor:character_motor_component).FindPlayingAgent<public>()<decides><transacts>:agent =
    Player := Motor.FindOwner[]
    Player.HasPlayerTag[core_playing_tag]
    Player
