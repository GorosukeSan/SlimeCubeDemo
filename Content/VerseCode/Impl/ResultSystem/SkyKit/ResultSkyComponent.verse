using { /Fortnite.com/Devices }
using { /Verse.org/Colors }
using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { ResultSystem }
using { ResultSystem.TooltipKit }
using { Package.DaySkySystem }

# What it does: the sky behind the result stage, painted with a Day Sequence Device of its own (sky colors, stars, clouds as the nebula, fog as the horizon).
#   The device only works inside a box around the stage, and what counts is where a player's camera is: whoever watches a result sees this sky,
#   everyone else keeps the sky of the level (LightingSystem's lighting_component)
# Placement: the result stage entity (with result_stage_component), as a component of the placed instance (the device is in the level)
# When: the look changes when a set is picked; the box follows when the stage moves next to a map
# Requires / notes: DaySequence must be another device than the one of lighting_component
result_sky_component<public> := class<final_super>(component, result_sky_extension):

    # The Day Sequence Device for the result stage
    @editable:
        ToolTip := ResultSkyDaySequenceToolTip
        Categories := array{ResultCategory}
    DaySequence<public>:day_sequence_device = day_sequence_device{}

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        set DaySequence.IsVolumeEnabled = true
        set DaySequence.BlendMode = day_sequence_blend_mode.Volume
        # No blending: it would go through a red evening sky on the way
        set DaySequence.BlendDistance = 0.0
        set DaySequence.BlendTime = 0.0
        set DaySequence.VolumeExtent = ResultSkyBoxCm()
        set DaySequence.Priority = ResultSkyPriority()
        MoveSky(Entity.GetGlobalTransform().Translation)

    ShowSky<override>(Name:string):void =
        DaySequence.ShowLook(ResultSkyLookOf(Name), ?Jump := true)

    MoveSky<override>(Spot:vector3):void =
        DaySequence.SetGlobalTransform(transform{Translation := Spot})

# The box around the stage root in which the sky shows (cm). Holds the stage camera; much smaller than the distance to the courses (ResultStageNearLeftCm)
ResultSkyBoxCm<public>()<computes>:vector3 = vector3{Forward := 4000.0, Left := 4000.0, Up := 4000.0}

# Above the level's own Day Sequence Device
ResultSkyPriority<public>()<computes>:int = 9000

# The sky of the backdrop called Name (a name without a sky of its own gets a plain noon)
ResultSkyLookOf<public>(Name:string)<transacts>:day_sky_look =
    if (Name = "space"):
        # Late enough for the stars, early enough that the sun still lights the clouds, which make the nebula
        day_sky_look:
            Hour := 20.5
            Sun := option{day_sky_sun_look{Intensity := 3.0, Flare := false}}
            Skylight := option{day_sky_skylight_look{Intensity := 1.0}}
            Sky := option:
                day_sky_gradient_look:
                    GradientBlend := 5.0
                    LowColor := color{R := 0.008, G := 0.005, B := 0.040}
                    MidColor := color{R := 0.002, G := 0.004, B := 0.022}
                    HighColor := color{R := 0.001, G := 0.002, B := 0.010}
                    Atmosphere := false
                    MoonIntensity := 0.0
                    StarBrightness := 20.0
            # Thick at the horizon, so that no edge shows between the sky and what is below it
            Fog := option{day_sky_fog_look{Color := color{R := 0.020, G := 0.010, B := 0.070}, SunwardColor := color{R := 0.020, G := 0.010, B := 0.070}, Density := 0.05, MaxOpacity := 1.0}}
            Clouds := option{day_sky_cloud_look{LightColor := color{R := 0.55, G := 0.20, B := 0.65}, ShadowColor := color{R := 0.09, G := 0.03, B := 0.17}, Brightness := 1.2, Coverage := 0.45, Opacity := 0.7}}
    else if (Name = "sea"):
        day_sky_look:
            Hour := 12.0
            Sky := option:
                day_sky_gradient_look:
                    GradientBlend := 2.0
                    LowColor := color{R := 0.41, G := 0.46, B := 0.50}
                    MidColor := color{R := 0.18, G := 0.33, B := 0.48}
                    HighColor := color{R := 0.08, G := 0.22, B := 0.46}
            Fog := option{day_sky_fog_look{Color := color{R := 0.45, G := 0.70, B := 0.92}, SunwardColor := color{R := 0.45, G := 0.70, B := 0.92}, Density := 0.05, MaxOpacity := 1.0}}
            Clouds := option{day_sky_cloud_look{LightColor := color{R := 0.90, G := 0.95, B := 1.0}, ShadowColor := color{R := 0.50, G := 0.70, B := 0.90}, Brightness := 5.0, Coverage := 0.3}}
    else:
        day_sky_look{Hour := 12.0}
