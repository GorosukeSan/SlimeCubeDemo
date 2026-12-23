using { /Verse.org/Colors }
using { /UnrealEngine.com/Temporary/UI }
using { Library.WidgetSystem }
using { Library.WidgetSystem.MarkerKit }
using { Library.PickupSystem.HudKit }
using { UiSystem }

# Theme of AvatarSystem: the colors, intensities and durations of the custom character's core and shell (state looks and event flashes;
#   avatar_core_color_component) and the values of the carried light (avatar_carried_light_component). Change them only here
#   (the movement particles and the spawn / defeat effects are tuned per prefab through their @editable fields)

# Event flash. Jumps instantly to Color and Intensity, then returns to the state color over Seconds. ShellFlash is the shell's flash (Flash of M_Shell, 0 to 1)
avatar_core_flash<public> := struct<computes>:
    Color<public>:color
    Intensity<public>:float
    ShellFlash<public>:float
    Seconds<public>:float

# Standing still (also in the lobby)
ThemeCoreIdleColor<public>()<computes>:color = ThemeCrystal()

ThemeCoreIdleIntensity<public>()<computes>:float = 3.0

# Running (closest at ThemeCoreRunFullSpeedCmPerSecond; blended from the idle color by speed)
ThemeCoreRunColor<public>()<computes>:color = color{R := 0.72, G := 0.96, B := 1.0}

ThemeCoreRunIntensity<public>()<computes>:float = 5.0

ThemeCoreRunFullSpeedCmPerSecond<public>()<computes>:float = 600.0

# In the air
ThemeCoreAirColor<public>()<computes>:color = color{R := 0.55, G := 0.78, B := 1.0}

ThemeCoreAirIntensity<public>()<computes>:float = 4.0

# Everyday pulse
ThemeCoreIdlePulse<public>()<computes>:float = 0.15

# While a picked-up effect lasts (non-Instant effects; the color is the AccentColor of the card_info_component on the effect prefab's root. Per-effect colors are not kept here)
#   Core: cycles through the colors of the active effects every ThemeCoreBuffCycleSeconds (most recently picked first; a single effect just uses its color), with intensity ThemeCoreBuffIntensity and pulse ThemeCoreBuffPulse
#   Shell: blends in the color of the most recently picked effect by ThemeShellEffectTintStrength (1 = that color exactly) and sets the opacity to ThemeShellEffectOpacity (e.g. translucent green for the slime effect). When it ends, it returns smoothly to ThemeShellTint and ThemeShellOpacity
ThemeCoreBuffIntensity<public>()<computes>:float = 6.0

ThemeCoreBuffPulse<public>()<computes>:float = 0.6

ThemeCoreBuffCycleSeconds<public>()<computes>:float = 0.8

ThemeShellEffectTintStrength<public>()<computes>:float = 0.85

ThemeShellEffectOpacity<public>()<computes>:float = 0.4

# During the clear sequence and the result screen: the core switches through ThemeCoreClearColors every ThemeCoreClearCycleSeconds and pulses strongly
ThemeCoreClearColors<public>()<computes>:[]color = array{ThemeYellow(), ThemePink(), ThemeCrystal()}

ThemeCoreClearCycleSeconds<public>()<computes>:float = 0.25

ThemeCoreClearIntensity<public>()<computes>:float = 10.0

ThemeCoreClearPulse<public>()<computes>:float = 1.0

# How fast it approaches the state color (per second; larger changes faster)
ThemeCoreFadePerSecond<public>()<computes>:float = 6.0

# Event flashes
# Jump from the ground
ThemeCoreJumpFlash<public>()<computes>:avatar_core_flash = avatar_core_flash{Color := color{R := 0.85, G := 1.0, B := 1.0}, Intensity := 6.0, ShellFlash := 0.0, Seconds := 0.18}

