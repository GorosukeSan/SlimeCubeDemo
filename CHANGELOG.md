# Changelog

Versions follow `vA.B.C` (A: breaking change, B: new feature, C: bug fix).

## v0.6.0
- A tag that extends a tag of another System is in the `TagKit` of its own System (`Impl/GimmickSystem/TagKit`). A tag a System defines anew stays directly in it.

## v0.5.0
- Only Systems sit directly under `Impl`. The wiring between packages is in the `WireKit` of the System its components are named after (`Impl/PickupSystem/WireKit`). What is placed in the level uses the classes in their new places; if you placed a wiring component in a level of your own, place it again.

## v0.4.1
- Removed `avatar_camera_feel_component`, which did nothing any more, from the code and from the character prefab.

## v0.4.0
Changed
- The camera is left to the engine's own camera modifiers: following, turning with the arm, and keeping clear of walls. Verse no longer writes to it every frame.
- The camera is made after a round has started, and made again for every round.
- The result screen and the gravity zones show their view with the engine's modifiers too.

Removed
- The camera's reactions (shake, falling back, sinking on a landing), the view down the course at the start of a run, and the turn back after a gravity zone. `avatar_camera_feel_component` does nothing any more and stays only because the prefab still has it.
- `OrbitCollision`, `OrbitCollisionRadiusCm` and `OrbitMinDistanceCm` of `character_camera_component` (`OrbitAvoidWalls` is the one setting), and the priority of the result camera.

Fixed
- Turning the camera left and right near blocks could move it in and out in steps.
- The end of a Tag match could send a player back to the lobby who had already left and begun another run.
- A new round listens to players joining and leaving again, hides the standard HUD again and adds the input mappings again. Playing the game again could open without the map select.

## v0.3.0
Changed
- The code is in three layers: `Library` (the foundation), `Package` (features chosen one by one, which never refer to each other) and `Impl` (this game, and the wiring between packages). Library and Package come from uefn-verse-library v0.4.0. Prefabs and the level use the classes in their new places; if you placed components of this project in a level of your own, place them again.
- The looks of the sky are written by the new package `DaySkySystem`.
- The level editor pushes into UEFN v44.10 again, reads a map in seconds, and is split into one file per job.

Fixed
- A landing always reports its speed (it could be 0), so everything that reacts to landings does so every time.
- The second path point of a ghost in m08 was in the wrong place.
- Path points keep their place when the level editor moves their block.

## v0.2.1
- The camera now sinks on every hard landing. It sometimes did not, because the landing speed arrives as 0 when the last move ran into the floor.

## v0.2.0
Needs UEFN v44.10.

Added
- The camera reacts to dashes, landings, wall kicks and high speed.
- Every run starts with a view down the course.
- The result screen's space and sea skies are painted with a Day Sequence Device instead of large backdrop walls.
- Orbs, crystals and keys spin as predicted code (`<predicts>`).

Changed
- The time of day is written from Verse to one Day Sequence Device. The channel devices are no longer used.
- The character's camera uses the public camera modifiers (attach, boom arm, collision push); the orbit modifier it used is gone in v44.

Fixed
- Verse errors in v44.10: names that collided with the new `/Fortnite.com/UI/Map` module, and the removed camera modifier.
- The level could stay in the dark look when it should be day, if the player joined some time after the game had started.
- The result stage's backdrop could be seen beside the courses.
- After a gravity zone the view stayed turned to the side, also in the next run.

## v0.1.0
- First public version: 13 courses, the Tag mode, items, collection, missions and save data, with the level editor and its maps.
