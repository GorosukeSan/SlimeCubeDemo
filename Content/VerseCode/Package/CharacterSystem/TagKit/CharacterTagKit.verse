using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/Simulation/Tags }
using { Library.PlayerSystem }

# The tags of CharacterSystem that extend a tag of another System

# Base of the tags attached to the owner (agent) while modifiers (buffs / ability grants) are stacked on the body. The subclass tells what is changed
#   Attached by the buff components (character_buff_component / character_move_grant_component). Two or more tags of the same type may be attached (stacking)
character_modified_tag<public> := class<abstract>(player_state_tag):

# A modifier with a speed multiplier other than 1 is stacked
character_speed_modified_tag<public> := class(character_modified_tag):

# A modifier with a jump multiplier other than 1 is stacked
character_jump_modified_tag<public> := class(character_modified_tag):

# A modifier with a gravity multiplier other than 1 is stacked
character_gravity_modified_tag<public> := class(character_modified_tag):

# The air jump count is increased
character_air_jumps_added_tag<public> := class(character_modified_tag):

# Dash is granted (allowed even when dash's RequiresGrant is on)
character_dash_granted_tag<public> := class(character_modified_tag):

# The side-input style (walk's SideStyle) is set by a modifier
character_side_style_modified_tag<public> := class(character_modified_tag):

# Clinging to walls / ceilings is granted (allowed even when character_cling_component has RequiresGrant on)
character_cling_granted_tag<public> := class(character_modified_tag):

# Tag attached to the player (agent) while they are driving a custom character. character_motor_component adds and removes it
custom_character_tag<public> := class(player_state_tag):
