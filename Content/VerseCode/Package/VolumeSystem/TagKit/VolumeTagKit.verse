using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/Simulation/Tags }
using { Library.PlayerSystem }

# The tags of VolumeSystem that extend a tag of another System

# Tag attached to a player (agent) who is inside any player_volume_component (other Systems check with Agent.HasPlayerTag[in_volume_tag])
in_volume_tag<public> := class(player_state_tag):
