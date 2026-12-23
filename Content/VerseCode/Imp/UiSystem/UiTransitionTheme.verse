using { /Verse.org/Colors }
using { /UnrealEngine.com/Temporary/UI }
using { Library.WidgetSystem }
using { Library.WidgetSystem.MarkerKit }
using { Library.PickupSystem.HudKit }
using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /UnrealEngine.com/Temporary/SpatialMath }
using { /Fortnite.com/UI }
using { Library.PlayerSystem }
using { Library.WidgetSystem.CardKit }
# What it does: gathers the pattern numbers of the screen transition (ui_screen_transition_component; the full-screen material M_Transition) and the rules of the clear transition in one place
#   The cover color is ThemeTransitionColor (below). Durations are ui_screen_transition_component's CoverSeconds / RevealSeconds unless the caller passes its own
#   Kept separate from UiTheme.verse (so it can be tuned apart from the look of other screens)
# Placement: this file only. Nothing is placed in the level

# ---- M_Transition patterns (Pattern numbers; same order as in the material setup. 11 in total) ----
#   Cover (Progress 0 -> 1) and reveal (1 -> 0) trace the same pattern in reverse. Patterns marked "Center" are centered on CenterX / CenterY (the screen center for Cover)
# 0: diamond grid (diamonds grow in order from top left to bottom right)
TransitionPatternDiamond<public>()<computes>:int = 0
# 1: iris (covering closes in a circle from the screen edges toward Center; revealing opens in a circle from Center)
TransitionPatternIris<public>()<computes>:int = 1
# 2: noise dissolve (blotchy)
TransitionPatternNoise<public>()<computes>:int = 2
# 3: diagonal blinds (left -> right)
TransitionPatternBlinds<public>()<computes>:int = 3
# 4: jagged burst (covering spreads outward from Center and turns a little). Clear only (not in the random list)
TransitionPatternBurst<public>()<computes>:int = 4
# 5: horizontal blinds (8 bands close from the top band down, each from its top edge downward)
TransitionPatternHorizontalBlinds<public>()<computes>:int = 5
# 6: shutters (close from the left and right edges toward the vertical line through Center)
TransitionPatternShutters<public>()<computes>:int = 6
# 7: tiles (9 rows of square cells fill in a scattered order, each growing from its middle)
TransitionPatternTiles<public>()<computes>:int = 7
# 8: diamond iris (closes in a diamond from the outside toward Center)
TransitionPatternDiamondIris<public>()<computes>:int = 8
# 9: spiral (sweeps around Center like a clock hand; the hand bends more further out)
TransitionPatternSpiral<public>()<computes>:int = 9
# 10: halftone (12 rows of round dots appear and grow, starting with those nearest Center)
TransitionPatternHalftone<public>()<computes>:int = 10

# Patterns picked at random for Cover (respawn, entering a map, retire), never repeating the previous one. The burst (4) is clear only, so it is left out
TransitionRandomPatterns<public>()<computes>:[]int = array{
    TransitionPatternDiamond(), TransitionPatternIris(), TransitionPatternNoise(), TransitionPatternBlinds(),
    TransitionPatternHorizontalBlinds(), TransitionPatternShutters(), TransitionPatternTiles(),
    TransitionPatternDiamondIris(), TransitionPatternSpiral(), TransitionPatternHalftone()}

# ---- World position -> screen position ----
# How far the center is pulled in from the screen edge (screen ratio 0.0-0.5). Too close to the edge and the start of the pattern is not visible, so move it slightly inward
TransitionCenterMargin<public>()<computes>:float = 0.06
# Horizontal field of view (degrees) used when computing from the viewpoint (fort_character's view origin / direction) because the player's camera could not be used (DeprojectViewportToWorld unavailable etc.).
#   Matches the default 90 of FieldOfViewDegrees on the custom character's camera (character_camera_component in CameraExperimentalKit)
TransitionFallbackFovDegrees<public>()<computes>:float = 90.0

# ---- Screen transition (respawn) ----
# Cover color (M_Transition's ColorR/G/B; the edge glow is a brighter shade of this color)
ThemeTransitionColor<public>()<computes>:color = color{R := 0.06, G := 0.05, B := 0.18}
