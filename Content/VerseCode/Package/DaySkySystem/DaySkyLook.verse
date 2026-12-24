using { /Verse.org/Colors }
using { /Verse.org/Simulation }
using { /Fortnite.com/Devices }

# The look of a sky as plain values, and how a look is written to a Day Sequence Device
#   A part a look leaves out (sun, sky light, sky, fog, clouds) keeps the engine's own look for that time of day

# The sunlight
day_sky_sun_look<public> := struct:
    # lux
    Intensity<public>:float = 10.0
    Flare<public>:logic = true

# The light that comes from the sky
day_sky_skylight_look<public> := struct:
    # Factor (1 = the engine's own)
    Intensity<public>:float = 1.0

# The colors of the sky and the stars and moon in it
day_sky_gradient_look<public> := struct:
    # How strongly the three colors cover the engine's own sky (0 = not at all)
    GradientBlend<public>:float = 0.0
    LowColor<public>:color = color{}
    MidColor<public>:color = color{}
    HighColor<public>:color = color{}
    # Whether the engine's own air (the blue of the day, the glow at the horizon) is drawn
    Atmosphere<public>:logic = true
    MoonIntensity<public>:float = 0.2
    StarBrightness<public>:float = 0.0

day_sky_fog_look<public> := struct:
    Color<public>:color = color{}
    # The fog's color toward the sun
    SunwardColor<public>:color = color{}
    # 0 to 10
    Density<public>:float = 0.01
    # How much the fog can cover at most (0 to 1)
    MaxOpacity<public>:float = 0.125

day_sky_cloud_look<public> := struct:
    LightColor<public>:color = color{}
    ShadowColor<public>:color = color{}
    Brightness<public>:float = 5.0
    # How much of the sky they cover (0 to 1)
    Coverage<public>:float = 0.4
    Opacity<public>:float = 1.0

# A whole look
day_sky_look<public> := struct:
    # Time of day (hours, 0 to 24); it does not move on
    Hour<public>:float = 12.0
    Sun<public>:?day_sky_sun_look = false
    Skylight<public>:?day_sky_skylight_look = false
    Sky<public>:?day_sky_gradient_look = false
    Fog<public>:?day_sky_fog_look = false
    Clouds<public>:?day_sky_cloud_look = false

# Writes Look to the device. The parts Look leaves out are switched back to the engine's own
#   Jump: take the hour at once and only for this device. Otherwise the time of the whole level moves there within a second or so, through every sky in between
(Device:day_sequence_device).ShowLook<public>(Look:day_sky_look, ?Jump:logic = false):void =
    set Device.DayNightCycleMode = if (Jump?) then day_night_cycle_mode.LocalFixedTime else day_night_cycle_mode.FixedTime
    set Device.DayNightCycleTime = Look.Hour
    if (Sun := Look.Sun?):
        set Device.SunlightIntensity = Sun.Intensity
        set Device.IsSunFlareEnabled = Sun.Flare
    if (Skylight := Look.Skylight?):
        set Device.SkylightIntensity = Skylight.Intensity
    if (Sky := Look.Sky?):
        set Device.SkyGradientBlend = Sky.GradientBlend
        set Device.SkyGradientLowColor = Sky.LowColor
        set Device.SkyGradientMidColor = Sky.MidColor
        set Device.SkyGradientHighColor = Sky.HighColor
        set Device.IsSkyAtmosphereEnabled = Sky.Atmosphere
        set Device.MoonIntensity = Sky.MoonIntensity
        set Device.StarBrightness = Sky.StarBrightness
    if (Fog := Look.Fog?):
        set Device.FogColor = Fog.Color
        set Device.FogDirectionalInscatteringColor = Fog.SunwardColor
        set Device.FogDensity = Fog.Density
        set Device.FogMaxOpacity = Fog.MaxOpacity
    if (Clouds := Look.Clouds?):
        set Device.CloudLightColor = Clouds.LightColor
        set Device.CloudShadowColor = Clouds.ShadowColor
        set Device.CloudLightingBrightness = Clouds.Brightness
        set Device.CloudCoverage = Clouds.Coverage
        set Device.CloudOpacity = Clouds.Opacity
    set Device.ShouldOverrideSunlight = logic{Look.Sun?}
    set Device.ShouldOverrideSkylight = logic{Look.Skylight?}
    set Device.ShouldOverrideSky = logic{Look.Sky?}
    set Device.ShouldOverrideFog = logic{Look.Fog?}
    set Device.ShouldOverrideCloud = logic{Look.Clouds?}
