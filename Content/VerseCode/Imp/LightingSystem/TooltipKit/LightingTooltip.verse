# @editable tooltips and category for time-of-day switching (lighting_component)
# (in their own file because each System's main TooltipKit file is shared)

LightingCategory<public><localizes>:message = "SlimeCube Lighting"
LightingDayChannelToolTip<public><localizes>:message = "channel_device to transmit on when switching to day. Wire its received event in the editor to FadeOut the dusk and night Day Sequences"
LightingDuskChannelToolTip<public><localizes>:message = "channel_device to transmit on when switching to dusk. Wire its received event to FadeIn the dusk Day Sequence and FadeOut the night one"
LightingDarkChannelToolTip<public><localizes>:message = "channel_device to transmit on when switching to night (dark). Wire its received event to FadeIn the night Day Sequence and FadeOut the dusk one"
LightingPollSecondsToolTip<public><localizes>:message = "Interval (seconds) for re-checking which map each player is in. Default 0.25"
LightingRuleToolTip<public><localizes>:message = "Which preset to use when several players are in different maps. Brightest = the brightest preset (day if anyone is in the lobby or result), Darkest = the darkest preset. Default Brightest"
LightingForcePresetToolTip<public><localizes>:message = "If not empty, always use the preset with this name (day / dusk / dark) regardless of player locations. For trying looks. Default empty"
