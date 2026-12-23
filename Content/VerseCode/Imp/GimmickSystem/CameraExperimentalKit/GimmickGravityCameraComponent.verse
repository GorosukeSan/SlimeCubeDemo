using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { Library.SceneGraphSystem }
using { Library.CharacterSystem }
using { Library.CharacterSystem.MoveKit }
using { Library.CharacterSystem.CameraExperimentalKit }
using { GimmickSystem }
using { GimmickSystem.TooltipKit }

# The camera one player looks through inside a gravity zone
gimmick_gravity_view<internal> := struct:
    Camera:entity
    # Its place on the player's camera director (false until it was accepted)
    Handle:?cancelable = false

# What it does: turns the view of a player whose body is inside a gravity zone so that the zone's pull points to the bottom of the screen
#   (only when the zone's AffectsCamera is on). While the body is inside, a camera of its own follows the body, looking along the level's Forward axis
#   (from the side, along the level's Right axis, when the pull is Forward or Back) with the screen turned so that the body's up is the screen's up.
#   The walk input follows this camera while it shows (character_walk_component.SetViewOverride). Leaving the zone returns the usual camera.
# Placement: the gravity zone's entity (same entity as gimmick_gravity_zone_component). Written by the level editor's push (kind gravity)
# When: from the zone's EnteredEvent to its LeftEvent, per player
# Requires / notes: uses the @experimental camera API (perspective_camera_component, camera_director_component), so the island cannot be published.
#   Code outside this Kit does not use it: the zone only holds the AffectsCamera setting. A zone that pulls Down never changes the camera
gimmick_gravity_camera_component<public> := class<final_super>(component):

    # Priority over other cameras (higher wins). Keep it above the custom character's camera (10) and below the result camera (100). Default 20
    @editable:
        ToolTip := GravityCameraPriorityToolTip
        Categories := array{GravityCameraCategory}
    Priority<public>:int = 20
    # Distance from the body to the camera (cm). Default 750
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
    var<private> Views:[player]gimmick_gravity_view = map{}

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
        if (Player := Motor.FindOwner[], Views[Player]):
            Detach(Player)
            if (Walk := Motor.FindCharacterWalk[]):
                Walk.SetViewOverride(false)

    Attach<private>(Player:player, Motor:character_motor_component, Zone:gimmick_gravity_zone_component):void =
        Detach(Player)
        Camera := entity{}
        Entity.AddEntities(array{Camera})
        Camera.SetGlobalTransform(ViewTransform(Motor, Zone))
        Lens := perspective_camera_component{Entity := Camera}
        set Lens.FieldOfView = Clamp(FieldOfViewDegrees, 1.0, 179.0) * PiFloat / 180.0
        Camera.AddComponents(array{Lens})
        if (set Views[Player] = gimmick_gravity_view{Camera := Camera}) {}
        if (Added := Player.AddCameraToDirector[Lens, Priority]):
            if (set Views[Player] = gimmick_gravity_view{Camera := Camera, Handle := option{Added}}) {}
            if (Walk := Motor.FindCharacterWalk[]):
                Walk.SetViewOverride(option{GravityViewFront(Zone.Direction)})
            spawn{Follow(Player, Motor, Zone, Camera)}
        else:
            Print("[gimmick_gravity_camera_component] camera_director_component not found for this player, or the camera could not be added")
            Detach(Player)

    Detach<private>(Player:player):void =
        if (View := Views[Player]):
            View.Handle.CancelIfSet()
            View.Camera.RemoveFromParent()
        set Views = Views.RemoveKey(Player)

    # Keeps the camera behind the body until it is replaced or removed
    Follow<private>(Player:player, Motor:character_motor_component, Zone:gimmick_gravity_zone_component, Camera:entity)<suspends>:void =
        loop:
            Sleep(0.0)
            if (Views[Player].Camera = Camera):
                Camera.SetGlobalTransform(ViewTransform(Motor, Zone))
            else:
                break

    # Where the camera sits and how it is turned for this zone's pull: looking along GravityViewFront with the body's up as the screen's up
    ViewTransform<private>(Motor:character_motor_component, Zone:gimmick_gravity_zone_component)<transacts>:transform =
        Up := Zone.GetPullDirection() * -1.0
        Front := GravityViewFront(Zone.Direction)
        transform:
            Translation := Motor.GetCenter() + Up * 100.0 - Front * DistanceCm
            Rotation := MakeLookRotation(Front, Up)
            Scale := vector3{Forward := 1.0, Left := 1.0, Up := 1.0}

# World direction the gravity camera looks along: the level's Forward axis, or its Right axis when the pull itself is Forward or Back
GravityViewFront<internal>(Direction:gimmick_zone_direction)<transacts>:vector3 =
    case (Direction):
        gimmick_zone_direction.Forward => vector3{Left := -1.0}
        gimmick_zone_direction.Back => vector3{Left := -1.0}
        _ => vector3{Forward := 1.0}
