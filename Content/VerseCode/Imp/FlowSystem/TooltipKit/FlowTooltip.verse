

FlowCategory<public><localizes>:message = "SlimeCube Flow"
# Flow
GameCoverSecondsToolTip<public><localizes>:message = "Seconds until the clear effect covers the screen. The burst spreads during this time; once covered, the player is moved to the result stage. Default 0.7"

GameRevealSecondsToolTip<public><localizes>:message = "Seconds for the burst to shrink away on the result stage. Default 0.5"

GameResultSecondsToolTip<public><localizes>:message = "Seconds to show the result screen before returning to the lobby. Default 5"

GameRunnerWaitToolTip<public><localizes>:message = "Maximum seconds to wait for the custom character of a joined player (the flow_runner_component from the loadout). Default 15"

LobbySpacingToolTip<public><localizes>:message = "Spacing between lobby standing spots (cm). Default 250"

LobbyColumnsToolTip<public><localizes>:message = "Number of players per row in the lobby. Extra players go to rows behind. Default 4"

LobbyYawToolTip<public><localizes>:message = "Horizontal facing of players standing in the lobby (degrees; added to the rotation of this entity). Default 0"

RunnerTimerIntervalToolTip<public><localizes>:message = "Interval for rewriting the timer text during a run (seconds). Default 0.1"

RunnerTimerYToolTip<public><localizes>:message = "Timer position (vertical screen ratio, 0.0 to 1.0). Used only when the text_hud_component is created at start. Default 0.08"

GameEnterHoldToolTip<public><localizes>:message = "Seconds to keep the screen covered when entering a map (until the map select card animation ends). Default 0.4"

RetireActionToolTip<public><localizes>:message = "Button that opens the confirm menu for quitting mid-run (retire). If empty, hold the standard WeaponSecondary (right click / gamepad LT) for HoldSeconds."

RetireTitleToolTip<public><localizes>:message = "Title of the retire confirm menu."

RetireHoldToolTip<public><localizes>:message = "Seconds to hold before the retire confirm menu opens (prevents accidental presses). 0 means on press. Default 1.2"

FlowItemCategory<public><localizes>:message = "SlimeCube Items"
# Items
ItemUseActionToolTip<public><localizes>:message = "Button that performs the action of the item the player has (rope / dash). If empty, the standard WeaponPrimary (left click / gamepad RT)."

FlowMissionCategory<public><localizes>:message = "SlimeCube Missions"
# Missions
MissionShowSecondsToolTip<public><localizes>:message = "Seconds the mission list stays on screen at the start of a run and after a clear. Default 5"

FlowSoundCategory<public><localizes>:message = "SlimeCube Sound"
# Sound

SoundVolumeToolTip<public><localizes>:message = "Loudness of every cue (1 = as recorded). Default 1"

SoundPitchSpreadToolTip<public><localizes>:message = "Each play is pitched up or down at random by up to this much (0 = always the same). Default 0.04"

FlowTagCategory<public><localizes>:message = "SlimeCube Tag Mode"
# Tag mode
TagRoundSecondsToolTip<public><localizes>:message = "Length of a round (seconds). Default 60"

TagTouchDistanceToolTip<public><localizes>:message = "Bodies closer than this (center to center, cm) tag. Default 130"

TagImmuneSecondsToolTip<public><localizes>:message = "Seconds after a tag during which nobody can be tagged (in Classic: no tag-backs). Default 1.5"

TagResultSecondsToolTip<public><localizes>:message = "Seconds the result stays on screen before everyone returns to the lobby. Default 4"

TagBotPrefabToolTip<public><localizes>:message = "Prefab of an NPC: a body with flow_tag_bot_component on its root. Without it there are no NPCs."

TagBotCountToolTip<public><localizes>:message = "How many NPCs join on Normal (Easy has one fewer, Hard two more; 1 on 1 always brings one). Default 3"

TagArenaCenterToolTip<public><localizes>:message = "Middle of the arena, measured from the map's start (cm). The defaults fit the Tag Arena. Default Forward 800"

TagArenaHalfSizeToolTip<public><localizes>:message = "How far NPCs may go from the middle of the arena along each axis (cm). Default 1300"

TagBotSpeedOrbNamesToolTip<public><localizes>:message = "An orb whose name starts with one of these words gives an NPC its speed item. Orbs on none of the three lists give one of the items at random."

TagBotDashOrbNamesToolTip<public><localizes>:message = "An orb whose name starts with one of these words gives an NPC its dash item."

TagBotLeapOrbNamesToolTip<public><localizes>:message = "An orb whose name starts with one of these words gives an NPC its leap item (NPCs cannot swing, so the Swing orb is listed here)."
