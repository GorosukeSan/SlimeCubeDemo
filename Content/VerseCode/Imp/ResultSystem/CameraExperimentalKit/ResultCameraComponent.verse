using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { Library.SceneGraphSystem }
using { Library.PlayerSystem }
using { Library.CharacterSystem.CameraExperimentalKit }
using { ResultSystem.TooltipKit }

# How one person is looking at the result stage. Either their own camera is held at the stage's view, or they got a separate stage camera
result_camera_view<internal> := struct:
    # What to cancel to give the usual view back (the overrides on their own camera, or the stage camera's place on their director)
    Holds:[]cancelable = array{}
    # The separate stage camera (false when their own camera is used)
    StageCamera:?entity = false

# What it does: shows the result stage's fixed view to whoever is watching the result screen. On result_started_event the person's own
#   camera is told to render from the stage camera's position with the stage's field of view (the Library's
#   character_camera_component.PushViewOverride); on result_ended_event the override is taken back.
#   A person whose character has no such camera gets a separate camera entity under this entity, added to their camera director with Priority
# Placement: the result stage entity (Result; same entity as result_stage_component)
# When: on result_stage_component's BeginResult / EndResult (driven by their events)
# Events received: result_started_event / result_ended_event (not consumed)
# Requires / notes: uses the @experimental camera API (perspective_camera_component, camera_director_component), so the island cannot be published. Code outside this folder (CameraExperimentalKit) must not use this type
# Unverified: the positive direction of Yaw / Pitch (adjust with the stage's CameraYawDegrees / CameraPitchDegrees). Whether removing a camera added to a camera_director_component returns to the original (custom character) camera
result_camera_component<public> := class<final_super>(component):

    # Priority over other cameras (higher wins). Keep it above the custom character's camera (default 10). Default 100
    @editable_number(int):
        ToolTip := ResultCameraPriorityToolTip
        Categories := array{ResultCameraCategory}
        MinValue := option{0}
        MaxValue := option{1000}
    Priority<public>:int = 100

    var<private> Views:[agent]result_camera_view = map{}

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

    # The view is shown through the person's own camera (the Library's character_camera_component.PushViewOverride): it renders from
    #   the stage camera's position with the stage's field of view from the next frame on. Handing a separate camera to the director
    #   was not reliable for this: as of v43.00 the change sometimes took about two seconds (a slow blend) even when asked to cut, and
    #   the result opened on the wrong view. A person without such a camera gets a separate stage camera on their director instead
    Attach<private>(Agent:agent, Stage:result_stage_component):void =
        Detach(Agent)
        Made := if (Manager := Entity.FindScopedComponent[player_manager_component], Slot := Manager.FindSlot[player[Agent]]):
            for (Own : Slot.Entity.FindDescendantComponents(character_camera_component)):
                Own.PushViewOverride(Stage.GetCameraTransform(), ?ViewFovDegrees := Stage.CameraFieldOfViewDegrees)
        else:
            array{}
        if (Made.Length > 0):
            if (set Views[Agent] = result_camera_view{Holds := Made}) {}
        else:
            AttachStageCamera(Agent, Stage)

    # The fallback: a fixed camera entity under this entity, added to the person's director
    AttachStageCamera<private>(Agent:agent, Stage:result_stage_component):void =
        Camera := entity{}
        Entity.AddEntities(array{Camera})
        Camera.SetGlobalTransform(Stage.GetCameraTransform())
        Lens := result_cut_camera_component{Entity := Camera}
        set Lens.FieldOfView = Stage.CameraFieldOfViewDegrees * PiFloat / 180.0
        Camera.AddComponents(array{Lens})
        if (set Views[Agent] = result_camera_view{StageCamera := option{Camera}}) {}
        spawn{AddWhenInScene(Agent, Camera, Lens)}

    # Hands the camera to the person's director once the camera's entity has entered the scene (a camera added in the frame its entity
    #   was made took the view only a second or two later: v43.00)
    AddWhenInScene<private>(Agent:agent, Camera:entity, Lens:camera_component)<suspends>:void =
        Sleep(0.0)
        Sleep(0.0)
        # Still the camera of this result? (the result may have ended, or another one started, meanwhile)
        if (Views[Agent].StageCamera? = Camera):
            if (Added := Agent.AddCameraToDirector[Lens, Priority]):
                if (set Views[Agent] = result_camera_view{StageCamera := option{Camera}, Holds := array{Added}}) {}
            else:
                Print("[result_camera_component] camera_director_component not found for this agent, or the camera could not be added")

    Detach<private>(Agent:agent):void =
        if (View := Views[Agent]):
            for (Hold : View.Holds):
                Hold.Cancel()
            if (Camera := View.StageCamera?):
                Camera.RemoveFromParent()
        set Views = Views.RemoveKey(Agent)

# The stage camera: a perspective camera that is cut to and from at once. Without this the director blends from the player's own camera
#   over several frames, and the view sweeps across the map while the result opens (v43.00)
result_cut_camera_component<internal> := class<final_super>(perspective_camera_component):

    GetEnterTransition<override>(SourceCamera:camera_component)<transacts><decides>:camera_transition =
        camera_transition{Blend := camera_mode_blend_pop{}, Duration := 0.02}

    GetExitTransition<override>(DestinationCamera:camera_component)<transacts><decides>:camera_transition =
        camera_transition{Blend := camera_mode_blend_pop{}, Duration := 0.02}
