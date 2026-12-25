using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }

# Adds Lens to Agent's camera director (the first camera_director_component found under the agent) with Priority (higher wins over other cameras).
#   Returns the cancelable of AddCamera: Cancel it to remove the camera from the director (the view returns to the previous camera).
#   Fails when the agent has no camera_director_component or the camera could not be added (the view is unchanged)
#   Add the camera after its entity has entered the scene
# Requirements / notes:
#   There is a known issue on v43.00 play servers where camera_director_component is not found (this then fails)
(Agent:agent).AddCameraToDirector<public>(Lens:camera_component, Priority:int)<decides><transacts>:cancelable =
    Agent.FindCameraDirector[].AddCamera[Lens, Priority]

# The first camera_director_component found under Agent. Fails if there is none
(Agent:agent).FindCameraDirector<public>()<decides><transacts>:camera_director_component =
    Directors := for (Director : Agent.FindDescendantComponents(camera_director_component)):
        Director
    Directors[0]
