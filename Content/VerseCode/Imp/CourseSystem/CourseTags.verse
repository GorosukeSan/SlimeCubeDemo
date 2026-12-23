using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/Simulation/Tags }
using { Library.PlayerSystem }
using { Library.CharacterSystem }
using { CoreSystem }

# Start (course_start_component)
course_start_tag<public> := class(core_block_tag):

# Goal crystal (course_crystal_component)
course_goal_tag<public> := class(core_block_tag):

# Record owner (the entity of course_record_component; one in the world)
course_record_tag<public> := class(tag):

# Map root (the entity of course_map_component). The lobby's map select builds the map list from this tag
course_map_tag<public> := class(tag):
