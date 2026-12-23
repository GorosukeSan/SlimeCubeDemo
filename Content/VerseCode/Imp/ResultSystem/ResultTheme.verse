using { Library.PickupSystem.HudKit }
using { Library.WidgetSystem.MarkerKit }
using { /UnrealEngine.com/Temporary/UI }
using { Library.WidgetSystem }
using { /Verse.org/Colors }
using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /UnrealEngine.com/Temporary/SpatialMath }
using { /Fortnite.com/UI }
using { Library.PlayerSystem }
using { Library.WidgetSystem.CardKit }
using { UiSystem }

# What it does: gathers the colors, sizes and durations of the result stage "set" (backdrop x display cube motion; result_show_component in ResultShowComponent.verse) in one place
#   Kept separate from UiTheme.verse so the result screen's look can be tuned on its own. Change values only here
#   Also the wording, text styles and timing of the result time display (result_time_hud_component)
#   Backdrop shapes and colors (layout of the space / sea boxes, materials) are built into the stage prefab. This file only holds the amounts Verse animates every frame
# Placement: this file only. Nothing is placed in the level
# Directions: "toward the toy" and "lean" are all in the stage root frame (the camera looks toward +Forward from the root's -Forward side; the root's +Left is screen left)

# ---- Display cube (a copy of the character's look; shell M_Shell, core M_Core) ----
# Core colors. Blends smoothly to the next color every ResultCubeCoreCycleSeconds (same order as the body's colors during the clear)
ResultCubeCoreColors<public>()<computes>:[]color = array{ThemeYellow(), ThemePink(), ThemeCrystal()}
ResultCubeCoreCycleSeconds<public>()<computes>:float = 0.6
# Core light intensity and pulse (M_Core's Intensity / Pulse)
ResultCubeCoreIntensity<public>()<computes>:float = 8.0
ResultCubeCorePulse<public>()<computes>:float = 0.6
# Amount added to the core intensity when flashing (landing / poking), at flash strength 1
ResultCubeFlashIntensity<public>()<computes>:float = 6.0
# Shell color, opacity and rim light (M_Shell). The core's current color is mixed into the color by ResultCubeShellCoreMix
ResultCubeShellTint<public>()<computes>:color = ThemeShellTint()
ResultCubeShellCoreMix<public>()<computes>:float = 0.25
ResultCubeShellOpacity<public>()<computes>:float = ThemeShellOpacity()
ResultCubeRimIntensity<public>()<computes>:float = 2.5
# Half the cube size (cm): half of the 110 cm shell. The height of the core's center above the feet
ResultCubeHalfCm<public>()<computes>:float = 55.0

# ---- Hop: squash -> jump (stretch, lean left / right alternately, turn a little) -> squash and flash on landing, repeated ----
# Seconds per hop
ResultHopSeconds<public>()<computes>:float = 0.75
# Jump height (cm)
ResultHopHeightCm<public>()<computes>:float = 90.0
# Within one hop, the ratio up to takeoff (squash) and the ratio at landing (0-1; after that it squashes and recovers)
ResultHopTakeoffRatio<public>()<computes>:float = 0.2
ResultHopLandRatio<public>()<computes>:float = 0.82
# Squash for the crouch and the landing (vertical shrink, 0-1) and the stretch right after takeoff / right before landing
ResultHopSquash<public>()<computes>:float = 0.25
ResultHopLandSquash<public>()<computes>:float = 0.3
ResultHopStretch<public>()<computes>:float = 0.18
# Angle turned per hop (degrees, around its own Up axis; at 90 it looks the same shape again)
ResultHopSpinDegrees<public>()<computes>:float = 90.0
# Lean angle in the air (degrees) and sideways sway (cm). The side alternates every hop
ResultHopLeanDegrees<public>()<computes>:float = 10.0
ResultHopSwayCm<public>()<computes>:float = 12.0
# Shell flash strength on landing (0-1)
ResultHopLandFlash<public>()<computes>:float = 0.6

# ---- Fall: tumbles slowly in place while streaks (the streak boxes) flow upward around it ----
# How far it floats above the footing height (cm)
ResultFallLiftCm<public>()<computes>:float = 40.0
# Rotation speed (degrees / second). Yaw = its own Up axis, Tumble = the root's Left axis (rolling toward / away from the camera)
ResultFallYawDegreesPerSecond<public>()<computes>:float = 35.0
ResultFallTumbleDegreesPerSecond<public>()<computes>:float = 55.0
# Side-to-side roll (degrees) and positional wobble (cm)
ResultFallRollDegrees<public>()<computes>:float = 20.0
ResultFallWobbleCm<public>()<computes>:float = 14.0
# Streaks: rise speed (cm / second), vertical range (cm; from below the cube to above it), length (cm), thickness (cm) and distance from the cube (cm)
ResultFallStreakSpeedMin<public>()<computes>:float = 900.0
ResultFallStreakSpeedMax<public>()<computes>:float = 1600.0
ResultFallStreakRangeCm<public>()<computes>:float = 900.0
ResultFallStreakLengthMin<public>()<computes>:float = 80.0
ResultFallStreakLengthMax<public>()<computes>:float = 260.0
ResultFallStreakThicknessCm<public>()<computes>:float = 4.0
ResultFallStreakRadiusMin<public>()<computes>:float = 110.0
ResultFallStreakRadiusMax<public>()<computes>:float = 330.0

