using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/Simulation/Tags }
using { Library.PlayerSystem }

# The tags of CoreSystem that extend a tag of another System: the player (agent) state. They are the source of truth for state. Only the game flow adds/removes them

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
