using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { /Fortnite.com/SceneGraphCameras }
using { /Fortnite.com/Characters }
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

# Role: makes the owner's view a camera showing the custom character. Creates a camera entity as a child of this entity and adds it to the owner's camera_director_component with Priority. Removes and destroys it when stopped
#   Rig = Orbit (default): the owner can orbit around the character with the view input (OrbitDistanceCm, OrbitHeightCm, OrbitCollision). Three modifiers are stacked: attach to the orbit center, a boom arm turned by the view input, and with OrbitCollision a push out of walls. The walking direction follows the view with character_walk_component's Space = View
#   Rig = Fixed: the camera follows as a child of this entity at the position / rotation given by OffsetCm, YawDegrees, PitchDegrees (not moved from Verse every frame). Placed on the same entity as character_face_movement_component, it turns along
# Placement: in the editor, attach to the custom character's entity (the same entity as character_motor_component)
# Requirements / notes: uses the @experimental camera API (camera_component, camera_director_component). The island cannot be published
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
    # Orbit: pull the camera closer so it does not clip into walls. Default off
    #   As of UEFN v43.00: with the engine's default probe size the camera was pulled to the orbit center while the body stood on the ground
    #   (first person; third person only while jumping). With a small probe (OrbitCollisionRadiusCm = 10) it stays in third person and comes in
    #   for walls. It has no minimum distance (in a tight spot the body fills the screen), and it also came in for a zone volume whose mesh has
    #   no collision. Use OrbitAvoidWalls below when those matter
    @editable:
        ToolTip := CameraOrbitCollisionToolTip
        Categories := array{CharacterCameraCategory}
    OrbitCollision<public>:logic = false
    # Orbit with OrbitCollision: radius of the engine's probe sphere (cm). 0 leaves the engine's default
    @editable:
        ToolTip := CameraOrbitCollisionRadiusToolTip
        Categories := array{CharacterCameraCategory}
    OrbitCollisionRadiusCm<public>:float = 0.0
    # Orbit: keep the camera in front of walls and floors, done here in Verse (instead of the engine's collision above: only meshes with collision count, and there is a minimum distance).
    #   Every frame a small sphere is swept from the orbit center toward where the camera wants to be; if something solid is in the way the camera
    #   comes in to just before it (never closer than OrbitMinDistanceCm) and eases back out when the way is clear. Default off
    @editable:
        ToolTip := CameraOrbitAvoidWallsToolTip
        Categories := array{CharacterCameraCategory}
    OrbitAvoidWalls<public>:logic = false
    # Orbit with OrbitAvoidWalls: the closest the camera comes to the orbit center (cm). Default 120
    @editable:
        ToolTip := CameraOrbitMinDistanceToolTip
        Categories := array{CharacterCameraCategory}
    OrbitMinDistanceCm<public>:float = 120.0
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
    # How many PushOtherCameraView holds are in effect
    var<private> OtherViews:int = 0

    # Tells the camera that another camera is taking the view (a fixed camera of a result screen, a cutscene) until the returned cancelable
    #   is canceled. Meanwhile this camera cuts to / from the other one instead of blending (whatever CutToOtherCameras says) and
    #   OrbitAvoidWalls rests with the orbit distance back at OrbitDistanceCm (writing it while another camera has the view makes the view
    #   jump). Take the hold just before adding the other camera to the director, cancel it after removing it. Holds stack
    PushOtherCameraView<public>():cancelable =
        set OtherViews += 1
        if (Made := Lens?):
            set Made.Cut = true
        if (Orbit := OrbitModifier?, OrbitNowCm <> OrbitDistanceCm):
            set OrbitNowCm = OrbitDistanceCm
            set Orbit.BoomOffset = BoomOffsetAt(OrbitDistanceCm)
        character_camera_view_hold{Camera := Self}

    # Called from the hold's Cancel
    ReleaseOtherCameraView<internal>()<transacts>:void =
        set OtherViews = Max(OtherViews - 1, 0)
        if (OtherViews = 0, Made := Lens?):
            set Made.Cut = CutToOtherCameras

    # Shows a fixed view through this camera until the returned cancelable is canceled: the camera renders from View (world position and
    #   rotation, looking along its forward axis) whatever the rig says, and with ViewFovDegrees when it is above 0 (perspective only).
    #   For a result screen, a cutscene shot, a look at something far away. Unlike handing another camera to the director this takes
    #   effect on the very next frame: as of v43.00 the director sometimes blended to a newly added camera for about two seconds even
    #   when asked to cut, so a view that must be there at a known moment is better shown this way.
    #   OrbitAvoidWalls rests meanwhile. One override at a time: a new call replaces the view; canceling any hold of an older call does nothing.
    #   Fails to show (returns a cancelable that does nothing) before the camera exists
    PushViewOverride<public>(View:transform, ?ViewFovDegrees:float = 0.0):cancelable =
        set ViewOverrideId += 1
        if (Body := CameraBody?):
            if (not ViewOverrideHandle?):
                Stack := Body.CameraModifiers
                set ViewOverrideHandle = option{Stack.AddModifier(ViewOverride)}
            set ViewOverride.Location = View.Translation
            set ViewOverride.Rotation = View.Rotation
            set ViewOverride.Active = true
            if (not ViewOverrideHeld?):
                set ViewOverrideHeld = true
                set OtherViews += 1
            if (ViewFovDegrees > 0.0, Made := Lens?):
                if (not SavedFieldOfView?):
                    set SavedFieldOfView = option{Made.FieldOfView}
                set Made.FieldOfView = ViewFovDegrees * PiFloat / 180.0
        character_camera_override_hold{Camera := Self, Id := ViewOverrideId}

    # Called from the hold's Cancel (only the newest hold ends the override)
    ReleaseViewOverride<internal>(Id:int)<transacts>:void =
        if (Id = ViewOverrideId, ViewOverrideHeld?):
            set ViewOverride.Active = false
            set ViewOverrideHeld = false
            set OtherViews = Max(OtherViews - 1, 0)
            if (Made := Lens?, Old := SavedFieldOfView?):
                set Made.FieldOfView = Old
            set SavedFieldOfView = false

    ViewOverride<private>:character_view_override_modifier = character_view_override_modifier{}
    var<private> ViewOverrideHandle:?cancelable = false
    var<private> ViewOverrideHeld:logic = false
    var<private> ViewOverrideId:int = 0
    var<private> SavedFieldOfView:?float = false

    var<private> CameraEntity:?entity = false
    var<private> PivotEntity:?entity = false
    var<private> CameraBody:?camera_component = false
    var<private> Owner:?player = false
    var<private> Handle:?cancelable = false
    # The Orbit rig's modifiers on the camera, in the order they were stacked
    var<private> OrbitHandles:[]cancelable = array{}

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        if (Motor := Entity.FindCharacterMotorAbove[], Found := Motor.FindOwner[]):
            set Owner = option{Found}
            CreateCamera()
        else:
            Print("[character_camera_component] no owning custom character found (place it inside a loadout, on the same entity as character_motor_component)")

    # Stack the modifier and add to the owner's director after the camera entity has entered the scene (one frame later).
    #   An Orbit stacked on a camera_component before it entered the scene had no effect and stayed first person from the body's position (UEFN v43.00)
    OnSimulate<override>()<suspends>:void =
        Sleep(0.0)
        if (Body := CameraBody?, Found := Owner?):
            Activate(Body, Found)

    # The camera entity created (fails if none). For diagnostics (reading the camera position / rotation)
    FindCameraEntity<public>()<decides><transacts>:entity = CameraEntity?

    # Whether the Orbit modifier could be stacked. For diagnostics
    HasOrbit<public>()<decides><transacts>:void = OrbitHandles.Length > 0

    # OrbitAvoidWalls: the boom arm whose length is adjusted, and the length it has now
    var<private> OrbitModifier:?fort_boom_arm_camera_modifier = false
    var<private> OrbitNowCm:float = 0.0

    # The boom arm's offset that puts the camera Cm behind the orbit center
    BoomOffsetAt<private>(Cm:float)<computes>:vector3 =
        vector3{Forward := -Cm}

    # OrbitAvoidWalls: shortens the orbit distance while something solid is between the orbit center and the camera (called every frame)
    AvoidWalls<private>(DeltaTime:float):void =
        if (OtherViews > 0):
            return
        if (Orbit := OrbitModifier?, Pivot := PivotEntity?, Watcher := Entity.FindOwningPlayer[], Viewer := Watcher.GetFortCharacter[]):
            Center := Pivot.GetGlobalTransform().Translation
            Back := Viewer.GetViewDirection() * -1.0
            var Free:float = OrbitDistanceCm
            for (Hit : Entity.FindSweepHits(Back * OrbitDistanceCm, MakeTranslationTransform(Center), collision_sphere{Radius := 14.0}), Hit.SourceHitDistance < Free, Hit.SourceHitDistance > 20.0, IsWall[Hit.TargetComponent, Viewer]):
                set Free = Hit.SourceHitDistance
            Wanted := Clamp(Free - 12.0, Min(OrbitMinDistanceCm, OrbitDistanceCm), OrbitDistanceCm)
            # Come in at once (never show the inside of a wall), go back out gently
            Next := if (Wanted < OrbitNowCm) then Wanted else Min(Wanted, OrbitNowCm + 900.0 * DeltaTime)
            if (Abs(Next - OrbitNowCm) > 0.5):
                set OrbitNowCm = Next
                set Orbit.BoomOffset = BoomOffsetAt(Next)

    # Succeeds if Target is something the camera must stay in front of: a mesh with collision that is not part of this character or its owner
    IsWall<private>(Target:component, Viewer:fort_character)<decides><transacts>:void =
        Mesh := mesh_component[Target]
        Mesh.Collidable?
        not IsOwn[Target.Entity, Viewer]

    IsOwn<private>(Other:entity, Viewer:fort_character)<decides><transacts>:void =
        Other = Entity or Other.FindCharacterMotorAbove[].Entity = Entity or Viewer.GetEntity[] = Other

    OnEndSimulation<override>():void =
        set OrbitModifier = false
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
        (super:)OnEndSimulation()

    CreateCamera<private>():void =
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

    Activate<private>(Body:camera_component, Found:player):void =
        if (Added := Found.AddCameraToDirector[Body, Priority]):
            set Handle = option{Added}
            if (Rig = character_camera_rig.Orbit, Pivot := PivotEntity?):
                Attach := fort_attach_to_entity_camera_modifier:
                    TargetEntity := Pivot
                    ShouldFollowTranslation := true
                    ShouldFollowOrientation := false
                # The length is set at once: with the default interpolation the camera trails behind a moving body, and AvoidWalls eases by itself
                Orbit := fort_boom_arm_camera_modifier:
                    BoomOffset := BoomOffsetAt(OrbitDistanceCm)
                    BoomLengthInterpolationSettings := fort_pop_value_camera_value_interpolation_settings{}
                # Stack on the camera's own CameraModifiers (Main layer). Stack after the camera entity has entered the scene (stacked before, it had no effect: UEFN v43.00)
                Stack := Body.CameraModifiers
                set OrbitHandles = array{Stack.AddModifier(Attach), Stack.AddModifier(Orbit)}
                if (OrbitCollision?):
                    Push := fort_collision_push_camera_modifier{IgnoreEntitiesAndDescendants := array{Entity}}
                    if (OrbitCollisionRadiusCm > 0.0):
                        set Push.CollisionSphereRadius = OrbitCollisionRadiusCm
                    set OrbitHandles += array{Stack.AddModifier(Push)}
                set OrbitModifier = option{Orbit}
                set OrbitNowCm = OrbitDistanceCm
                if (OrbitAvoidWalls?):
                    spawn{AvoidWallsLoop()}
        else:
            Print("[character_camera_component] the owner's camera_director_component was not found or the camera could not be added")

    AvoidWallsLoop<private>()<suspends>:void =
        var Before:float = GetSimulationElapsedTime()
        loop:
            Sleep(0.0)
            if (not OrbitModifier?):
                break
            Now := GetSimulationElapsedTime()
            AvoidWalls(Max(Now - Before, 0.001))
            set Before = Now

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

# The cancelable returned by character_camera_component.PushOtherCameraView
character_camera_view_hold<internal> := class(cancelable):
    Camera:character_camera_component
    var Canceled:logic = false

    Cancel<override>()<transacts>:void =
        if (not Canceled?):
            set Canceled = true
            Camera.ReleaseOtherCameraView()

# The modifier behind PushViewOverride: while Active it replaces where the camera renders from (everything else of the state is kept)
character_view_override_modifier<internal> := class(camera_modifier):
    var Active:logic = false
    var Location:vector3 = vector3{}
    var Rotation:rotation = IdentityRotation()

    Evaluate<override>(InValue:camera_state)<reads>:camera_state =
        if (Active?):
            camera_state{RenderLocation := Location, RenderRotation := Rotation, CloneCameraState<constructor>(InValue)}
        else:
            InValue

# The cancelable returned by character_camera_component.PushViewOverride
character_camera_override_hold<internal> := class(cancelable):
    Camera:character_camera_component
    Id:int
    var Canceled:logic = false

    Cancel<override>()<transacts>:void =
        if (not Canceled?):
            set Canceled = true
            Camera.ReleaseViewOverride(Id)
