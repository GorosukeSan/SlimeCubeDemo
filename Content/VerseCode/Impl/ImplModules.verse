# The Systems of Impl (the SlimeCube implementation). All public (matching Library). Kits are declared in each System's <System>Kits.verse
# Dependency order (a System uses only Systems to its left; all may use Library, Package and the asset modules):
#   Core <- Ui / Course / Gimmick <- Save / Lighting / Avatar / Orb / MapSelect / Result <- Flow
# Shared: player state tags and the block tag, adding/removing entity tags, the reset interface, cross-folder events, light registration, the box
#   particles and the cube look (core / shell materials), spin-and-bob, players bumping into each other, logging
CoreSystem<public> := module {}
# Map root (ID, missions, stage prefabs, the players in the map), start and goal (crystal), and the per-player records (best times, missions)
CourseSystem<public> := module {}
# Blocks and gimmicks (hazard / bounce / crumble / checkpoint / key and lock / hidden and lit-only platforms / switch / slime block / ghost /
#   wind and gravity zones) and the box bursts they throw out (CameraExperimentalKit turns the view inside a gravity zone)
GimmickSystem<public> := module {}
# Per-player flow (game root, lobby, runner, retire, timer), the tag mode, missions, item use, sounds (McpKit is the entry point for driving the game from outside)
FlowSystem<public> := module {}
# Map select screen (MapViewExperimentalKit is the 3D map using the @experimental camera)
MapSelectSystem<public> := module {}
# Result stage and presentation (CameraExperimentalKit holds the clear sequence and result cameras)
ResultSystem<public> := module {}
# Custom character look (core and shell colors, movement particles, spawn and defeat effects, cells, crouch look, carried light)
AvatarSystem<public> := module {}
# Orbs to pick up (accompanying PickupSystem) and the game-specific effects
OrbSystem<public> := module {}
# Global lighting (a preset per map) and the preset values
LightingSystem<public> := module {}
# Shared screen theme and screen transition effects
UiSystem<public> := module {}
# Save data (the only persistable data of the game) and the components that store collection entries, best times and missions into it
SaveSystem<public> := module {}
# The wiring between packages: <System>/WireKit holds the components of that System that connect it to another one. Delete the files whose packages you do not use
CheckpointSystem<public> := module {}
MCPSystem<public> := module {}
PickupSystem<public> := module {}
ScheduleSystem<public> := module {}
