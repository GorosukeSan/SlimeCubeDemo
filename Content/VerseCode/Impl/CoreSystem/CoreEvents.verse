using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }

# SlimeCube events that cross folders (parts in any folder may send them)
# What it does: types only. Nothing is placed in the level

# Request to send a runner back to the checkpoint (or the start if there is none)
# Direction: to the entity of that player's custom character body (Motor.Entity.SendDown). Receivers are the body's components (the one that runs the body's flow, plus visual components). Nobody stops it
# Sender: various (hazard blocks etc.), hence Sender. Receiver: components on the body's entity. Not consumed
core_respawn_request_event<public> := class(scene_event):
    # The requesting component
    Sender<public>:component
    # The player to send back
    Agent<public>:agent

# Request to shorten a runner's time (e.g. the orb effect "time -N seconds")
# Direction: to the entity of that player's custom character body (Motor.Entity.SendDown). Receivers are the body's components (the one that runs the body's flow, plus visual components). Nobody stops it
# Sender: various (an item's effect etc.), hence Sender. Receiver: components on the body's entity. Not consumed
core_time_bonus_request_event<public> := class(scene_event):
    # The requesting component
    Sender<public>:component
    # The player whose time is shortened
    Agent<public>:agent
    # Seconds to subtract (the time never goes below 0)
    Seconds<public>:float

# Request to change a runner's respawn point (touching a checkpoint, the orb effect "make this the checkpoint", etc.)
# Direction: to the entity of that player's custom character body (Motor.Entity.SendDown). Receivers are the body's components (the one that runs the body's flow, plus visual components). Nobody stops it
# Sender: various (checkpoint blocks, an item's effect, etc.), hence Sender. Receiver: components on the body's entity. Not consumed
core_respawn_point_request_event<public> := class(scene_event):
    # The requesting component
    Sender<public>:component
    # The player whose respawn point changes
    Agent<public>:agent
    # Position to return to (feet; world, cm)
    RespawnPosition<public>:vector3
    # Horizontal facing after returning (degrees)
    RespawnYawDegrees<public>:float

# Notice that a runner was sent back to the checkpoint (or the start if there is none)
# Direction: downward from the entity of that player's custom character body (Entity.SendDown). Receiver: visual components on the body's entity and its children (e.g. to flash). Not consumed
# Sender: the component that runs the body's flow, right after moving the body back
core_respawned_event<public> := class(scene_event):
    # The player who was sent back
    Agent<public>:agent
    # Position they were returned to (feet; world, cm)
    Position<public>:vector3

# Notice that a bounce pad launched a body
# Direction: to the entity of the launched body (Motor.Entity.SendDown). Receiver: components on the body's entity and its children (e.g. to play a sound). Not consumed
# Sender: the bounce pad, right after it set the body's upward speed
core_bounced_event<public> := class(scene_event):
    # The bounce pad's component
    Sender<public>:component
