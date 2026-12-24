# Changelog

Versions follow `vA.B.C` (A: breaking change, B: new feature, C: bug fix).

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
