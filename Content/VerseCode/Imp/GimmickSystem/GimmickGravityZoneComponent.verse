using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/Simulation/Tags }
using { /Verse.org/SpatialMath }
using { Library.SceneGraphSystem }
using { Library.ActivationSystem }
using { Library.CharacterSystem }
using { Library.CharacterSystem.SurfaceKit }
using { GimmickSystem.TooltipKit }

# What it does: a gravity zone (a box you can pass through) in which "down" itself points in Direction for every custom character inside.
#   While a body is inside, its whole movement turns with the pull (the body's up direction, character_motor_component.PushUpDirection):
#   it falls in Direction, lands and stands on whatever faces the pull (a wall or a ceiling becomes its floor), walks along that surface,
#   jumps away from it, and its figure turns with it. GravityScale makes the pull lighter or heavier (Direction Down with a scale below 1 is
#   plain low gravity). Leaving the zone returns the body to normal gravity. For a push that leaves "down" alone, use gimmick_wind_zone_component
# Placement: the zone's entity (same entity as a non-colliding mesh and character_surface_component, which gives the box). Written by the level editor's push (kind gravity)
# When: from start until it stops; per body, from entering the box until leaving it
# Events, stopping, requirements: see gimmick_zone_component (the shared part). While switched off, bodies inside have normal gravity
# Tags: adds the role tag gimmick_gravity_zone_tag to this entity
# Notes: where zones overlap, the one entered last decides. Build the surface the body lands on inside the zone (or let the zone reach it),
#   otherwise the body leaves the zone before landing and falls normally again
gimmick_gravity_zone_component<public> := class<final_super>(gimmick_zone_component):

    # Strength of gravity inside the zone as a multiple of the character's own (1 = the same, 0.25 = floaty, 2 = heavy). Default 1
    @editable_number(float):
        ToolTip := GravityZoneScaleToolTip
        Categories := array{GimmickCategory}
        MinValue := option{0.05}
        MaxValue := option{10.0}
    GravityScale<public>:float = 1.0
    # When on, the view of a player inside the zone is turned so that the pull points to the bottom of the screen
    #   (done by gimmick_gravity_camera_component of the CameraExperimentalKit on the same entity; without it this setting does nothing). Default off
    @editable:
        ToolTip := GravityZoneAffectsCameraToolTip
        Categories := array{GimmickCategory}
    AffectsCamera<public>:logic = false

    var<private> Riders:[]gimmick_gravity_rider = array{}

    MakeRoleTag<override>():tag = gimmick_gravity_zone_tag{}
    GetZoneLabel<override>():string = "gimmick_gravity_zone_component"

    # The pull of the zone as a unit vector (world axes)
    GetPullDirection<public>()<transacts>:vector3 =
        GetDirection()

    OnBodyEntered<override>(Motor:character_motor_component):void =
        Rider := gimmick_gravity_rider{Motor := Motor}
        if (not IsStopped[]):
            Rider.Hold(GetPullDirection(), GravityScale)
        set Riders += array{Rider}

    OnBodyLeft<override>(Motor:character_motor_component):void =
        for (Each : Riders, Each.Motor = Motor):
            Each.Release()
        set Riders = for (Each : Riders, Each.Motor <> Motor) { Each }

    OnStoppedChanged<override>(NowStopped:logic):void =
        for (Each : Riders):
            if (NowStopped?):
                Each.Release()
            else:
                Each.Hold(GetPullDirection(), GravityScale)

# One body inside one gravity zone: holds what the zone changed on that body (its up direction and its gravity strength)
gimmick_gravity_rider<internal> := class<unique>:
    Motor:character_motor_component
    var Up:?cancelable = false
    var Strength:?cancelable = false

    Hold(Pull:vector3, Scale:float):void =
        if (not Up?):
            set Up = option{Motor.PushUpDirection(Pull * -1.0)}
        if (not Strength?, Scale <> 1.0):
            set Strength = option{Motor.AddModifier(character_modifier{GravityMultiplier := Scale})}

    Release():void =
        Up.CancelIfSet()
        Strength.CancelIfSet()
        set Up = false
        set Strength = false
