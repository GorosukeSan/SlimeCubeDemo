using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/Simulation/Tags }
using { Library.PlayerSystem }
using { /Verse.org/SpatialMath }
using { Library.SceneGraphSystem }
using { Library.CharacterSystem }
using { Library.CharacterSystem.SurfaceKit }
using { CoreSystem }

# Block that returns you to the checkpoint when touched (added by gimmick_hazard_component)
gimmick_hazard_tag<public> := class(core_block_tag):

# Block that launches you when stepped on (added by gimmick_bounce_component)
gimmick_bounce_tag<public> := class(core_block_tag):

# Moving platform (added by gimmick_block_component when MoverSystem's mover_component is on the same entity)
gimmick_mover_tag<public> := class(core_block_tag):

# Block that vanishes shortly after being stepped on and returns with time (added by gimmick_crumble_component)
gimmick_crumble_tag<public> := class(core_block_tag):

# Block that updates the respawn point when touched (added by gimmick_checkpoint_component)
gimmick_checkpoint_tag<public> := class(core_block_tag):

# Hidden platform (gimmick_reveal_component; appears / vanishes on an effect's signal)
gimmick_reveal_tag<public> := class(core_block_tag):

# Lit-only platform (gimmick_light_reveal_component; visible only while lit by a carried light)
gimmick_light_reveal_tag<public> := class(core_block_tag):

# Key to pick up (added by gimmick_key_component)
gimmick_key_tag<public> := class(core_block_tag):

# Locked cube (added by gimmick_lock_component)
gimmick_lock_tag<public> := class(core_block_tag):

# Ghost: a non-solid hazard that floats, chases or patrols (added by gimmick_ghost_component)
gimmick_ghost_tag<public> := class(core_block_tag):

# Switch that sends a stage signal when touched (added by gimmick_switch_component)
gimmick_switch_tag<public> := class(core_block_tag):

# Gravity zone: a pass-through box inside which down points another way (added by gimmick_gravity_zone_component)
gimmick_gravity_zone_tag<public> := class(core_block_tag):

# Wind zone: a pass-through box that pushes bodies inside (added by gimmick_wind_zone_component)
gimmick_wind_zone_tag<public> := class(core_block_tag):

# Slime block: a sticky block that lets a body touching it cling (added by gimmick_slime_block_component)
gimmick_slime_block_tag<public> := class(core_block_tag):
