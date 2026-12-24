using { /Verse.org/Colors }
using { /Verse.org/Simulation }
using { Package.DaySkySystem }

# The look of the preset called Name (unknown names mean day)
LightingLookOf<public>(Name:string)<transacts>:day_sky_look =
    if (Name = "dark"):
        # The hour alone leaves the whole sky a bright blue, so every part is darkened
        day_sky_look:
            Hour := 0.0
            Sun := option{day_sky_sun_look{Intensity := 0.0, Flare := false}}
            Skylight := option{day_sky_skylight_look{Intensity := 0.05}}
            Sky := option:
                day_sky_gradient_look:
                    GradientBlend := 1.0
                    LowColor := color{R := 0.010, G := 0.014, B := 0.035}
                    MidColor := color{R := 0.004, G := 0.007, B := 0.022}
                    HighColor := color{R := 0.0, G := 0.002, B := 0.008}
                    MoonIntensity := 0.1
                    StarBrightness := 4.0
            Fog := option{day_sky_fog_look{Color := color{R := 0.004, G := 0.006, B := 0.016}, SunwardColor := color{R := 0.010, G := 0.012, B := 0.020}}}
            Clouds := option{day_sky_cloud_look{LightColor := color{R := 0.030, G := 0.035, B := 0.060}, ShadowColor := color{R := 0.004, G := 0.006, B := 0.016}, Brightness := 0.3}}
    else if (Name = "dusk"):
        day_sky_look{Hour := 18.5}
    else:
        day_sky_look{Hour := 12.0}
