using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/Simulation/Tags }
using { Library.PlayerSystem }

# The tags of SwingSystem that extend a tag of another System

# Tag on an agent who is swinging (rope attached: waiting on the ground or swinging). This tag (and IsSwinging / GetSwingState of SwingEvent.verse, which read it) is the only entry point for checking the swing state
# What is actually attached is a subclass: swing_anchored_tag (waiting on the ground) or swing_pendulum_tag (swinging). Both are found as swinging_tag. swing_ability_component adds and removes them (never attach directly)
# A controlled_movement_tag subclass, so gravity (GravitySystem) and hover (HoverSystem) do not overwrite this agent's velocity
swinging_tag<public> := class(controlled_movement_tag):

# Tag on an agent waiting on the ground with only a rope attached (swing_state.Anchored). swinging_tag subclass
swing_anchored_tag<public> := class(swinging_tag):

# Tag on an agent swinging as a pendulum (swing_state.Swinging). swinging_tag subclass
swing_pendulum_tag<public> := class(swinging_tag):
