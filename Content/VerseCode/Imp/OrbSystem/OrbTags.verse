using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/Simulation/Tags }
using { Library.PlayerSystem }
using { CoreSystem }

# Orb to pick up (orb_component; same entity as the Library's pickup_component)
orb_tag<public> := class(core_block_tag):
