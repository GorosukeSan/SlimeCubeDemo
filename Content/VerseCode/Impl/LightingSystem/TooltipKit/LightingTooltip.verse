# @editable tooltips and category for time-of-day switching (lighting_component)
# (in their own file because each System's main TooltipKit file is shared)

LightingCategory<public><localizes>:message = "SlimeCube Lighting"
LightingDaySequenceToolTip<public><localizes>:message = "The level's Day Sequence Device. The look of the current preset (day / dusk / dark) is written to it"
LightingDayChannelToolTip<public><localizes>:message = "Not used. The looks are written to DaySequence"
LightingDuskChannelToolTip<public><localizes>:message = "Not used. The looks are written to DaySequence"
LightingDarkChannelToolTip<public><localizes>:message = "Not used. The looks are written to DaySequence"
LightingPollSecondsToolTip<public><localizes>:message = "Interval (seconds) for re-checking which map each player is in. Default 0.25"
LightingRuleToolTip<public><localizes>:message = "Which preset to use when several players are in different maps. Brightest = the brightest preset (day if anyone is in the lobby or result), Darkest = the darkest preset. Default Brightest"
LightingForcePresetToolTip<public><localizes>:message = "If not empty, always use the preset with this name (day / dusk / dark) regardless of player locations. For trying looks. Default empty"
