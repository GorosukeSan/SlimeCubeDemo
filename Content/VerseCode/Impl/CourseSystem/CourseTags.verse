using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/Simulation/Tags }
using { Library.PlayerSystem }
using { Package.CharacterSystem }
using { CoreSystem }

# Record owner (the entity of course_record_component; one in the world)
course_record_tag<public> := class(tag):

# Map root (the entity of course_map_component). The lobby's map select builds the map list from this tag
course_map_tag<public> := class(tag):