# Air jump
ThemeCoreAirJumpFlash<public>()<computes>:avatar_core_flash = avatar_core_flash{Color := color{R := 0.36, G := 0.78, B := 1.0}, Intensity := 8.0, ShellFlash := 0.35, Seconds := 0.3}

# Landing (the strength when landing at ThemeCoreLandFullSpeedCmPerSecond; slower is weaker. Landings slower than ThemeCoreLandMinSpeedCmPerSecond do not flash)
ThemeCoreLandFlash<public>()<computes>:avatar_core_flash = avatar_core_flash{Color := ThemeWhite(), Intensity := 7.0, ShellFlash := 0.5, Seconds := 0.2}

ThemeCoreLandMinSpeedCmPerSecond<public>()<computes>:float = 300.0

ThemeCoreLandFullSpeedCmPerSecond<public>()<computes>:float = 1800.0

# Dash
ThemeCoreDashFlash<public>()<computes>:avatar_core_flash = avatar_core_flash{Color := color{R := 1.0, G := 0.92, B := 0.5}, Intensity := 12.0, ShellFlash := 1.0, Seconds := 0.35}

# Touched a hazard (the screen is covered right away and the player respawns)
ThemeCoreHitFlash<public>()<computes>:avatar_core_flash = avatar_core_flash{Color := color{R := 1.0, G := 0.18, B := 0.24}, Intensity := 10.0, ShellFlash := 1.0, Seconds := 0.6}

# Respawned (restarting at a checkpoint)
ThemeCoreRespawnFlash<public>()<computes>:avatar_core_flash = avatar_core_flash{Color := ThemeWhite(), Intensity := 10.0, ShellFlash := 0.8, Seconds := 0.8}

# Picked up an orb (flashes in the AccentColor of the picked effect's card_info_component if it has one, otherwise in this color. Instant effects such as time and checkpoint flash too)
ThemeCorePickupFlash<public>()<computes>:avatar_core_flash = avatar_core_flash{Color := ThemePink(), Intensity := 9.0, ShellFlash := 0.6, Seconds := 0.45}

# Cleared (the clear sequence has started)
ThemeCoreClearFlash<public>()<computes>:avatar_core_flash = avatar_core_flash{Color := ThemeWhite(), Intensity := 14.0, ShellFlash := 1.0, Seconds := 0.5}

ThemeShellTintCoreMix<public>()<computes>:float = 0.2

# Rim light (RimIntensity): standing still → running / in the air (blended by speed) / during an effect or the clear sequence
ThemeShellRimIdleIntensity<public>()<computes>:float = 1.5

ThemeShellRimMoveIntensity<public>()<computes>:float = 2.5

ThemeShellRimBuffIntensity<public>()<computes>:float = 3.0

# ---- Carried light (avatar_carried_light_component) ----
# Brightness at full level (candela). About Intensity / 9 lux at 3 m
CarriedLightIntensity<public>()<computes>:float = 60.0

# Reach of the light (cm; AttenuationRadius. Slightly larger than CarriedLightRevealRadiusCm, the radius that counts as lit)
CarriedLightAttenuationCm<public>()<computes>:float = 1000.0

# Light color (a warm lantern color)
CarriedLightColor<public>()<computes>:color = color{R := 1.0, G := 0.82, B := 0.55}

# Radius within which a platform counts as lit (cm, at full level; it shrinks with the brightness while fading in or out)
CarriedLightRevealRadiusCm<public>()<computes>:float = 650.0

# Seconds to fade in / fade out
CarriedLightFadeInSeconds<public>()<computes>:float = 0.35

CarriedLightFadeOutSeconds<public>()<computes>:float = 0.9

# Flicker (fraction of the brightness, 0 to 1) and flickers per second
CarriedLightFlicker<public>()<computes>:float = 0.06

CarriedLightFlickerHz<public>()<computes>:float = 1.3

# Interval for checking requests while off (seconds)
CarriedLightIdleSeconds<public>()<computes>:float = 0.1
