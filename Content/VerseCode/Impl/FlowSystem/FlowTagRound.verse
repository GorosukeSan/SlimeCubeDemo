using { /Verse.org/Simulation }
using { Package.CharacterSystem }
using { MapSelectSystem }

# One round of the Tag mode: the choices it is played by, who takes part and how far it has got, plus the numbers behind each level.
#   The rules themselves are in flow_tag_mode_component

# What a tag does
flow_tag_rule<public> := enum:
    # One participant is IT; a touch passes it on
    Classic
    # Everyone IT touches becomes IT too
    Spread
    # Whoever IT touches is out
    Knockout

# How tough the NPCs are
flow_tag_level<public> := enum:
    Easy
    Normal
    Hard

# Who is IT first
flow_tag_start<public> := enum:
    # Anyone
    Random
    # The first player
    Chase
    # An NPC
    Run

# How far a round has got
flow_tag_phase<internal> := enum:
    # Nobody has been IT yet
    Waiting
    Playing
    # The result is on the screen
    Finished

# The choices a round is played by
flow_tag_settings<public> := struct:
    Rule<public>:flow_tag_rule = flow_tag_rule.Classic
    Level<public>:flow_tag_level = flow_tag_level.Normal
    Start<public>:flow_tag_start = flow_tag_start.Random
    # One NPC only (the tab's Size choice "1 on 1")
    Duel<public>:logic = false

# One participant of a tag round: a player's body or an NPC's
flow_tag_member<internal> := class<unique>:
    Body:character_motor_component
    # The player (false for an NPC)
    Agent:?agent = false
    # The NPC's brain (false for a player)
    Bot:?flow_tag_bot_component = false

    GetName()<transacts>:string =
        if (Found := Bot?) then Found.DisplayName else TagPlayerName

# One round of tag on one map
flow_tag_match<internal> := class<unique>:
    Settings:flow_tag_settings
    EndsAt:float
    var Phase:flow_tag_phase = flow_tag_phase.Waiting
    # The bodies that are IT (one in Classic; grows in Spread; stays in Knockout)
    var Its:[]character_motor_component = array{}
    var ImmuneUntil:float = 0.0
    # The NPCs taking part
    var Bots:[]flow_tag_member = array{}
    # Whether NPCs were made for this round already (a knocked-out NPC is not replaced)
    var BotsMade:logic = false
    # Players who were knocked out and are on their way back to the lobby (no longer part of the round)
    var Out:[]agent = array{}
    # What the players chose for NPCs (false = not chosen: NPCs join only while a single player is playing)
    var NpcChoice:?logic = false

    # Succeeds if Body is IT
    IsIt(Body:character_motor_component)<decides><transacts>:void =
        Its.Find[Body]

    # Succeeds if Member is a player who was knocked out
    IsOut(Member:flow_tag_member)<decides><transacts>:void =
        Out.Find[Member.Agent?]

# The settings Agent has chosen on the mode's tab. A name the mode does not know (or an empty one) counts as the default
MakeTagSettings<internal>(Tab:map_select_mode_tab_component, Agent:agent)<transacts>:flow_tag_settings =
    flow_tag_settings:
        Rule := TagRuleFromName(Tab.GetChoiceName(Agent, TagRuleGroup))
        Level := TagLevelFromName(Tab.GetChoiceName(Agent, TagLevelGroup))
        Start := TagStartFromName(Tab.GetChoiceName(Agent, TagStartGroup))
        Duel := logic{Tab.GetChoiceName(Agent, TagSizeGroup) = TagSizeDuel}

TagRuleFromName<internal>(Name:string)<transacts>:flow_tag_rule =
    if (Name = TagRuleSpread):
        flow_tag_rule.Spread
    else if (Name = TagRuleKnockout):
        flow_tag_rule.Knockout
    else:
        flow_tag_rule.Classic

TagLevelFromName<internal>(Name:string)<transacts>:flow_tag_level =
    if (Name = TagLevelEasy):
        flow_tag_level.Easy
    else if (Name = TagLevelHard):
        flow_tag_level.Hard
    else:
        flow_tag_level.Normal

TagStartFromName<internal>(Name:string)<transacts>:flow_tag_start =
    if (Name = TagStartChase):
        flow_tag_start.Chase
    else if (Name = TagStartRun):
        flow_tag_start.Run
    else:
        flow_tag_start.Random

# How many NPCs more or fewer than flow_tag_mode_component.BotCount join on this level
TagLevelBotCountDelta<internal>(Level:flow_tag_level)<transacts>:int =
    case (Level):
        flow_tag_level.Easy => -1
        flow_tag_level.Normal => 0
        flow_tag_level.Hard => 2

# Factor on the NPCs' running speed (1 = the player's)
TagLevelSpeedMultiplier<internal>(Level:flow_tag_level)<transacts>:float =
    case (Level):
        flow_tag_level.Easy => 0.82
        flow_tag_level.Normal => 1.0
        flow_tag_level.Hard => 1.12

# Seconds the NPCs keep a decision before thinking again (0 = every tick; larger reacts later)
TagLevelThinkSeconds<internal>(Level:flow_tag_level)<transacts>:float =
    case (Level):
        flow_tag_level.Easy => 0.45
        flow_tag_level.Normal => 0.15
        flow_tag_level.Hard => 0.0
