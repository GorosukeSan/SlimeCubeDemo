using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { /Verse.org/Colors }
using { /Verse.org/Random }
using { Library.SceneGraphSystem }
using { Library.PlayerSystem }
using { Library.CharacterSystem }
using { Library.PickupSystem }
using { Library.WidgetSystem }
using { MapSelectSystem }

# The Tag mode's data: the cast of NPCs (names and traits), the names of the rule / level / size / start options (the same names the
#   mode tab of the menu shows) and every text the mode puts on screen. Change wording and the cast here

# A ready-made NPC: a name and the traits that make its character
flow_tag_cast<internal> := struct<computes>:
    Name:string
    Traits:[]flow_tag_trait

# The NPC characters: a name and the traits behind it (single traits and mixes)
TagCast<internal>:[]flow_tag_cast = array{
    flow_tag_cast{Name := "Trickster", Traits := array{flow_tag_trait.Tricky}},
    flow_tag_cast{Name := "Daredevil", Traits := array{flow_tag_trait.Challenger}},
    flow_tag_cast{Name := "Plain Jane", Traits := array{flow_tag_trait.Pure}},
    flow_tag_cast{Name := "Buddy", Traits := array{flow_tag_trait.Team}},
    flow_tag_cast{Name := "Scaredy", Traits := array{flow_tag_trait.Coward}},
    flow_tag_cast{Name := "Dozer", Traits := array{flow_tag_trait.Sleepy, flow_tag_trait.Challenger}},
    flow_tag_cast{Name := "Schemer", Traits := array{flow_tag_trait.Tricky, flow_tag_trait.Team}},
    flow_tag_cast{Name := "Wildcard", Traits := array{flow_tag_trait.Tricky, flow_tag_trait.Challenger}},
    flow_tag_cast{Name := "Shadow", Traits := array{flow_tag_trait.Coward, flow_tag_trait.Team}}}

# The Mode value of tag maps (course_map_component.Mode): one name, defined with the tag tab
TagModeName<public>:string = MapSelectTagMode

# The Tag tab's choice groups and options the mode understands (map_select_mode_tab_component.OptionGroups / OptionNames).
#   MakeTagSettings (FlowTagRound.verse) turns these names into flow_tag_settings
TagRuleGroup<public>:string = "Rule"

TagRuleClassic<public>:string = "Classic"

TagRuleSpread<public>:string = "Spread"

TagRuleKnockout<public>:string = "Knockout"

TagLevelGroup<public>:string = "Level"

TagLevelEasy<public>:string = "Easy"

TagLevelNormal<public>:string = "Normal"

TagLevelHard<public>:string = "Hard"

TagSizeGroup<public>:string = "Size"

TagSizeDuel<public>:string = "1 on 1"

TagStartGroup<public>:string = "Start"

TagStartChase<public>:string = "Chase"

TagStartRun<public>:string = "Run"

TagItMessage<public><localizes>(Seconds:int):message = "YOU ARE IT!  Touch someone   {Seconds}"

TagRunMessage<public><localizes>(Name:string, Seconds:int):message = "{Name} is IT.  RUN!   {Seconds}"

TagHuntMessage<public><localizes>(Left:int, Seconds:int):message = "YOU ARE IT!  {Left} to catch   {Seconds}"

TagSpreadRunMessage<public><localizes>(Its:int, Seconds:int):message = "RUN!  {Its} are IT   {Seconds}"

TagKnockoutRunMessage<public><localizes>(Left:int, Seconds:int):message = "RUN!  {Left} still free   {Seconds}"

TagOutMessage<public><localizes>:message = "Caught! You are out."

TagLoseMessage<public><localizes>:message = "Time up. You were IT... you lose!"

TagWinMessage<public><localizes>:message = "Time up. You got away. You win!"

TagHunterWinMessage<public><localizes>:message = "Everyone caught. IT wins!"

TagHunterLoseMessage<public><localizes>(Left:int):message = "Time up. {Left} got away."

TagSurvivedMessage<public><localizes>:message = "Time up. You stayed free. You win!"

# ---- Numbers of a round (flow_tag_mode_component)

# The round's line at the top of the screen: vertical screen ratio (0 top .. 1 bottom) and text size
TagNoticeYRatio<internal>:float = 0.17

TagNoticeTextSize<internal>:float = 34.0

# After a tag in Spread / Knockout, and after a new IT is announced, nobody can be tagged for this long (seconds; ImmuneSeconds if that is shorter)
TagShortImmuneSeconds<internal>:float = 0.6

# Seconds a knocked-out player reads "Caught! You are out." before going back to the lobby
TagOutSeconds<internal>:float = 2.0

# NPCs start on a circle of this radius around the middle of the arena, this far above it (cm)
TagBotSpawnRadiusCm<internal>:float = 500.0

TagBotSpawnLiftCm<internal>:float = 20.0

# Seconds between putting an NPC's body into the scene and moving it to its spot (a body moved in the frame it was made leaves its meshes behind)
TagBotPlaceDelaySeconds<internal>:float = 0.1

# An NPC this far below the middle of the arena has fallen out (cm); it comes back this far above the middle (cm)
TagBotFallDepthCm<internal>:float = 600.0

TagBotReturnLiftCm<internal>:float = 150.0

# What the announcements call a human player
TagPlayerName<public>:string = "A player"

# Which orbs give an NPC which of its items: the orb's name starts with one of these words (flow_tag_mode_component's defaults)
TagSpeedOrbNames<public>:[]string = array{"Speed"}
TagDashOrbNames<public>:[]string = array{"Boost", "Dash"}
TagLeapOrbNames<public>:[]string = array{"Double Jump", "High Jump", "Swing"}
