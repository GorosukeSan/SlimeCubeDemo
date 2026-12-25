using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/Simulation/Tags }
using { Library.PlayerSystem }

# The tags of PickupSystem that extend a tag of another System

# Tag on the owner (agent) while receiving an effect (pickup_effect_component). One per effect
#   Which effect it is can be read from the EffectId of Entity.GetActivePickupEffects(Agent). The parts inside also add per-effect tags (e.g. character_speed_modified_tag in CharacterSystem)
pickup_effect_tag<public> := class(player_state_tag):
