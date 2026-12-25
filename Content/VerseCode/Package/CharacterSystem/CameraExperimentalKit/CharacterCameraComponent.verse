using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { /Fortnite.com/SceneGraphCameras }
using { /Fortnite.com/Characters }
using { Library.ActivationSystem }
using { Library.PlayerSystem }
using { Library.MovementSystem }
using { Library.SceneGraphSystem }
using { Package.CharacterSystem }
using { Package.CharacterSystem.TooltipKit }

# Camera projection
character_camera_projection<public> := enum:
    # Projection with perspective (3D)
    Perspective
    # Projection without perspective (2D, top-down)
    Orthographic

# How the camera moves
character_camera_rig<public> := enum:
    # The owner can orbit around the character with the view input (mouse, right stick) (fort_boom_arm_camera_modifier)
    Orbit
    # Follows the character at a fixed position and rotation (OffsetCm, YawDegrees, PitchDegrees. Side-scrollers, etc.)
    Fixed

# Role: makes the owner's view a camera showing the custom character. At the start of every round, creates a camera entity as a child of this entity and adds it to the owner's camera_director_component with Priority. Removes and destroys it when the round ends
#   Rig = Orbit (default): the owner can orbit around the character with the view input (OrbitDistanceCm, OrbitHeightCm, OrbitAvoidWalls). Three modifiers are stacked: attach to the orbit center, a boom arm turned by the view input, and with OrbitAvoidWalls a push out of walls. The walking direction follows the view with character_walk_component's Space = View
#   Rig = Fixed: the camera follows as a child of this entity at the position / rotation given by OffsetCm, YawDegrees, PitchDegrees (not moved from Verse every frame). Placed on the same entity as character_face_movement_component, it turns along
# Placement: in the editor, attach to the custom character's entity (the same entity as character_motor_component)
# Requirements / notes: needs UEFN v44 or later, where the camera API is no longer experimental
#   Everything the camera does from frame to frame is done by the engine's modifiers. Nothing here writes to it every frame
# ⚠ Unverified: the positive direction of Yaw / Pitch. If the view faces the wrong way, adjust with YawDegrees / PitchDegrees
character_camera_component<public> := class<final_super>(component):

    # How the camera moves. Default Orbit (the owner can rotate it)
    @editable:
        ToolTip := CameraRigToolTip
        Categories := array{CharacterCameraCategory}
    Rig<public>:character_camera_rig = character_camera_rig.Orbit
    # Orbit: distance from the orbit center to the camera (cm). Default 600
    @editable_number(float):
        ToolTip := CameraOrbitDistanceToolTip
        Categories := array{CharacterCameraCategory}
        MinValue := option{0.0}
        MaxValue := option{10000.0}
    OrbitDistanceCm<public>:float = 600.0
    # Orbit: height of the orbit center above the character's feet (cm). Default 150
    @editable_number(float):
        ToolTip := CameraOrbitHeightToolTip
        Categories := array{CharacterCameraCategory}
        MinValue := option{-1000.0}
        MaxValue := option{5000.0}
    OrbitHeightCm<public>:float = 150.0
    # Orbit: keep the camera in front of walls and floors. Default off
    #   The engine's camera collision does it (fort_collision_push_camera_modifier) on the player's own machine, every drawn frame. Nothing is written from Verse
    #   As of UEFN v43.00 it had no minimum distance (in a tight spot the body fills the screen), and it also came in for a zone volume whose mesh has no collision
    @editable:
        ToolTip := CameraOrbitAvoidWallsToolTip
        Categories := array{CharacterCameraCategory}
    OrbitAvoidWalls<public>:logic = false
    # Projection. Default Perspective
    @editable:
        ToolTip := CameraProjectionToolTip
        Categories := array{CharacterCameraCategory}
    Projection<public>:character_camera_projection = character_camera_projection.Perspective
    # Fixed: camera position (offset from the character's feet, cm). Default 600 behind, 250 up
    @editable:
        ToolTip := CameraOffsetToolTip
        Categories := array{CharacterCameraCategory}
    OffsetCm<public>:vector3 = vector3{Forward := -600.0, Up := 250.0}
    # Fixed: horizontal camera rotation (degrees). Default 0 (the character's front)
    @editable_number(float):
        ToolTip := CameraYawToolTip
        Categories := array{CharacterCameraCategory}
        MinValue := option{-360.0}
        MaxValue := option{360.0}
    YawDegrees<public>:float = 0.0
    # Fixed: vertical camera rotation (degrees. Negative looks down). Default -15
    @editable_number(float):
        ToolTip := CameraPitchToolTip
        Categories := array{CharacterCameraCategory}
        MinValue := option{-89.0}
        MaxValue := option{89.0}
    PitchDegrees<public>:float = -15.0
    # Horizontal field of view for the perspective projection (degrees). Default 90
    @editable_number(float):
        ToolTip := CameraFieldOfViewToolTip
        Categories := array{CharacterCameraCategory}
        MinValue := option{10.0}
        MaxValue := option{170.0}
    FieldOfViewDegrees<public>:float = 90.0
    # Length shown across the screen width in the orthographic projection (cm). Default 3000
    @editable_number(float):
        ToolTip := CameraOrthographicWidthToolTip
        Categories := array{CharacterCameraCategory}
        MinValue := option{100.0}
        MaxValue := option{100000.0}
    OrthographicWidthCm<public>:float = 3000.0
    # Priority over other cameras (higher wins). Default 10
    @editable_number(int):
        ToolTip := CameraPriorityToolTip
        Categories := array{CharacterCameraCategory}
        MinValue := option{0}
        MaxValue := option{1000}
    Priority<public>:int = 10
    # Change to and from other cameras (a fixed camera of a result screen, a cutscene) at once instead of blending.
    #   As of v43.00 the director blends between cameras for about two seconds by default: the view sweeps across the map. Perspective only. Default off
    @editable:
        ToolTip := CameraCutToOtherCamerasToolTip
        Categories := array{CharacterCameraCategory}
    CutToOtherCameras<public>:logic = false

    var<private> Lens:?character_perspective_camera_component = false

    # Shows a fixed view until the returned cancelable is canceled: the camera stands at View (world position and rotation, looking along its
    #   forward axis), with ViewFovDegrees when it is above 0 (perspective only). For a result screen, a cutscene shot, a look at something far away
    #   One view at a time (PushFollowView included): a new call replaces the view, and canceling an older one then does nothing
    #   Fails to show (returns a cancelable that does nothing) before the camera exists
    #   Prefer this to handing another camera to the director: as of v43.00 the director sometimes blended to it for about two seconds even when asked to cut
    PushFixedView<public>(View:transform, ?ViewFovDegrees:float = 0.0):cancelable =
        Modifiers := array:
            fort_set_translation_camera_modifier{Translation := View.Translation}
            fort_set_rotation_camera_modifier{Rotation := View.Rotation}
        ShowView(ViewFovDegrees, Modifiers)

    # Like PushFixedView, but the camera keeps following the body: it looks in the fixed direction Rotation (world) from DistanceCm behind the orbit center
    PushFollowView<public>(Rotation:rotation, DistanceCm:float, ?ViewFovDegrees:float = 0.0):cancelable =
        Center := if (Pivot := PivotEntity?) then Pivot else Entity
        Modifiers := array:
            fort_attach_to_entity_camera_modifier{TargetEntity := Center, ShouldFollowTranslation := true, ShouldFollowOrientation := false}
            fort_set_rotation_camera_modifier{Rotation := Rotation}
            fort_offset_camera_modifier{TranslationOffset := vector3{Forward := -DistanceCm}, OffsetSpace := fort_camera_offset_space.CameraSpace}
        ShowView(ViewFovDegrees, Modifiers)

    # Stacks the view's modifiers after the rig's, so that they have the last word, in place of those of the view before
    ShowView<private>(ViewFovDegrees:float, Modifiers:[]camera_modifier):cancelable =
        ReleaseView(ViewId)
        set ViewId += 1
        if (Body := CameraBody?):
            Stack := Body.CameraModifiers
            set ViewHandles = for (Each : Modifiers):
                Stack.AddModifier(Each)
            if (ViewFovDegrees > 0.0):
                SetFieldOfView(ViewFovDegrees)
        character_camera_view_hold{Camera := Self, Id := ViewId}

    # Called from the hold's Cancel (only the newest hold ends the view)
    ReleaseView<internal>(Id:int)<transacts>:void =
        if (Id = ViewId):
            for (Each : ViewHandles):
                Each.Cancel()
            set ViewHandles = array{}
            SetFieldOfView(FieldOfViewDegrees)

    SetFieldOfView<private>(Degrees:float)<transacts>:void =
        if (Made := Lens?):
            set Made.FieldOfView = Degrees * PiFloat / 180.0

    # The modifiers of the view shown now, and its number
    var<private> ViewHandles:[]cancelable = array{}
    var<private> ViewId:int = 0

    # Radius of the camera collision's probe (cm). As of UEFN v43.00 the engine's default size pulled the camera to the orbit center while the body stood on the ground
    WallProbeRadiusCm<private>:float = 10.0

    var<private> CameraEntity:?entity = false
    var<private> PivotEntity:?entity = false
    var<private> CameraBody:?camera_component = false
    var<private> Owner:?player = false
    # What to cancel to take the camera off the owner's director
    var<private> Handle:?cancelable = false
    Rounds<private>:round_watcher = round_watcher{}
    # The longest wait for the owner's director and Fortnite character at the start of a round (seconds)
    OwnerWaitSeconds<private>:float = 5.0
    # The Orbit rig's modifiers on the camera, in the order they were stacked
    var<private> OrbitHandles:[]cancelable = array{}

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        if (Motor := Entity.FindCharacterMotorAbove[], Found := Motor.FindOwner[]):
            set Owner = option{Found}
        else:
            Print("[character_camera_component] no owning custom character found (place it inside a loadout, on the same entity as character_motor_component)")

    # The camera is made anew for every round, once the round has started. The custom character can be there before that (it comes when the player joins),
    #   while the owner's own character and camera director are still being set up. Without a round manager (tests), at once
    OnSimulate<override>()<suspends>:void =
        HasRounds := Rounds.Start(Entity, ShowCamera, RemoveCamera)
        if (not HasRounds?):
            ShowCamera()

    ShowCamera<private>()<suspends>:void =
        RemoveCamera()
        if (Found := Owner?):
            AwaitOwnerReady(Found)
            Body := CreateCamera()
            # Add it and stack the modifiers one frame after its entity has entered the scene (UEFN v43.00: an Orbit stacked before that had no effect and stayed first person)
            Sleep(0.0)
            if (Added := Found.AddCameraToDirector[Body, Priority]):
                set Handle = option{Added}
                StackRig(Body, Found)
            else:
                Print("[character_camera_component] the owner's camera_director_component was not found or the camera could not be added")

    AwaitOwnerReady<private>(Found:player)<suspends>:void =
        Deadline := GetSimulationElapsedTime() + OwnerWaitSeconds
        loop:
            if (Found.FindCameraDirector[], Found.GetFortCharacter[].GetEntity[]):
                break
            if (GetSimulationElapsedTime() >= Deadline):
                break
            Sleep(0.1)

    # Takes the camera off the director and removes it. Does nothing if there is none
    RemoveCamera<private>():void =
        ReleaseView(ViewId)
        for (Current : OrbitHandles):
            Current.Cancel()
        set OrbitHandles = array{}
        if (Current := Handle?):
            Current.Cancel()
        set Handle = false
        if (Current := CameraEntity?):
            Current.RemoveFromParent()
        set CameraEntity = false
        if (Current := PivotEntity?):
            Current.RemoveFromParent()
        set PivotEntity = false
        set CameraBody = false
        set Lens = false

    # The camera entity created (fails if none). For diagnostics (reading the camera position / rotation)
    FindCameraEntity<public>()<decides><transacts>:entity = CameraEntity?

    # Whether the Orbit modifier could be stacked. For diagnostics
    HasOrbit<public>()<decides><transacts>:void = OrbitHandles.Length > 0

    OnEndSimulation<override>():void =
        Rounds.Stop()
        RemoveCamera()
        (super:)OnEndSimulation()

    CreateCamera<private>():camera_component =
        Camera := entity{}
        if (Rig = character_camera_rig.Fixed):
            Camera.SetLocalTransform(transform{Translation := OffsetCm, Rotation := MakeRotationFromYawPitchRollDegrees(YawDegrees, PitchDegrees, 0.0), Scale := vector3{Forward := 1.0, Left := 1.0, Up := 1.0}})
        Body := MakeCamera(Camera)
        Camera.AddComponents(array{Body})
        Entity.AddEntities(array{Camera})
        set CameraEntity = option{Camera}
        set CameraBody = option{Body}
        if (Rig = character_camera_rig.Orbit):
            # The orbit center is not the feet but a child entity OrbitHeightCm above the feet.
            #   With the feet (body root) as center, the root sinks slightly into the floor while grounded, the camera collision starts inside the floor and the camera got pulled back to the feet (third person only while jumping, first person on landing. UEFN v43.00)
            Pivot := entity{}
            Pivot.SetLocalTransform(transform{Translation := vector3{Up := OrbitHeightCm}, Rotation := IdentityRotation(), Scale := vector3{Forward := 1.0, Left := 1.0, Up := 1.0}})
            Entity.AddEntities(array{Pivot})
            set PivotEntity = option{Pivot}
        Body

    # Stacks the Orbit rig on the camera's own CameraModifiers (Main layer): attach, the arm, and the engine's camera collision
    StackRig<private>(Body:camera_component, Found:player):void =
        if (Rig = character_camera_rig.Orbit, Pivot := PivotEntity?):
            Attach := fort_attach_to_entity_camera_modifier:
                TargetEntity := Pivot
                ShouldFollowTranslation := true
                ShouldFollowOrientation := false
            # The length is set at once: with the default interpolation the camera trails behind a moving body
            Orbit := fort_boom_arm_camera_modifier:
                BoomOffset := vector3{Forward := -OrbitDistanceCm}
                BoomLengthInterpolationSettings := fort_pop_value_camera_value_interpolation_settings{}
            Stack := Body.CameraModifiers
            set OrbitHandles = array{Stack.AddModifier(Attach), Stack.AddModifier(Orbit)}
            if (OrbitAvoidWalls?):
                Push := fort_collision_push_camera_modifier:
                    IgnoreEntitiesAndDescendants := PassThrough(Found)
                    CollisionSphereRadius := WallProbeRadiusCm
                set OrbitHandles += array{Stack.AddModifier(Push)}

    # What the camera collision passes through: this character and its owner's Fortnite character
    PassThrough<private>(Found:player)<transacts>:[]entity =
        if (Viewer := Found.GetFortCharacter[].GetEntity[]) then array{Entity, Viewer} else array{Entity}

    MakeCamera<private>(Camera:entity):camera_component =
        case (Projection):
            character_camera_projection.Orthographic =>
                Ortho := orthographic_camera_component{Entity := Camera}
                set Ortho.OrthographicProjectionWidth = OrthographicWidthCm
                Ortho
            character_camera_projection.Perspective =>
                Perspective := character_perspective_camera_component{Entity := Camera, Cut := CutToOtherCameras}
                set Lens = option{Perspective}
                set Perspective.FieldOfView = FieldOfViewDegrees * PiFloat / 180.0
                Perspective

# The character's perspective camera. With Cut it asks the director for an instant change to and from other cameras
#   (the enter / exit transitions; failing them leaves the engine's default blend)
character_perspective_camera_component<public> := class<final_super>(perspective_camera_component):

    var Cut<public>:logic = false

    GetEnterTransition<override>(SourceCamera:camera_component)<transacts><decides>:camera_transition =
        Cut?
        camera_transition{Blend := camera_mode_blend_pop{}, Duration := 0.02}

    GetExitTransition<override>(DestinationCamera:camera_component)<transacts><decides>:camera_transition =
        Cut?
        camera_transition{Blend := camera_mode_blend_pop{}, Duration := 0.02}

# The cancelable returned by character_camera_component's PushFixedView and PushFollowView
character_camera_view_hold<internal> := class(cancelable):
    Camera:character_camera_component
    Id:int
    var Canceled:logic = false

    Cancel<override>()<transacts>:void =
        if (not Canceled?):
            set Canceled = true
            Camera.ReleaseView(Id)
