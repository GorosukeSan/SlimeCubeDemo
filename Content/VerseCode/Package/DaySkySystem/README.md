# DaySkySystem

The look of a sky as plain values, and one function that writes it to a Day Sequence Device. Keep the looks of your game in code (day, dusk, a color for the result screen ...) and show any of them on one device instead of placing a device per look.

## Setup (placement)

Place one Day Sequence Device and give it to your component as an `@editable`. For a sky that is only seen in one place, use a second device limited to a volume.

```verse
using { Package.DaySkySystem }

Night:day_sky_look = day_sky_look:
    Hour := 0.0
    Skylight := option{day_sky_skylight_look{Intensity := 0.05}}

DaySequence.ShowLook(Night)
```

## API
- `day_sky_look`: `Hour` (0 to 24) and the parts `Sun`, `Skylight`, `Sky`, `Fog`, `Clouds`. A part left out keeps the engine's own look for that hour.
- `(Device:day_sequence_device).ShowLook(Look, ?Jump := false)`: writes the look. With `Jump` the hour is taken at once and only for this device; without it the time of the whole level moves there within about a second, through every sky in between.

## Notes
- Needs UEFN v44.10 or later (the settings of the device can be written from Verse since then).
- Set `BlendTime` of a device limited to a volume to 0 when the look must appear at once: with the default of 1 second the colors in between are visible.
- What was written last is what is shown.
