using { /Verse.org/Colors }

# What it does: gathers the lighting values in one place
#   - Time-of-day preset names and their brightness order: LightingSystem's lighting_component picks by the name in the map's course_map_component.LightingPreset (LightingDefaultPresetName if empty)
#     and transmits on that preset's channel_device (the look comes from the level's Day Sequence Devices, set up in the level)
#   (the carried light's values are in AvatarTheme.verse, the lit-only platforms' in GimmickTheme.verse)
#   Kept apart from UiTheme.verse (so lighting can be tuned on its own). Change values only here
# Placement: this file only. Nothing is placed in the level
# Units: light brightness is sphere_light_component.Intensity (candela). Colors are 0 to 1
# Lighting uses the engine's default lights plus Day Sequence Devices (no custom directional_light_component presets and no background sky sphere)

# Preset used when a map sets none (empty). Lobby, result and normal stages
LightingDefaultPresetName<public>()<computes>:string = "day"

# Selectable preset names (lighting_component transmits on the channel of this name; "lighting" in the map JSON)
LightingPresetNames<public>()<computes>:[]string = array{"day", "dusk", "dark"}

# Brightness order of the presets (used by Rule when several players are in different maps; larger is brighter). Unknown names are 0
LightingPresetBrightness<public>(Name:string)<computes>:float =
    if (Name = "day") then 3.0
    else if (Name = "dusk") then 2.0
    else if (Name = "dark") then 1.0
    else 0.0
