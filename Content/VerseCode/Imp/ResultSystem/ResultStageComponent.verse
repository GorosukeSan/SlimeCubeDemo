using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { Library.PlayerSystem }
using { Library.SceneGraphSystem }
using { Library.WidgetSystem }
using { Library.WidgetSystem.HudKit }
using { CoreSystem }
using { ResultSystem.TooltipKit }

# What it does: the result stage. Holds the stand position of the player who cleared (stage right), the position of the camera on the stage, and the time display (screen left; result_time_hud_component)
#   BeginResult shows the time to that person and sends result_started_event to the components on the same entity (result_camera_component in CameraExperimentalKit switches the camera). EndResult hides it and sends result_ended_event
#   Positions and rotations are offsets from this entity's position and rotation. By default the camera looks forward (+Forward) from 800 cm behind the stage, and the stand position is on screen right (-Left), facing the camera
#   If the same entity has a result_show_component (the result set: backdrop x display cube motion), its Begin is called directly when viewers go 0 -> 1 and its End when the last viewer finishes
#     With a display cube, the real body is placed behind the camera (HiddenOffsetCm; GetBodyPosition) instead of at the stand position, and the screen reveals around the display cube (GetFocusPosition)
# Placement: a top-level entity (no parent; named Result), on the floor. Put result_camera_component (CameraExperimentalKit) on the same entity
#   (The clear transition is the UI's ui_screen_transition_component; the reveal center is derived from the stand position and the camera position / field of view)
#   The time display (result_time_hud_component) is reused if the same entity has one, otherwise created at start (Audience = Chosen, positioned at TimeXRatio / TimeYRatio)
# When: the game flow calls BeginResult while the clear effect covers the screen, and EndResult when the result time is over
# Events: result_started_event / result_ended_event (SendDown from this entity)
# Tags: result_stage_tag on this entity (the game flow finds it by this tag)
# Requires / notes: players who clear at the same time see the same stage (each has their own camera and time; the set stays the one the first viewer got; without a display cube they overlap at the same stand position)
result_stage_component<public> := class<final_super>(component):

    # Stand position of the player who cleared (offset from this entity in cm, in this entity's frame). Default Left -200 (right as seen from the camera)
    @editable:
        ToolTip := StageStandOffsetToolTip
        Categories := array{ResultCategory}
    StandOffsetCm<public>:vector3 = vector3{Left := -200.0}
    # Yaw of the standing player (degrees, added to this entity's rotation). Default 180 (facing the camera)
    @editable_number(float):
        ToolTip := StageStandYawToolTip
        Categories := array{ResultCategory}
        MinValue := option{-360.0}
        MaxValue := option{360.0}
    StandYawDegrees<public>:float = 180.0
    # Camera position (offset from this entity in cm, in this entity's frame). Default 800 back, 150 up
    @editable:
        ToolTip := StageCameraOffsetToolTip
        Categories := array{ResultCategory}
    CameraOffsetCm<public>:vector3 = vector3{Forward := -800.0, Up := 150.0}
    # Camera yaw (degrees, added to this entity's rotation). Default 0 (toward the stage)
    @editable_number(float):
        ToolTip := StageCameraYawToolTip
        Categories := array{ResultCategory}
        MinValue := option{-360.0}
        MaxValue := option{360.0}
    CameraYawDegrees<public>:float = 0.0
    # Camera pitch (degrees; negative looks down). Default -5
    @editable_number(float):
        ToolTip := StageCameraPitchToolTip
        Categories := array{ResultCategory}
        MinValue := option{-89.0}
        MaxValue := option{89.0}
    CameraPitchDegrees<public>:float = -5.0
    # Camera horizontal field of view (degrees). Default 60
    @editable_number(float):
        ToolTip := StageCameraFovToolTip
        Categories := array{ResultCategory}
        MinValue := option{10.0}
        MaxValue := option{170.0}
    CameraFieldOfViewDegrees<public>:float = 60.0
    # Where the real body is kept during the result screen (offset from this entity in cm, in this entity's frame). Used only with a display cube (result_show_component). Default behind the camera (Forward -1600)
    @editable:
        ToolTip := StageHiddenOffsetToolTip
        Categories := array{ResultCategory}
    HiddenOffsetCm<public>:vector3 = vector3{Forward := -1600.0}
    # Time display position (horizontal screen ratio 0.0-1.0). Used only when the time display is created at start. Default 0.3 (left)
    @editable_number(float):
        ToolTip := StageTimeXToolTip
        Categories := array{ResultCategory}
        MinValue := option{0.0}
        MaxValue := option{1.0}
    TimeXRatio<public>:float = 0.3
    # Time display position (vertical screen ratio 0.0-1.0). Default 0.45
    @editable_number(float):
        ToolTip := StageTimeYToolTip
        Categories := array{ResultCategory}
        MinValue := option{0.0}
        MaxValue := option{1.0}
    TimeYRatio<public>:float = 0.45

    RoleTags<private>:core_entity_tags = core_entity_tags{}
    var<private> Hud:?result_time_hud_component = false
    var<private> RecordSubscription:?cancelable = false
    var<private> Viewers:[]agent = array{}

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        RoleTags.Add(Entity, result_stage_tag{})
        # Time display (count-up, new-record label, best). Called directly only, so it can be added at runtime (no scene events)
        TimeHud := if (Found := Entity.GetComponent[result_time_hud_component]):
            Found
        else:
            Made := result_time_hud_component{Entity := Entity, PositionXRatio := TimeXRatio, PositionYRatio := TimeYRatio}
            Entity.AddComponents(array{Made})
            Made
        set Hud = option{TimeHud}
        set RecordSubscription = option{TimeHud.NewRecordEvent.Subscribe(OnNewRecord)}

    OnEndSimulation<override>():void =
        for (Agent : Viewers):
            Entity.SendDown(result_ended_event{Stage := Self, Agent := Agent})
        set Viewers = array{}
        if (Show := FindShow[]):
            Show.End()
        RoleTags.RemoveAll()
        (super:)OnEndSimulation()

    # Stand position of the player who cleared (feet; world, cm)
    GetStandPosition<public>()<transacts>:vector3 =
        Transform := Entity.GetGlobalTransform()
        Transform.Translation + StandOffsetCm * Transform.Rotation

    # Yaw of the standing player (degrees)
    GetStandYawDegrees<public>()<transacts>:float =
        Entity.GetGlobalTransform().Rotation.GetYawPitchRollDegrees()(0) + StandYawDegrees

    # Where the real body is kept during the result screen (feet; world, cm). Behind the camera (HiddenOffsetCm) with a display cube, otherwise the stand position
    GetBodyPosition<public>()<transacts>:vector3 =
        if (Show := FindShow[], Show.HasCube[]):
            Transform := Entity.GetGlobalTransform()
            Transform.Translation + HiddenOffsetCm * Transform.Rotation
        else:
            GetStandPosition()

    # Center for the screen reveal (world, cm). The middle of the display cube's core while it is shown, otherwise ResultFocusUpCm above the stand position
    GetFocusPosition<public>()<transacts>:vector3 =
        if (Show := FindShow[], Offset := Show.GetCubeOffset[]):
            Transform := Entity.GetGlobalTransform()
            Transform.Translation + (StandOffsetCm + Offset) * Transform.Rotation
        else:
            GetStandPosition() + vector3{Up := ResultFocusUpCm()}

    # Position and rotation of the camera on the stage (world). A backdrop can have a height and pitch of its own (ResultCameraOf)
    GetCameraTransform<public>()<transacts>:transform =
        Transform := Entity.GetGlobalTransform()
        Own := if (Show := FindShow[], Found := ResultCameraOf[Show.GetCurrent()(0)]) then Found else (CameraOffsetCm.Up, CameraPitchDegrees)
        Local := MakeRotationFromYawPitchRollDegrees(CameraYawDegrees, Own(1), 0.0)
        Offset := vector3{Forward := CameraOffsetCm.Forward, Left := CameraOffsetCm.Left, Up := Own(0)}
        transform{Translation := Transform.Translation + Offset * Transform.Rotation, Rotation := Local * Transform.Rotation, Scale := vector3{Forward := 1.0, Left := 1.0, Up := 1.0}}

    # Start showing the result screen to Agent (shows the time and sends result_started_event)
    #   The time counts up; if IsNewBest the new-record label appears (the display cube flashes yellow briefly), otherwise a small best time is shown when Best is set
    BeginResult<public>(Agent:agent, Seconds:float, IsNewBest:logic, Best:?float):void =
        if (Found := Hud?):
            Found.ShowResultFor(Agent, Seconds, IsNewBest, Best)
        if (not Viewers.Find[Agent]):
            set Viewers += array{Agent}
        # Start showing the set (if already showing, keep that set)
        if (Show := FindShow[]):
            Show.Begin()
        Entity.SendDown(result_started_event{Stage := Self, Agent := Agent, Seconds := Seconds})

    # Brings the stage next to Spot (a world position near where its future viewers are, e.g. the start of the map they are playing):
    #   ResultStageNearLeftCm to its left, at the height the stage was placed at. Call it well before the result (when a run starts).
    #   Why: what is far from a player's view is not shown to them, and after the view jumps to a far-away stage it took up to a
    #   second or two to appear (v43.00) - the result opened on an empty sky. A stage that is already near is there at once.
    #   Does nothing while someone is watching a result (with players in maps far apart, the stage stays near whoever moved it last)
    MoveNear<public>(Spot:vector3):void =
        if (Viewers.Length = 0):
            Current := Entity.GetGlobalTransform()
            Place := vector3{Forward := Spot.Forward, Left := Spot.Left + ResultStageNearLeftCm(), Up := Current.Translation.Up}
            Entity.SetGlobalTransform(transform{Translation := Place, Rotation := Current.Rotation, Scale := Current.Scale})
            if (Sky := Entity.FindResultSky[]):
                Sky.MoveSky(Place)

    # Gets the stage ready a moment before BeginResult (the set is picked and its parts are turned on; see result_show_component.Prepare)
    PrepareResult<public>():void =
        if (Show := FindShow[]):
            Show.Prepare()

    # End Agent's result screen (hides the time and sends result_ended_event). Does nothing if not showing
    EndResult<public>(Agent:agent):void =
        if (Viewers.Find[Agent]):
            set Viewers = for (Other : Viewers, Other <> Agent):
                Other
            if (Found := Hud?):
                Found.HideFor(Agent)
            Entity.SendDown(result_ended_event{Stage := Self, Agent := Agent})
            # Stop the set once the last viewer has finished
            if (Viewers.Length = 0, Show := FindShow[]):
                Show.End()

    # The new-record label appeared: flash the display cube yellow briefly
    OnNewRecord<private>(Agent:agent):void =
        if (Show := FindShow[]):
            Show.FlashColor(ResultRecordFlashColor())

    # Succeeds if the result screen is showing to Agent
    IsShowing<public>(Agent:agent)<decides><transacts>:void =
        Viewers.Find[Agent]

    # The result set on the same entity (result_show_component). Fails if there is none
    FindShow<public>()<decides><transacts>:result_show_component =
        Entity.GetComponent[result_show_component]
