using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/Simulation/Tags }
using { Library.PlayerSystem }

# The tags of CheckpointSystem that extend a tag of another System

# Tag attached to an agent standing on a checkpoint. Attached and removed by checkpoint_component (other Systems check with Agent.HasPlayerTag[on_checkpoint_tag])
on_checkpoint_tag<public> := class(player_state_tag):
