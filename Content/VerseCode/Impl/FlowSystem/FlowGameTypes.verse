using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { Library.ActivationSystem }
using { Library.PlayerSystem }
using { Library.SceneGraphSystem }
using { Package.CharacterSystem }
using { Package.PickupSystem }
using { UiSystem }
using { CourseSystem }

# The small types flow_game_component keeps per player and per map: the handler bound to a map's clear event, one player's flow
#   (lobby -> run -> result) and what a clear carries to the result

# Receiver for one map's "cleared" (a listenable subscription cannot take extra arguments, so pass a method of an object that remembers the map)
map_cleared_handler<internal> := class:
    Game<internal>:flow_game_component
    Map<internal>:course_map_component

    Handle<internal>(Payload:tuple(agent, course_crystal_component)):void =
        Game.OnCleared(Payload(0), Map, Payload(1))

# Entry points into one player's flow (the events that player's RunPlayer waits on). flow_game_component holds one per player
flow_player_flow<internal> := class<unique><internal>:
    # Stop (leave, round end, game root stopping)
    StopEvent<internal>:event() = event(){}
    # In the lobby, a map was chosen
    ChosenEvent<internal>:event(course_map_component) = event(course_map_component){}
    # While running, cleared
    ClearedEvent<internal>:event(flow_clear) = event(flow_clear){}
    # While running, retired
    RetiredEvent<internal>:event() = event(){}
    # Whether that event is being awaited now (events arriving while not awaited are not passed on)
    var AwaitingChoice<internal>:logic = false
    var AwaitingOutcome<internal>:logic = false
    # The part that covered the screen on retire (revealed after placement in the lobby)
    var Covered<internal>:?ui_screen_transition_component = false

# Clear data (decided on the spot by OnCleared and handed to the rest of the flow: effect, result screen)
flow_clear<internal> := class<internal>:
    Map<internal>:course_map_component
    # Seconds taken
    Seconds<internal>:float
    # Whether the best was beaten
    NewBest<internal>:logic
    # The current best, shown when not a new record
    Best<internal>:?float
    # Position of the touched crystal (where the cover starts)
    Origin<internal>:vector3
