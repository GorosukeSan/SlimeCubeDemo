using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/Simulation/Tags }
using { CoreSystem }

# The tags of OrbSystem that extend a tag of another System

# Orb to pick up (orb_component; same entity as the pickup_component)
orb_tag<public> := class(core_block_tag):
