using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/Simulation/Tags }
using { Library.PlayerSystem }

# The tags of JetpackSystem that extend a tag of another System

# Tag attached to an agent charging or flying with the jetpack (while its velocity is being controlled). Attached and removed by jetpack_ability_component.
# Derived from controlled_movement_tag, so gravity and hover do not overwrite this agent's velocity
jetpack_boosting_tag<public> := class(controlled_movement_tag):
