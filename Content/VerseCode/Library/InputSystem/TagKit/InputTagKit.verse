using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/Simulation/Tags }
using { Library.PlayerSystem }

# The tags of InputSystem that extend a tag of another System

# Tag attached to a "ready" agent. Attached and removed by player_ready_component (its view) (other Systems check with Agent.HasPlayerTag[player_ready_tag])
player_ready_tag<public> := class(player_state_tag):
