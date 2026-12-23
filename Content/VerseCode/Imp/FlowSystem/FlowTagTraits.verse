using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { /Verse.org/Random }
using { Library.SceneGraphSystem }
using { Library.CharacterSystem }
using { Library.CharacterSystem.MoveKit }

# What makes one tag NPC different from another: the traits, the items an NPC can carry, what an NPC is told when it thinks, and the
#   tables that turn traits into numbers (how close IT may come, how much it wants items, when it uses one). Tune the NPCs here;
#   flow_tag_bot_component only steers

# A trait of a tag NPC. A bot has one or more; they add up (flow_tag_bot_component reads them when it decides where to go).
#   Each trait also weighs items differently: how much it wants to fetch one (FetchWeight) and when it uses the one it carries (UseChance)
flow_tag_trait<public> := enum:
    # Nothing special: runs when IT is near, wanders otherwise. Picks up items now and then, uses them when it matters
    Pure
    # Uses the arena: goes for items first, zigzags when chased, keeps its item for the right moment
    Tricky
    # Gambles: lets IT come close and dodges at the last moment, teases IT, jumps a lot; as IT it aims where the target is going.
    #   Uses an item almost as soon as it has one
    Challenger
    # Moves with the others: stays near the group when free, and as IT picks whoever strayed from it. Rarely leaves the group for an item
    Team
    # Runs early and far, toward whatever corner is farthest from IT. Fetches items only when IT is far, and uses one the moment it is scared
    Coward
    # Slow to notice and sometimes just stands there. Walks past items and forgets the one it carries
    Sleepy

# What a tag NPC can carry (one at a time). NPCs have their own, simple version of each item
flow_tag_item<public> := enum:
    # Runs faster for a few seconds
    Speed
    # A short dash, twice
    Dash
    # A much higher jump, twice (also what the Swing orb gives an NPC: it cannot swing)
    Leap

# Why a bot is looking at its item right now
flow_tag_moment<internal> := enum:
    # Nothing is going on
    Calm
    # IT is inside the flee distance
    Chased
    # IT is right behind
    Cornered
    # It is IT and its target is within reach of a burst
    Closing

# An item lying in the arena, as an NPC sees it
flow_tag_item_spot<public> := struct:
    Position<public>:vector3 = vector3{}
    Kind<public>:flow_tag_item = flow_tag_item.Speed

# What a bot is told each time it thinks (made by flow_tag_mode_component). Positions are world positions
flow_tag_view<public> := struct:
    # Is this bot IT
    IsIt<public>:logic = false
    # Where IT is (only meaningful when this bot is not IT and someone is)
    ItPosition<public>:?vector3 = false
    # The other participants that are not IT (position, velocity)
    Others<public>:[]tuple(vector3, vector3) = array{}
    # Items lying around (only the ones that can be taken now)
    Items<public>:[]flow_tag_item_spot = array{}
    # Middle of the arena and how far from it the bot may go (cm, along each axis)
    Center<public>:vector3 = vector3{}
    HalfSizeCm<public>:float = 1200.0

# What the NPCs' items do
ItemSpeedMultiplier<internal>:float = 1.45

ItemSpeedSeconds<internal>:float = 6.0

ItemLeapMultiplier<internal>:float = 1.8

# Seconds between two uses (a bot does not burn both charges at once)
ItemUseGapSeconds<internal>:float = 1.2

# IT closer than this = cornered; a runner closer than this to an IT bot = within reach of a burst (cm)
ItemCorneredDistanceCm<internal>:float = 380.0

ItemClosingDistanceCm<internal>:float = 550.0

# How many times an item can be used once picked up
TagItemCharges<internal>(Item:flow_tag_item)<transacts>:int =
    case (Item):
        flow_tag_item.Speed => 1
        flow_tag_item.Dash => 2
        flow_tag_item.Leap => 2

# Dash item on a body without a dash of its own: a speed factor this high for this long (seconds)
ItemBurstMultiplier<internal>:float = 3.0

ItemBurstSeconds<internal>:float = 0.25

# Leap item: the higher jump is on for this long around the hop (seconds)
ItemLeapSeconds<internal>:float = 0.3

# ---- How a bot steers (flow_tag_bot_component). Distances in cm, times in seconds, weights multiply a direction of length 1

# An item is worth fetching only if IT is farther from it than this share of the bot's own distance to it
BotFetchSafetyRatio<internal>:float = 0.8

# Sleepy: extra time before it thinks again; chance per decision to doze off, and for how long
BotSleepyThinkSeconds<internal>:float = 0.6

BotDozeChance<internal>:float = 0.05

BotDozeMinSeconds<internal>:float = 1.0

BotDozeMaxSeconds<internal>:float = 2.5

# The bot turns back when it is closer than this to the edge of the arena, this strongly; the usable half size never shrinks below the minimum
BotEdgeMarginCm<internal>:float = 150.0

BotEdgeTurnWeight<internal>:float = 2.0

BotMinReachCm<internal>:float = 100.0

# Jumps: when IT is closer than this, when stuck for longer than this, and (Challenger) by this chance per decision
BotJumpDistanceCm<internal>:float = 260.0

BotStuckJumpSeconds<internal>:float = 0.35

BotChallengerHopChance<internal>:float = 0.03

