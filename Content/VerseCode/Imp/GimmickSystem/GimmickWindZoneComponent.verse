using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/Simulation/Tags }
using { /Verse.org/SpatialMath }
using { Library.SceneGraphSystem }
using { Library.ActivationSystem }
using { Library.CharacterSystem }
using { Library.CharacterSystem.SurfaceKit }
using { GimmickSystem.TooltipKit }

# What it does: a wind zone (a box you can pass through) that pushes every custom character inside it.
#   While a body is inside, the zone adds AccelerationCmPerSecondSquared in Direction every frame, and the body's normal gravity is scaled by
#   NormalGravityScale (1 = unchanged, 0 = switched off, so an upward wind can carry the body). The body's own up does not change: jump still
#   goes up, the ground is still below, and walking speed limits how fast a sideways wind can carry the body. For a zone where "down" itself
#   turns, use gimmick_gravity_zone_component
# Placement: the zone's entity (same entity as a non-colliding mesh and character_surface_component, which gives the box). Written by the level editor's push (kind wind)
# When: from start until it stops, every frame for the bodies inside (applied in each body's PreMoveEvent)
# Events, stopping, requirements: see gimmick_zone_component (the shared part)
# Tags: adds the role tag gimmick_wind_zone_tag to this entity
gimmick_wind_zone_component<public> := class<final_super>(gimmick_zone_component):

    # Strength of the push (cm/s^2). The character's normal gravity is 1960. Default 1960
    @editable_number(float):
        ToolTip := WindZoneAccelerationToolTip
        Categories := array{GimmickCategory}
        MinValue := option{0.0}
        MaxValue := option{20000.0}
    AccelerationCmPerSecondSquared<public>:float = 1960.0
    # How much of the normal gravity stays inside the zone (0 = none, 1 = unchanged). Default 1
    @editable_number(float):
        ToolTip := WindZoneNormalScaleToolTip
        Categories := array{GimmickCategory}
        MinValue := option{0.0}
        MaxValue := option{4.0}
    NormalGravityScale<public>:float = 1.0

    # Speed away from the ground given to a standing body when the wind lifts it off (cm/s; above the body's ground stick speed, 200)
    WindLiftOffCmPerSecond<private>:float = 260.0

    var<private> Riders:[]gimmick_wind_rider = array{}

    MakeRoleTag<override>():tag = gimmick_wind_zone_tag{}
    GetZoneLabel<override>():string = "gimmick_wind_zone_component"

    # The push of the zone as a unit vector (world axes)
    GetPushDirection<public>()<transacts>:vector3 =
        GetDirection()

    # Applies the zone to one body for this frame (called from the body's PreMoveEvent through its rider)
    ApplyTo<internal>(Motor:character_motor_component, DeltaSeconds:float):void =
        if (not IsStopped[]):
            Motor.ScaleGravityThisFrame(NormalGravityScale)
            Push := GetPushDirection()
            # A body standing on the ground is held to it unless it leaves fast enough (the body's ground stick), so a steady push
            #   away from the ground never lifts it. When the wind beats gravity, kick it off the ground once; the wind carries it from there
            Away := DotProduct(Push, Motor.GetGroundNormal())
            if (Motor.IsGrounded[], Away > 0.3, AccelerationCmPerSecondSquared * Away > Motor.GravityCmPerSecondSquared * NormalGravityScale):
                Motor.AddVelocity(Motor.GetGroundNormal() * WindLiftOffCmPerSecond)
            Motor.AddVelocity(Push * (AccelerationCmPerSecondSquared * DeltaSeconds))

    OnBodyEntered<override>(Motor:character_motor_component):void =
        Rider := gimmick_wind_rider{Zone := Self, Motor := Motor}
        Rider.Start()
        set Riders += array{Rider}

    OnBodyLeft<override>(Motor:character_motor_component):void =
        for (Each : Riders, Each.Motor = Motor):
            Each.Stop()
        set Riders = for (Each : Riders, Each.Motor <> Motor) { Each }

    # Nothing to do: ApplyTo looks at IsStopped every frame
    OnStoppedChanged<override>(NowStopped:logic):void = {}

# One body inside one wind zone: holds the subscription to that body's PreMoveEvent (a class of its own because the
# handler must know which body it is for)
gimmick_wind_rider<internal> := class<unique>:
    Zone:gimmick_wind_zone_component
    Motor:character_motor_component
    var Subscription:?cancelable = false

    Start():void =
        set Subscription = option{Motor.PreMoveEvent.Subscribe(OnPreMove)}

    Stop():void =
        Subscription.CancelIfSet()
        set Subscription = false

    OnPreMove(DeltaSeconds:float):void =
        Zone.ApplyTo(Motor, DeltaSeconds)
