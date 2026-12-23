using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }

# Sent when the result screen starts showing
# Direction: down from the result stage entity (SendDown). Receivers: components on the same entity and its children (result_camera_component in CameraExperimentalKit switches that person's camera to the stage). Not consumed
# Sender: result_stage_component, on BeginResult
result_started_event<public> := class(scene_event):
    # The stage (sender)
    Stage<public>:result_stage_component
    # The viewer
    Agent<public>:agent
    # Clear time (seconds)
    Seconds<public>:float

# Sent when the result screen stops showing
# Direction: down from the result stage entity (SendDown). Receivers: result_camera_component and others. Not consumed
# Sender: result_stage_component, on EndResult, when the viewer leaves, or when the simulation ends
result_ended_event<public> := class(scene_event):
    # The stage (sender)
    Stage<public>:result_stage_component
    # The former viewer
    Agent<public>:agent