# Stuck = wanting to move (input longer than this) but moving slower than this (cm/s)
BotMovingInputLength<internal>:float = 0.3

BotStuckSpeedCmPerSecond<internal>:float = 120.0

# IT, Team: how much being far from the group's middle counts against being far from the bot when picking a target
BotTeamStragglerWeight<internal>:float = 1.5

# IT, Challenger: aims where the target will be after this many seconds
BotChallengerLeadSeconds<internal>:float = 0.4

# IT: an item comes first when it is nearer than this share of the way to the target: base + (how much the bot wants items) x extra
BotDetourBaseRatio<internal>:float = 0.15

BotDetourFetchRatio<internal>:float = 0.6

# Fleeing: an item counts as "on the way" when its direction and the escape direction agree at least this much (dot product)
BotLureAheadDot<internal>:float = 0.3

# Fleeing, Tricky: swaps sides this often and leans this much to the side
BotZigzagSeconds<internal>:float = 0.5

BotZigzagWeight<internal>:float = 0.9

# Fleeing, Challenger: dodges when IT is closer than this, mostly sideways
BotDodgeDistanceCm<internal>:float = 320.0

BotDodgeSideWeight<internal>:float = 2.0

BotDodgeAwayWeight<internal>:float = 0.3

# Fleeing, Coward: heads for a point this far inside the corner farthest from IT, this strongly
BotCornerMarginCm<internal>:float = 250.0

BotCornerWeight<internal>:float = 0.7

# Wandering: a new place when it is this close to the old one or after a random time in this range; within the arrival distance it stands still; walks at this share of full input
BotGoalReachedCm<internal>:float = 150.0

BotWanderMinSeconds<internal>:float = 2.0

BotWanderMaxSeconds<internal>:float = 4.0

BotArrivedCm<internal>:float = 120.0

BotWanderWeight<internal>:float = 0.8

# Wandering: random places keep this far from the edge of the arena; Team stays within this of the group's middle; Challenger stands this far from IT to tease
BotWanderMarginCm<internal>:float = 300.0

BotGroupSpreadCm<internal>:float = 200.0

BotTeaseDistanceCm<internal>:float = 550.0

# How close IT may come before this bot runs (cm): the traits' distances averaged
TagFleeDistanceCm<public>(Traits:[]flow_tag_trait)<transacts>:float =
    var Sum:float = 0.0
    for (Trait : Traits):
        set Sum += case (Trait):
            flow_tag_trait.Pure => 900.0
            flow_tag_trait.Tricky => 800.0
            flow_tag_trait.Challenger => 420.0
            flow_tag_trait.Team => 900.0
            flow_tag_trait.Coward => 1500.0
            flow_tag_trait.Sleepy => 650.0
    Sum / (Traits.Length * 1.0)

# How much the bot wants items (0 = ignores them, 1 = goes for them first): the traits' weights averaged
TagFetchWeight<public>(Traits:[]flow_tag_trait)<transacts>:float =
    var Sum:float = 0.0
    for (Trait : Traits):
        set Sum += case (Trait):
            flow_tag_trait.Pure => 0.45
            flow_tag_trait.Tricky => 1.0
            flow_tag_trait.Challenger => 0.6
            flow_tag_trait.Team => 0.25
            flow_tag_trait.Coward => 0.35
            flow_tag_trait.Sleepy => 0.12
    Sum / (Traits.Length * 1.0)

# Chance (per decision) that the bot uses its item in this moment: the traits' chances averaged.
#   Tricky waits for the moment, Challenger hardly waits at all, Coward panics early, Sleepy mostly forgets
TagUseChance<internal>(Traits:[]flow_tag_trait, Moment:flow_tag_moment)<transacts>:float =
    var Sum:float = 0.0
    for (Trait : Traits):
        set Sum += case (Trait):
            flow_tag_trait.Pure => case (Moment) { flow_tag_moment.Calm => 0.0, flow_tag_moment.Chased => 0.15, flow_tag_moment.Cornered => 0.6, flow_tag_moment.Closing => 0.5 }
            flow_tag_trait.Tricky => case (Moment) { flow_tag_moment.Calm => 0.0, flow_tag_moment.Chased => 0.05, flow_tag_moment.Cornered => 0.95, flow_tag_moment.Closing => 0.9 }
            flow_tag_trait.Challenger => case (Moment) { flow_tag_moment.Calm => 0.25, flow_tag_moment.Chased => 0.5, flow_tag_moment.Cornered => 0.7, flow_tag_moment.Closing => 1.0 }
            flow_tag_trait.Team => case (Moment) { flow_tag_moment.Calm => 0.0, flow_tag_moment.Chased => 0.2, flow_tag_moment.Cornered => 0.5, flow_tag_moment.Closing => 0.6 }
            flow_tag_trait.Coward => case (Moment) { flow_tag_moment.Calm => 0.0, flow_tag_moment.Chased => 0.9, flow_tag_moment.Cornered => 1.0, flow_tag_moment.Closing => 0.3 }
            flow_tag_trait.Sleepy => case (Moment) { flow_tag_moment.Calm => 0.02, flow_tag_moment.Chased => 0.05, flow_tag_moment.Cornered => 0.15, flow_tag_moment.Closing => 0.1 }
    Sum / (Traits.Length * 1.0)
