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
using { CoreSystem }

# What it does: gathers the look of SlimeCube's screens (colors, text sizes, layout) in one place. Changing it here affects map select (list and 3D map), the timer, the pickup effect HUD and the result screen
#   Components that build screens do not hold colors or sizes themselves; they take them from the functions here (for anything that should be @editable, the component takes its default from here)
# Placement: this file only. Nothing is placed in the level

# ---- Colors ----
# Dark navy (text, panels)
ThemeInk<public>()<computes>:color = color{R := 0.11, G := 0.13, B := 0.26}
# Crystal light blue (accent)
ThemeCrystal<public>()<computes>:color = color{R := 0.42, G := 0.88, B := 1.0}
# Light gray (description text on dark backgrounds)
ThemeLight<public>()<computes>:color = color{R := 0.76, G := 0.8, B := 0.92}

# ---- Panels (behind text) ----
# Panel color and opacity (timer, guidance)
ThemePanelColor<public>()<computes>:color = ThemeInk()
ThemePanelOpacity<public>()<computes>:float = 0.55

# The player's best time
ThemeBestText<public>(Seconds:float)<transacts>:string = "BEST {FormatSeconds(Seconds)}"
# Shell (M_Shell): the color (TintR/G/B) is ThemeShellTint (mixed with the effect's color during an effect) with the core's current color mixed in by ThemeShellTintCoreMix. CoreR/G/B gets the core's current color as is
#   Opacity is ThemeShellOpacity (ThemeShellEffectOpacity during an effect)
#   (About the cube's look, not a screen: kept here because the folders that draw the cube are peers that may not use each other, and this is the one theme all of them can use)
ThemeShellTint<public>()<computes>:color = color{R := 0.78, G := 0.93, B := 1.0}
ThemeShellOpacity<public>()<computes>:float = 0.35

# Yellow (time)
ThemeYellow<public>()<computes>:color = color{R := 1.0, G := 0.86, B := 0.3}

# White
ThemeWhite<public>()<computes>:color = color{R := 1.0, G := 1.0, B := 1.0}

# Pink (new records etc.)
ThemePink<public>()<computes>:color = color{R := 1.0, G := 0.47, B := 0.78}

# Mission marks: achieved / not yet (the stage list and the in-game mission list both use them)
ThemeMissionDoneMark<public>:string = "★"
ThemeMissionOpenMark<public>:string = "☆"
