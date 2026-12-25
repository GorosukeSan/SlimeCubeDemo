using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { Library.SceneGraphSystem }
using { Package.CharacterSystem }
using { Package.CharacterSystem.CameraExperimentalKit }
using { GimmickSystem }
using { GimmickSystem.TooltipKit }

# What it does: turns the view of a player whose body is inside a gravity zone so that the zone's pull points to the bottom of the screen
#   (only when the zone's AffectsCamera is on). While the body is inside, the body's own camera (character_camera_component) shows this view, looking along the level's Forward axis
#   (from the side, along the level's Right axis, when the pull is Forward or Back) with the screen turned so that the body's up is the screen's up.
#   The walk input follows this camera while it shows (character_walk_component.SetViewOverride). Leaving the zone returns the usual view.
# Placement: the gravity zone's entity (same entity as gimmick_gravity_zone_component). Written by the level editor's push (kind gravity)
# When: from the zone's EnteredEvent to its LeftEvent, per player
# Requires / notes: the body needs a character_camera_component.
#   Code outside this Kit does not use it: the zone only holds the AffectsCamera setting. A zone that pulls Down never changes the camera
gimmick_gravity_camera_component<public> := class<final_super>(component):

    # Not used (the view is shown through the body's own camera). It stays so that placed values keep loading
    @editable:
        ToolTip := GravityCameraPriorityToolTip
        Categories := array{GravityCameraCategory}
    Priority<public>:int = 20
    # Distance from the camera's orbit center on the body to the camera (cm). Default 750
    @editable:
        ToolTip := GravityCameraDistanceToolTip
        Categories := array{GravityCameraCategory}
    DistanceCm<public>:float = 750.0
    # Field of view (degrees). Default 90
    @editable:
        ToolTip := GravityCameraFovToolTip
        Categories := array{GravityCameraCategory}
    FieldOfViewDegrees<public>:float = 90.0

    var<private> EnteredSubscription:?cancelable = false
    var<private> LeftSubscription:?cancelable = false
    # Per player inside: cancel to give the usual view back
    var<private> Views:[player]cancelable = map{}

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        if (Zone := Entity.GetComponent[gimmick_gravity_zone_component]):
            set EnteredSubscription = option{Zone.EnteredEvent.Subscribe(OnEntered)}
            set LeftSubscription = option{Zone.LeftEvent.Subscribe(OnLeft)}
        else:
            Print("[gimmick_gravity_camera_component] No gimmick_gravity_zone_component on the same entity")

    OnEndSimulation<override>():void =
        EnteredSubscription.CancelIfSet()
        LeftSubscription.CancelIfSet()
        set EnteredSubscription = false
        set LeftSubscription = false
        for (Player -> View : Views):
            Detach(Player)
        (super:)OnEndSimulation()

    OnEntered<private>(Motor:character_motor_component):void =
        if:
            Zone := Entity.GetComponent[gimmick_gravity_zone_component]
            Zone.AffectsCamera?
            Zone.Direction <> gimmick_zone_direction.Down
            Player := Motor.FindOwner[]
        then:
            Attach(Player, Motor, Zone)

    OnLeft<private>(Motor:character_motor_component):void =
        if (Player := Motor.FindOwner[], View := Views[Player]):
            Detach(Player)
            if (Walk := Motor.FindCharacterWalk[]):
                Walk.SetViewOverride(false)

    Attach<private>(Player:player, Motor:character_motor_component, Zone:gimmick_gravity_zone_component):void =
        Detach(Player)
        if (Own := Motor.Entity.FindBodyCamera[]):
            Front := GravityViewFront(Zone.Direction)
            Up := Zone.GetPullDirection() * -1.0
            Hold := Own.PushFollowView(MakeLookRotation(Front, Up), DistanceCm, ?ViewFovDegrees := Clamp(FieldOfViewDegrees, 1.0, 179.0))
            if (set Views[Player] = Hold) {}
            if (Walk := Motor.FindCharacterWalk[]):
                Walk.SetViewOverride(option{Front})
        else:
            Print("[gimmick_gravity_camera_component] No character_camera_component on this body; the view stays as it is")

    Detach<private>(Player:player):void =
        if (View := Views[Player]):
            View.Cancel()
        set Views = Views.RemoveKey(Player)

# World direction the gravity camera looks along: the level's Forward axis, or its Right axis when the pull itself is Forward or Back
GravityViewFront<internal>(Direction:gimmick_zone_direction)<transacts>:vector3 =
    case (Direction):
        gimmick_zone_direction.Forward => vector3{Left := -1.0}
        gimmick_zone_direction.Back => vector3{Left := -1.0}
        _ => vector3{Forward := 1.0}

# The camera on the body or below it. Fails if there is none
(Body:entity).FindBodyCamera<internal>()<decides><transacts>:character_camera_component =
    Found := for (Own : Body.FindDescendantComponents(character_camera_component)):
        Own
    Found[0]
