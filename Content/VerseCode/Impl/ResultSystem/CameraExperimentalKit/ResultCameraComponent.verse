using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { Library.SceneGraphSystem }
using { Library.PlayerSystem }
using { Package.CharacterSystem.CameraExperimentalKit }
using { ResultSystem.TooltipKit }

# What it does: shows the result stage's fixed view to whoever is watching the result screen. From result_started_event to result_ended_event the
#   person's own camera (character_camera_component) stands at the stage camera's position with the stage's field of view (PushFixedView)
# Placement: the result stage entity (Result; same entity as result_stage_component)
# When: on result_stage_component's BeginResult / EndResult (driven by their events)
# Events received: result_started_event / result_ended_event (not consumed)
# Requires / notes: the person's custom character needs a character_camera_component. Code outside this folder (CameraExperimentalKit) must not use this type
# Unverified: the positive direction of Yaw / Pitch (adjust with the stage's CameraYawDegrees / CameraPitchDegrees)
result_camera_component<public> := class<final_super>(component):

    # Per watcher: cancel to give the usual view back
    var<private> Views:[agent]cancelable = map{}

    OnEndSimulation<override>():void =
        for (Agent -> View : Views):
            Detach(Agent)
        (super:)OnEndSimulation()

    OnReceive<override>(SceneEvent:scene_event):logic =
        if (Started := result_started_event[SceneEvent]):
            Attach(Started.Agent, Started.Stage)
        else if (Ended := result_ended_event[SceneEvent]):
            Detach(Ended.Agent)
        false

    Attach<private>(Agent:agent, Stage:result_stage_component):void =
        Detach(Agent)
        if (Own := FindCamera[Agent]):
            View := Own.PushFixedView(Stage.GetCameraTransform(), ?ViewFovDegrees := Stage.CameraFieldOfViewDegrees)
            if (set Views[Agent] = View) {}
        else:
            Print("[result_camera_component] no character_camera_component for this player; the view stays as it is")

    Detach<private>(Agent:agent):void =
        if (View := Views[Agent]):
            View.Cancel()
        set Views = Views.RemoveKey(Agent)

    # The camera on the custom character of Agent. Fails if there is none
    FindCamera<private>(Agent:agent)<decides><transacts>:character_camera_component =
        Slot := Entity.FindScopedComponent[player_manager_component].FindSlot[player[Agent]]
        Found := for (Own : Slot.Entity.FindDescendantComponents(character_camera_component)):
            Own
        Found[0]
