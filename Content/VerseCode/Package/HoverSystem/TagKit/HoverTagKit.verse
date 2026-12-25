using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/Simulation/Tags }
using { Library.PlayerSystem }

# The tags of HoverSystem that extend a tag of another System

# Tag attached to a hovering person (agent). hover_ability_component attaches and removes it (other Systems check with Agent.HasPlayerTag[hovering_tag])
hovering_tag<public> := class(player_state_tag):
