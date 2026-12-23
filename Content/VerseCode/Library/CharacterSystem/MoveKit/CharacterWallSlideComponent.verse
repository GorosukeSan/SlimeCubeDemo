using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { SceneGraphSystem }
using { CharacterSystem }
using { CharacterSystem.CellKit }
using { CharacterSystem.TooltipKit }

# When a body may slide slowly down a wall
character_wall_slide_condition<public> := enum:
    # Whenever it pushes into a wall in the air
    Always
    # Only while a wall kick is available (the action cells can use WallKick), so the slide reads as "holding on, ready to kick"
    WallKickAvailable
    # Only while the body may cling (it holds the cling ability)
    ClingGranted
    # While either a wall kick is available or the body may cling
    WallKickOrCling

# Role: wall slide. While the custom character is in the air, falling, and pushing into a wall, it falls more slowly,
#   as if holding on to the wall: gravity is scaled by SlideGravityScale and the fall speed is capped at MaxSlideSpeedCmPerSecond.
#   Releasing the input (or leaving the wall) drops it normally again after ContactGraceSeconds. Does nothing while the body clings
#   (the cling component then owns the movement) or is on the ground.
# Placement: the custom character's entity (same entity as character_motor_component)
# When: every frame from start until it stops (the body's PreMoveEvent)
# Events: SlidingChangedEvent (true when the slide starts, false when it ends), for looks and sound
# Requires: character_motor_component on the same entity. For WallKickAvailable, character_action_cell_component on the same entity
# Notes: "pushing into a wall" is taken from the body's HitWall action (reported while its horizontal motion is blocked), so a ceiling
#   bumped from below also counts for a moment; it only matters while falling
character_wall_slide_component<public> := class<final_super>(component):

    # When the slide is allowed. Default WallKickOrCling
    @editable:
        ToolTip := WallSlideConditionToolTip
        Categories := array{CharacterWallSlideCategory}
    Condition<public>:character_wall_slide_condition = character_wall_slide_condition.WallKickOrCling
    # Gravity multiplier while sliding (smaller falls more gently). Default 0.3
    @editable_number(float):
        ToolTip := WallSlideGravityToolTip
        Categories := array{CharacterWallSlideCategory}
        MinValue := option{0.0}
        MaxValue := option{1.0}
    SlideGravityScale<public>:float = 0.3
    # Fastest fall while sliding (cm/s). A body that reaches the wall falling faster is slowed to this. Default 280
    @editable_number(float):
        ToolTip := WallSlideMaxSpeedToolTip
        Categories := array{CharacterWallSlideCategory}
        MinValue := option{0.0}
        MaxValue := option{4000.0}
    MaxSlideSpeedCmPerSecond<public>:float = 280.0
    # Seconds the slide continues after the last push into the wall. Default 0.12
    @editable_number(float):
        ToolTip := WallSlideGraceToolTip
        Categories := array{CharacterWallSlideCategory}
        MinValue := option{0.0}
        MaxValue := option{2.0}
    ContactGraceSeconds<public>:float = 0.12

    SlidingChangedEventInternal<private><final>:event(logic) = event(logic){}

    # Fires with true when the slide starts and false when it ends (Await / Subscribe; cannot be signaled from outside)
    SlidingChangedEvent<public><final>:listenable(logic) = MakeProxyListenable(SlidingChangedEventInternal)

    var<private> Motor:?character_motor_component = false
    var<private> ActionSubscription:?cancelable = false
    var<private> MoveSubscription:?cancelable = false
    # Simulation time of the last push into a wall (a large negative number until the first one)
    var<private> LastWallSeconds:float = -1000.0
    var<private> Sliding:logic = false

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        if (Found := Entity.FindCharacterMotorAbove[]):
            set Motor = option{Found}
            set ActionSubscription = option{Found.ActionEvent.Subscribe(OnAction)}
            set MoveSubscription = option{Found.PreMoveEvent.Subscribe(OnPreMove)}
        else:
            Print("[character_wall_slide_component] character_motor_component not found (place it on the same entity or an ancestor)")

    OnEndSimulation<override>():void =
        ActionSubscription.CancelIfSet()
        MoveSubscription.CancelIfSet()
        set ActionSubscription = false
        set MoveSubscription = false
        set Motor = false
        set Sliding = false
        (super:)OnEndSimulation()

    # Succeeds while the body is sliding down a wall
    IsSliding<public>()<decides><transacts>:void =
        Sliding?

    OnAction<private>(Action:character_action):void =
        if (Action = character_action.HitWall):
            set LastWallSeconds = GetSimulationElapsedTime()

    OnPreMove<private>(DeltaTime:float):void =
        if (Found := Motor?):
            Now:logic = if (ShouldSlide[Found]) then true else false
            if (Now?):
                Found.ScaleGravityThisFrame(SlideGravityScale)
                Velocity := Found.GetBodyVelocity()
                if (Velocity.Up < -MaxSlideSpeedCmPerSecond):
                    Found.SetBodyVelocity(vector3{Forward := Velocity.Forward, Left := Velocity.Left, Up := -MaxSlideSpeedCmPerSecond})
            if (Now <> Sliding):
                set Sliding = Now
                SlidingChangedEventInternal.Signal(Now)

    ShouldSlide<private>(Found:character_motor_component)<decides><transacts>:void =
        not Found.IsGrounded[]
        not Found.IsClinging[]
        Found.GetBodyVelocity().Up < 0.0
        GetSimulationElapsedTime() - LastWallSeconds <= ContactGraceSeconds
        IsAllowed[Found]

    IsAllowed<private>(Found:character_motor_component)<decides><transacts>:void =
        case (Condition):
            character_wall_slide_condition.Always => true?
            character_wall_slide_condition.WallKickAvailable => CanWallKick[]
            character_wall_slide_condition.ClingGranted => Found.IsClingGranted[]
            character_wall_slide_condition.WallKickOrCling => CanWallKick[] or Found.IsClingGranted[]

    CanWallKick<private>()<decides><transacts>:void =
        Cells := Entity.GetComponent[character_action_cell_component]
        Cells.CanUse[character_cell_action.WallKick]