# ---- Poke (Curious): look at the toy (a small gimmick prop) and lean -> scurry closer -> give it a poke -> jump back in surprise -> tilt its head and return -> rest a little ----
# Seconds per phase (the total is the length of one cycle)
ResultCuriousLookSeconds<public>()<computes>:float = 0.6
ResultCuriousApproachSeconds<public>()<computes>:float = 0.7
ResultCuriousPokeSeconds<public>()<computes>:float = 0.25
ResultCuriousRecoilSeconds<public>()<computes>:float = 0.35
ResultCuriousPonderSeconds<public>()<computes>:float = 1.1
ResultCuriousRestSeconds<public>()<computes>:float = 0.6
# Distance moved toward the toy (cm): after approaching, at the poke, and after jumping back (negative = away)
ResultCuriousApproachCm<public>()<computes>:float = 45.0
ResultCuriousPokeCm<public>()<computes>:float = 70.0
ResultCuriousBackCm<public>()<computes>:float = -15.0
# Lean toward the toy (degrees): when looking and when poking. Then the head-tilt sway
ResultCuriousLeanDegrees<public>()<computes>:float = 14.0
ResultCuriousPokeLeanDegrees<public>()<computes>:float = 24.0
ResultCuriousPonderDegrees<public>()<computes>:float = 9.0
# Small hops while approaching and the surprised hop (cm)
ResultCuriousHopCm<public>()<computes>:float = 14.0
ResultCuriousSurpriseHopCm<public>()<computes>:float = 30.0
# Shell flash strength at the moment of the poke (0-1)
ResultCuriousPokeFlash<public>()<computes>:float = 1.0
# The poked toy: hop height (cm), wobble angle (degrees) and brief swell ratio
ResultToyHopCm<public>()<computes>:float = 22.0
ResultToyWobbleDegrees<public>()<computes>:float = 18.0
ResultToyPop<public>()<computes>:float = 0.2

# ---- Result time display (result_time_hud_component) ----
# Seconds to wait before counting up (for the screen cover to reveal) and the count-up duration
ResultCountDelaySeconds<public>()<computes>:float = 0.45
ResultCountUpSeconds<public>()<computes>:float = 2.0
# New-record label text and style, and its pop-in duration
ResultNewRecordText<public>()<computes>:string = "NEW RECORD!"
ResultNewRecordStyle<public>()<transacts>:widget_text_style = widget_text_style{Color := color{R := 1.0, G := 0.42, B := 0.7}, Size := 46.0}
ResultLabelPopSeconds<public>()<computes>:float = 0.4
# Best time shown when the record was not beaten (small and gray under the time)
ResultBestStyle<public>()<transacts>:widget_text_style = widget_text_style{Color := color{R := 0.72, G := 0.74, B := 0.8}, Size := 26.0}
# Color and duration of the display cube's flash on a new record
ResultRecordFlashColor<public>()<computes>:color = color{R := 1.0, G := 0.9, B := 0.15}
ResultRecordFlashSeconds<public>()<computes>:float = 0.6

# Result time
ThemeResultTimeText<public>()<transacts>:widget_text_style = widget_text_style{Color := ThemeYellow(), Size := 72.0}

# Height of the reveal start point above the result stand position (feet), in cm. Around the standing player's chest
ResultFocusUpCm<public>()<computes>:float = 100.0

# ---- Result time display (result_time_hud_component): wording and motion ----
# Text of the result time (e.g. "CLEAR!  12.34")
ResultTimeMessage<public><localizes>(Time:string):message = "CLEAR!  {Time}"
# How far the new-record label overshoots its size when it pops in (the "back" ease; larger pops bigger before settling)
ResultLabelPopOvershoot<public>()<computes>:float = 1.7
# Seconds the small best time takes to fade in
ResultBestFadeSeconds<public>()<computes>:float = 0.3

# The camera of a backdrop that is not seen from the stage's usual place: (height above the stage root in cm, pitch in degrees; positive looks up). Fails for the others
ResultCameraOf<public>(Background:string)<decides><transacts>:tuple(float, float) =
    # The sky is what there is to see, so the camera looks up into it. The cube stays at the same place on the screen
    Background = "space"
    (-5.0, 12.0)

# Scale of a hidden backdrop part (shrunk to nothing)
ResultHiddenScale<public>()<computes>:float = 0.0001


# Where the stage goes when it is brought next to a map (result_stage_component.MoveNear): this far to the left of the map's start (cm).
#   Far enough to be out of the course's way; the stage is empty between results
ResultStageNearLeftCm<public>()<computes>:float = 10000.0
