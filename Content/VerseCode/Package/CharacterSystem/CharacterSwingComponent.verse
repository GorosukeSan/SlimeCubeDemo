using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { /Verse.org/Assets }
using { /Verse.org/Input }
using { /Fortnite.com/Input }
using { /Fortnite.com/Characters }
using { Library.MovementSystem }
using { Library.SceneGraphSystem }
using { Library.InputSystem }
using { Package.CharacterSystem.TooltipKit }

# Role: rope swing for the custom character. While the ability is granted (Grant; e.g. a pickup's effect holds it for a while), pressing and holding
#   jump in the air shoots a rope at what the player is looking at: the first solid thing along the view from the camera's orbit center
#   (the middle of the screen: draw a reticle there and light it while FindTarget succeeds) within RangeCm. Looking at nothing shoots nothing.
#   Without a view to aim with (AimWithView off, a view override such as a gravity zone's camera, a body without a player, TryGrabAuto from code)
#   the rope goes up and ahead instead (toward the move input, or the way the body faces).
#   While the rope holds, the body swings on it as a pendulum (walk leaves the velocity alone; the move input pumps the swing). Letting go of
#   the button releases the rope and adds ReleaseBoostCmPerSecond along the motion. Losing the ability also releases it; landing does not
#   (unless ReleaseOnLanding): the rope stays out while the body stands or walks, and swings again when it leaves the ground.
#   The rope also catches another body (SetGrabBodies: the game lists them, e.g. the other players) when one is closer along the aim than
#   anything solid: the grab point then follows that body
#   and the rope tugs it along (BodyTugRatio), so two players can swing from, drag and fling each other.
#   "Up" is the body's own up (character_motor_component.GetUpDirection), so it also works inside gravity zones.
# Placement: the custom character's entity (same entity as character_motor_component)
#   The rope's look is a child entity carrying character_swing_rope_component and a 100 cm box mesh (stretched from the body to the grab point; hidden while not swinging)
# When: from start until it stops; the rope from a grab to its release
# Events: SwingingChangedEvent (true on grab, false on release), for looks and sound
# Requires: character_motor_component on the same entity. Input: SwingAction (default Character.Jump, the same button as jump)
#   Rope length (all off / empty by default, i.e. not used yet): AutoReel reels the rope in by itself, ExtendAction lets it out while held,
#   ReelAction reels it in while held (ReelCmPerSecond; between MinRopeCm and RangeCm). SetReelInput does the same from code
# Notes: grabbing from the ground is not possible (jump first). TryGrab / Release do the same from code
character_swing_component<public> := class<final_super>(component):

    # Button that shoots the rope while held in the air and releases it when let go. Default Character.Jump
    @editable:
        ToolTip := SwingActionToolTip
        Categories := array{CharacterSwingCategory}
    SwingAction<public>:input_action(logic) = Character.Jump
    # Reel the rope in by itself while it holds (down to MinRopeCm, at ReelCmPerSecond). Default off (not used yet)
    @editable:
        ToolTip := SwingAutoReelToolTip
        Categories := array{CharacterSwingCategory}
    AutoReel<public>:logic = false
    # Button that lets the rope out while held (up to RangeCm). Empty = not used (default)
    @editable:
        ToolTip := SwingExtendActionToolTip
        Categories := array{CharacterSwingCategory}
    ExtendAction<public>:?input_action(logic) = false
    # Button that reels the rope in while held (down to MinRopeCm). Empty = not used (default)
    @editable:
        ToolTip := SwingReelActionToolTip
        Categories := array{CharacterSwingCategory}
    ReelAction<public>:?input_action(logic) = false
    # How fast the rope is let out / reeled in (cm/s). Default 500
    @editable_number(float):
        ToolTip := SwingReelSpeedToolTip
        Categories := array{CharacterSwingCategory}
        MinValue := option{0.0}
        MaxValue := option{5000.0}
    ReelCmPerSecond<public>:float = 500.0
    # Let go of the rope when the body lands. Off: the rope stays out on the ground until it is released (the button is let go, Release,
    #   or the ability ends); the body walks on the ground and cannot go further from the grab point than the rope. Default off
    @editable:
        ToolTip := SwingReleaseOnLandingToolTip
        Categories := array{CharacterSwingCategory}
    ReleaseOnLanding<public>:logic = false
    # Listen to SwingAction. Off: the rope is only shot from code (TryGrab / Release), e.g. by the game's own item button. Default on
    @editable:
        ToolTip := SwingListensToInputToolTip
        Categories := array{CharacterSwingCategory}
    ListensToInput<public>:logic = true
    # How far the rope reaches (cm). Default 1400
    @editable_number(float):
        ToolTip := SwingRangeToolTip
        Categories := array{CharacterSwingCategory}
        MinValue := option{100.0}
        MaxValue := option{10000.0}
    RangeCm<public>:float = 1400.0
    # Shortest rope (cm): a grab closer than this still swings on a rope this long. Default 250
    @editable_number(float):
        ToolTip := SwingMinRopeToolTip
        Categories := array{CharacterSwingCategory}
        MinValue := option{50.0}
        MaxValue := option{5000.0}
    MinRopeCm<public>:float = 250.0
    # Aim with the player's view (the reticle in the middle of the screen). Off: always up and ahead. Default on
    @editable:
        ToolTip := SwingAimWithViewToolTip
        Categories := array{CharacterSwingCategory}
    AimWithView<public>:logic = true
    # Height of the camera's orbit center above the feet (cm): the view ray starts here, so the rope hits what the reticle covers. Default 150
    @editable:
        ToolTip := SwingAimPivotHeightToolTip
        Categories := array{CharacterSwingCategory}
    AimPivotHeightCm<public>:float = 150.0
    # How much the rope aims ahead compared with straight up (0 = straight up, 1 = 45 degrees ahead). Default 0.8
    @editable_number(float):
        ToolTip := SwingAimAheadToolTip
        Categories := array{CharacterSwingCategory}
        MinValue := option{0.0}
        MaxValue := option{3.0}
    AimAhead<public>:float = 0.8
    # Acceleration the move input adds along the swing (cm/s^2). Default 900
    @editable_number(float):
        ToolTip := SwingPumpToolTip
        Categories := array{CharacterSwingCategory}
        MinValue := option{0.0}
        MaxValue := option{10000.0}
    PumpCmPerSecondSquared<public>:float = 900.0
    # Speed added along the motion when the rope is released (cm/s). Default 350
    @editable_number(float):
        ToolTip := SwingReleaseBoostToolTip
        Categories := array{CharacterSwingCategory}
        MinValue := option{0.0}
        MaxValue := option{5000.0}
    ReleaseBoostCmPerSecond<public>:float = 350.0
    # Fastest swing (cm/s). Default 2200
    @editable_number(float):
        ToolTip := SwingMaxSpeedToolTip
        Categories := array{CharacterSwingCategory}
        MinValue := option{100.0}
        MaxValue := option{10000.0}
    MaxSpeedCmPerSecond<public>:float = 2200.0
    # How wide the rope looks for another body around its aim (0.5 = within 60 degrees, 0.9 = almost dead ahead). Default 0.6
    @editable_number(float):
        ToolTip := SwingBodyAimToolTip
        Categories := array{CharacterSwingCategory}
        MinValue := option{-1.0}
        MaxValue := option{1.0}
    BodyAimDot<public>:float = 0.6
    # How much of the rope's pull a caught body feels (0 = nothing, 1 = as much as the swinger). Default 0.5
    @editable_number(float):
        ToolTip := SwingBodyTugToolTip
        Categories := array{CharacterSwingCategory}
        MinValue := option{0.0}
        MaxValue := option{2.0}
    BodyTugRatio<public>:float = 0.5

    # Slowest speed (cm/s) at which letting go still adds ReleaseBoostCmPerSecond (a body hanging still gets no boost)
    ReleaseBoostMinSpeedCmPerSecond<private>:float = 50.0
    # Another body closer than this (cm, center to center) is not caught (it is touching the swinger)
    MinGrabBodyDistanceCm<private>:float = 80.0
    # Radius (cm) of the sphere swept along the aim to find a place to grab
    GrabProbeRadiusCm<private>:float = 15.0
    # Hits closer than this along the aim (cm) are skipped (too near to hang from)
    MinGrabHitDistanceCm<private>:float = 60.0
    # Taut rope: speed (cm/s) pulled back toward the grab point per cm the rope is stretched beyond its length
    RopeSpringPerSecond<private>:float = 8.0
    # Taut rope: the most speed (cm/s) the stretch may pull back in one frame
    RopeSpringMaxCmPerSecond<private>:float = 600.0
    # Leash (walking with the rope out): the farthest (cm) the body is put back toward the rope's length in one frame
    LeashMaxStepCm<private>:float = 60.0
    # Thickness of the rope shown, as a scale on the rope mesh's width and depth
    RopeThicknessScale<private>:float = 0.05
    # Height (cm) of the rope mesh at scale 1 (character_swing_rope_component: a 100 cm box, pivot at the bottom)
    RopeMeshHeightCm<private>:float = 100.0

    SwingingChangedEventInternal<private><final>:event(logic) = event(logic){}

    # Fires with true when a rope grabs and false when it is released (Await / Subscribe; cannot be signaled from outside)
    SwingingChangedEvent<public><final>:listenable(logic) = MakeProxyListenable(SwingingChangedEventInternal)

    var<private> Motor:?character_motor_component = false
    var<private> Subscriptions:[]cancelable = array{}
    var<private> Grants:[]int = array{}
    var<private> NextGrantId:int = 0
    var<private> Held:logic = false
    # The grab point (world) and the rope length while swinging
    var<private> Anchor:?vector3 = false
    var<private> RopeCm:float = 0.0
    # The other player's body the rope holds (false when it holds a place)
    var<private> AnchorBody:?character_motor_component = false
    var<private> MoveHold:?cancelable = false
    # Other bodies the rope may catch (SetGrabBodies)
    var<private> GrabBodies:[]character_motor_component = array{}
    # The extend / reel buttons (or SetReelInput) are held
    var<private> Extending:logic = false
    var<private> Reeling:logic = false

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        if (Found := Entity.FindCharacterMotorAbove[]):
            set Motor = option{Found}
            set Subscriptions += array{Found.PreMoveEvent.Subscribe(OnPreMove), Found.PostMoveEvent.Subscribe(OnPostMove)}
        else:
            Print("[character_swing_component] character_motor_component not found (place it on the same entity or an ancestor)")
        ShowRope(false)

    OnSimulate<override>()<suspends>:void =
        if (ListensToInput?, Found := Motor?, Owner := Found.FindOwner[]):
            MaybeInput := Owner.AwaitPlayerInput()
            if (PlayerInput := MaybeInput?):
                Events := PlayerInput.GetInputEvents(SwingAction)
                set Subscriptions += array{Events.BeginDetectEvent.Subscribe(OnPress), Events.EndDetectEvent.Subscribe(OnLetGo)}
        # The rope length buttons (only when set)
        if (Found := Motor?, Owner := Found.FindOwner[], (ExtendAction? or ReelAction?)):
            MaybeInput := Owner.AwaitPlayerInput()
            if (PlayerInput := MaybeInput?):
                if (Action := ExtendAction?):
                    Events := PlayerInput.GetInputEvents(Action)
                    set Subscriptions += array{Events.BeginDetectEvent.Subscribe(OnExtendDown), Events.EndDetectEvent.Subscribe(OnExtendUp)}
                if (Action := ReelAction?):
                    Events := PlayerInput.GetInputEvents(Action)
                    set Subscriptions += array{Events.BeginDetectEvent.Subscribe(OnReelDown), Events.EndDetectEvent.Subscribe(OnReelUp)}

    OnEndSimulation<override>():void =
        Release()
        for (Each : Subscriptions):
            Each.Cancel()
        set Subscriptions = array{}
        set Motor = false
        (super:)OnEndSimulation()

    # Lets the body swing until the returned cancelable is canceled (calls stack). A pickup's effect holds it
    Grant<public>()<transacts>:cancelable =
        set NextGrantId += 1
        Id := NextGrantId
        set Grants += array{Id}
        character_swing_grant{Swing := Self, Id := Id}

    # Called from character_swing_grant's Cancel (a rope still held is let go on the body's next frame, when it sees the ability is gone)
    Revoke<internal>(Id:int)<transacts>:void =
        set Grants = for (Each : Grants, Each <> Id):
            Each

    # The other bodies the rope may catch (other players' characters, NPCs). The game decides who they are and keeps the list up to date
    #   (call it now and then, not every frame); with none set the rope only catches places. This body itself is ignored
    SetGrabBodies<public>(Bodies:[]character_motor_component):void =
        set GrabBodies = Bodies

    # Succeeds while the ability is granted
    CanSwing<public>()<decides><transacts>:void =
        Grants.Length > 0

    # Succeeds while a rope holds
    IsSwinging<public>()<decides><transacts>:void =
        Anchor?

    # The grab point (world position). Fails while not swinging
    FindAnchor<public>()<decides><transacts>:vector3 =
        Anchor?

    OnExtendDown<private>(Payload:tuple(player, logic)):void =
        set Extending = true

    OnExtendUp<private>(Payload:tuple(player, float)):void =
        set Extending = false

    OnReelDown<private>(Payload:tuple(player, logic)):void =
        set Reeling = true

    OnReelUp<private>(Payload:tuple(player, float)):void =
        set Reeling = false

    # Lets the rope out / reels it in from code while the values are true (the same as holding ExtendAction / ReelAction)
    SetReelInput<public>(Extend:logic, Reel:logic):void =
        set Extending = Extend
        set Reeling = Reel

    # Length of the rope now (cm). Fails while not swinging
    FindRopeCm<public>()<decides><transacts>:float =
        Anchor?
        RopeCm

    # Changes the rope's length for this frame: let out by the extend button, reeled in by the reel button or AutoReel
    AdjustRope<private>(DeltaTime:float):void =
        Step := ReelCmPerSecond * DeltaTime
        if (Extending?):
            set RopeCm = Min(RopeCm + Step, Max(RangeCm, RopeCm))
        else if (Reeling? or AutoReel?):
            set RopeCm = Max(RopeCm - Step, Min(MinRopeCm, RopeCm))

    OnPress<private>(Payload:tuple(player, logic)):void =
        set Held = true
        TryGrab()

    OnLetGo<private>(Payload:tuple(player, float)):void =
        set Held = false
        Release()

    # Where the rope would grab if it were shot now (world position). Fails when nothing is in reach of the aim (for a reticle)
    FindTarget<public>()<decides><transacts>:vector3 =
        Found := Motor?
        CanSwing[]
        FindGrab[Found, true](0)

    # Shoots the rope now, aimed with the view. true if it grabbed something (needs the ability, an airborne body that is not clinging, and something solid in reach)
    TryGrab<public>():logic =
        Shoot(true)

    # The same without the view: up and ahead of the body (for code that drives a body: NPCs, tools)
    TryGrabAuto<public>():logic =
        Shoot(false)

    Shoot<private>(UseView:logic):logic =
        if:
            Found := Motor?
            CanSwing[]
            not Anchor?
            not Found.IsGrounded[]
            not Found.IsClinging[]
            Grab := FindGrab[Found, UseView]
        then:
            Point := Grab(0)
            set Anchor = option{Point}
            set AnchorBody = Grab(1)
            set RopeCm = Max(Distance(Point, Found.GetCenter()), MinRopeCm)
            set MoveHold = option{Found.PushMoveOverride()}
            ShowRope(true)
            SwingingChangedEventInternal.Signal(true)
            true
        else:
            false

    # Lets go of the rope (does nothing while not swinging). Adds ReleaseBoostCmPerSecond along the motion
    Release<public>():void =
        if (Anchor?):
            set Anchor = false
            set AnchorBody = false
            MoveHold.CancelIfSet()
            set MoveHold = false
            if (Found := Motor?):
                Velocity := Found.GetVelocity()
                Speed := Velocity.Length()
                if (Speed > ReleaseBoostMinSpeedCmPerSecond, not Found.IsGrounded[]):
                    Found.SetVelocity(Velocity * ((Speed + ReleaseBoostCmPerSecond) / Speed))
            ShowRope(false)
            SwingingChangedEventInternal.Signal(false)

    # What the rope would grab: another player's body near the aim if one is closer than the first solid thing, else that solid thing
    FindGrab<private>(Found:character_motor_component, UseView:logic)<decides><transacts>:tuple(vector3, ?character_motor_component) =
        # The view to aim with, if there is one: the ray starts at the camera's orbit center
        MaybeView:?vector3 = if (UseView?, Front := FindViewAim[Found]) then option{Front} else false
        Aim := if (Front := MaybeView?) then Front else GetAim(Found)
        Origin := if (MaybeView?) then Entity.GetGlobalTransform().Translation + Found.ToWorld(vector3{Up := AimPivotHeightCm}) else Found.GetCenter()
        MaybePlace:?vector3 = if (Place := FindGrabPoint[Found, Origin, Aim]) then option{Place} else false
        Limit := if (Place := MaybePlace?) then Distance(Place, Found.GetCenter()) else RangeCm
        if (Body := FindGrabBody[Found, Aim, Limit]):
            (Body.GetCenter(), option{Body})
        else:
            (MaybePlace?, false)

    # Where the owner looks (world unit vector). Fails when the view cannot aim the rope: AimWithView off, no player,
    #   or the walk's view is overridden (a camera of its own, e.g. inside a gravity zone)
    FindViewAim<private>(Found:character_motor_component)<decides><transacts>:vector3 =
        AimWithView?
        not Found.FindCharacterWalk[].FindViewOverride[]
        Viewer := Found.FindOwner[].GetFortCharacter[]
        Front := Viewer.GetViewDirection()
        Front.Length() > 0.5
        Front

    # The aim without a view (world unit vector): up and ahead of the body
    GetAim<private>(Found:character_motor_component)<transacts>:vector3 =
        Input := if (Walk := Found.FindCharacterWalk[]) then Walk.GetInputDirection() else vector3{}
        Facing := Found.GetBodyFacing()
        Ahead := if (Input.Length() > 0.1) then Input else vector3{Forward := Facing.Forward, Left := Facing.Left}
        AheadCm := Ahead.Length()
        Aim := vector3{Up := 1.0} + (if (AheadCm > 0.001) then Ahead * (AimAhead / AheadCm) else vector3{})
        Found.ToWorld(Aim / Aim.Length())

    # The nearest other playing body within LimitCm whose direction is within BodyAimDot of the aim. Fails if there is none
    FindGrabBody<private>(Found:character_motor_component, Aim:vector3, LimitCm:float)<decides><transacts>:character_motor_component =
        Origin := Found.GetCenter()
        var Best:?character_motor_component = false
        var BestCm:float = LimitCm
        for (Body : GrabBodies, Body <> Found, Body.IsSimulating[]):
            To := Body.GetCenter() - Origin
            ToCm := To.Length()
            if (ToCm > MinGrabBodyDistanceCm, ToCm < BestCm, DotProduct(To, Aim) / ToCm >= BodyAimDot):
                set Best = option{Body}
                set BestCm = ToCm
        Best?

    # Where the rope would grab a place: the first solid thing from Origin along Direction that the body can reach with RangeCm of rope
    FindGrabPoint<private>(Found:character_motor_component, Origin:vector3, Direction:vector3)<decides><transacts>:vector3 =
        Center := Found.GetCenter()
        Hits := for:
            Hit : Entity.FindSweepHits(Direction * RangeCm, MakeTranslationTransform(Origin), collision_sphere{Radius := GrabProbeRadiusCm})
            Hit.SourceHitDistance > MinGrabHitDistanceCm
            not IsOwn[Hit.TargetComponent.Entity]
            not IsPassThrough[Hit.TargetComponent]
        do:
            Hit.ContactPosition
        Place := Hits[0]
        Distance(Place, Center) <= RangeCm
        Place

    # Succeeds if Other is this body or one of its parts
    IsOwn<private>(Other:entity)<decides><transacts>:void =
        Other = Entity or Other.FindCharacterMotorAbove[].Entity = Entity

    # Succeeds for meshes without collision (zones, ghosts)
    IsPassThrough<private>(Target:component)<decides><transacts>:void =
        Mesh := mesh_component[Target]
        not Mesh.Collidable?

    OnPreMove<private>(DeltaTime:float):void =
        if (Found := Motor?, HeldPoint := Anchor?):
            # A rope on another player follows that body (and lets go if that body is gone)
            Gone := if (Body := AnchorBody?, not Body.IsSimulating[]) then true else false
            Point := if (Body := AnchorBody?, not Gone?) then Body.GetCenter() else HeldPoint
            if (AnchorBody?, not Gone?):
                set Anchor = option{Point}
            if (not CanSwing[] or Found.IsClinging[] or Gone?):
                Release()
            else:
                AdjustRope(DeltaTime)
                Center := Found.GetCenter()
                Out := Center - Point
                OutCm := Out.Length()
                # Standing on the ground with the rope still out: walk moves the body as usual (the rope only stops it going further than
                #   its length); in the air the swing sets the velocity itself
                Standing := if (Found.IsGrounded[]) then true else false
                if (Standing?):
                    MoveHold.CancelIfSet()
                    set MoveHold = false
                else if (not MoveHold?):
                    set MoveHold = option{Found.PushMoveOverride()}
                var Velocity:vector3 = Found.GetVelocity()
                # pump: the move input pushes along the swing (in the air)
                if (not Standing?, Walk := Found.FindCharacterWalk[]):
                    Push := Found.ToWorld(Walk.GetInputDirection())
                    set Velocity = Velocity + Push * (PumpCmPerSecondSquared * DeltaTime)
                if (OutCm > 1.0):
                    Outward := Out / OutCm
                    Excess := OutCm - RopeCm
                    if (Excess >= 0.0):
                        # the rope is taut: no speed away from the grab point, and pull back what stretched
                        Away := DotProduct(Velocity, Outward)
                        if (Away > 0.0):
                            set Velocity = Velocity - Outward * Away
                            # the speed the rope took from the swinger tugs a caught player the same way
                            if (Body := AnchorBody?):
                                Body.AddVelocity(Outward * (Away * BodyTugRatio))
                        # (a body walking on a leash is put back at the rope's length after its move instead: OnPostMove)
                        if (not IsLeashed[Found]):
                            set Velocity = Velocity - Outward * Min(Excess * RopeSpringPerSecond, RopeSpringMaxCmPerSecond)
                Speed := Velocity.Length()
                if (Speed > MaxSpeedCmPerSecond):
                    set Velocity = Velocity * (MaxSpeedCmPerSecond / Speed)
                Found.SetVelocity(Velocity)

    OnPostMove<private>(DeltaTime:float):void =
        if (Found := Motor?, Point := Anchor?):
            if (ReleaseOnLanding?, Found.IsGrounded[]):
                Release()
            else:
                # Walking on the ground with the rope out: the rope is a leash. Walk sets the velocity after this component, so the body
                #   is put back at the rope's length here (pulling on the velocity instead made it tremble at the end of the rope)
                Out := Found.GetCenter() - Point
                OutCm := Out.Length()
                Flat := vector3{Forward := Out.Forward, Left := Out.Left}
                FlatCm := Flat.Length()
                if (IsLeashed[Found], OutCm > RopeCm + 1.0, FlatCm > 1.0):
                    # Along the ground only (pulling along the rope would lift the body toward a grab point above it)
                    BackCm := Min((OutCm - RopeCm) * OutCm / FlatCm, LeashMaxStepCm)
                    Found.TeleportTo(Entity.GetGlobalTransform().Translation - Flat * (BackCm / FlatCm))
                PlaceRope(Found.GetCenter(), Point)

    # Succeeds while the rope acts as a leash: the body stands on the ground under the default up, held to a place (not to another player)
    IsLeashed<private>(Found:character_motor_component)<decides><transacts>:void =
        Found.IsGrounded[]
        not AnchorBody?
        Found.GetUpDirection().Up > 0.999

    FindRope<private>()<decides><transacts>:entity =
        Ropes := for (Each : Entity.FindDescendantComponents(character_swing_rope_component)):
            Each
        Ropes[0].Entity

    ShowRope<private>(Visible:logic):void =
        if (Rope := FindRope[]):
            Rope.SetMeshesEnabled(Visible)

    # Stretches the rope's box (100 cm tall, pivot at the bottom) from From to To
    PlaceRope<private>(From:vector3, To:vector3):void =
        if (Rope := FindRope[]):
            Span := To - From
            SpanCm := Span.Length()
            if (SpanCm > 1.0):
                Along := Span / SpanCm
                Turn := if (Along.Up < -0.9999) then MakeRotationFromYawPitchRollDegrees(0.0, 0.0, 180.0) else MakeShortestRotationBetween(vector3{Up := 1.0}, Along)
                Rope.SetGlobalTransform(transform{Translation := From, Rotation := Turn, Scale := vector3{Forward := RopeThicknessScale, Left := RopeThicknessScale, Up := SpanCm / RopeMeshHeightCm}})

# Marks the entity that shows the rope of character_swing_component (a child of the character with a 100 cm box mesh, pivot at the bottom, no collision)
character_swing_rope_component<public> := class<final_super>(component):

# The cancelable returned by character_swing_component.Grant
character_swing_grant<internal> := class(cancelable):
    Swing:character_swing_component
    Id:int
    var Canceled:logic = false

    Cancel<override>()<transacts>:void =
        if (not Canceled?):
            set Canceled = true
            Swing.Revoke(Id)
