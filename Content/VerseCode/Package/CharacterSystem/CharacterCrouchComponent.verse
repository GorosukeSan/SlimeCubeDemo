using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { /Verse.org/Assets }
using { /Verse.org/Input }
using { /Fortnite.com/Input }
using { Library.InputSystem }
using { Library.SceneGraphSystem }
using { Package.CharacterSystem.TooltipKit }

# Role: crouch on a button. While CrouchAction is held (and input is not locked) the body crouches: it becomes lower (the body's height scale,
#   so it fits under things it could not pass standing), moves slower on the ground (a speed modifier) and falls faster in the air
#   (AirGravityMultiplier). Other parts read the body's IsCrouching: the cling component climbs down a wall and lets go of a ceiling, and the squash-and-stretch component
#   draws the body flat. Letting go stands up again as soon as there is room above (it stays crouched under a low ceiling)
# Placement: the custom character's entity (same entity as character_motor_component)
# Notifies: CrouchingChangedEvent (true when it starts, false when it ends)
# From outside: SetCrouchInput(logic) to crouch from code (NPCs, tools); IsHolding; IsCrouching on the body
character_crouch_component<public> := class<final_super>(component):

    # Crouch button. Default Character.Crouch (part of Fortnite's TraversalMapping, like jump)
    @editable:
        ToolTip := CrouchActionToolTip
        Categories := array{CharacterCrouchCategory}
    CrouchAction<public>:input_action(logic) = Character.Crouch
    # Body height while crouching, as a factor on HeightCm. Default 0.55
    @editable_number(float):
        ToolTip := CrouchHeightToolTip
        Categories := array{CharacterCrouchCategory}
        MinValue := option{0.1}
        MaxValue := option{1.0}
    CrouchHeightScale<public>:float = 0.55
    # Speed factor while crouching (a modifier on the body; walk and cling both follow it). Default 0.5
    @editable_number(float):
        ToolTip := CrouchSpeedToolTip
        Categories := array{CharacterCrouchCategory}
        MinValue := option{0.0}
        MaxValue := option{2.0}
    CrouchSpeedMultiplier<public>:float = 0.5
    # Gravity factor while crouching in the air (above 1 falls faster; 1 = no change). Default 1.6
    @editable_number(float):
        ToolTip := CrouchAirGravityToolTip
        Categories := array{CharacterCrouchCategory}
        MinValue := option{0.0}
        MaxValue := option{10.0}
    AirGravityMultiplier<public>:float = 1.6

    CrouchingChangedEventInternal<private><final>:event(logic) = event(logic){}

    # Fires with true when the crouch starts and false when it ends (Await / Subscribe; cannot be signaled from outside)
    CrouchingChangedEvent<public><final>:listenable(logic) = MakeProxyListenable(CrouchingChangedEventInternal)

    var<private> Motor:?character_motor_component = false
    var<private> Subscriptions:[]cancelable = array{}
    Button<private>:character_button_tracker = character_button_tracker{}
    var<private> CodeInput:logic = false
    # The crouch this component holds on the body (PushCrouch) and the slower speed that goes with it
    var<private> Crouch:?cancelable = false
    var<private> Slow:?cancelable = false

    # Crouch from code while Value is true (added to the button)
    SetCrouchInput<public>(Value:logic):void =
        set CodeInput = Value

    # Succeeds while this component holds the body down (the body's IsCrouching also counts crouches held by others)
    IsHolding<public>()<decides><transacts>:void =
        Crouch?

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        if (Found := Entity.FindCharacterMotorAbove[]):
            set Motor = option{Found}
            set Subscriptions += array{Found.PreMoveEvent.Subscribe(OnPreMove)}
        else:
            Print("[character_crouch_component] character_motor_component not found (place it on the same entity or an ancestor)")

    OnSimulate<override>()<suspends>:void =
        if (Found := Motor?, Owner := Found.FindOwner[]):
            MaybeInput := Owner.AwaitPlayerInput()
            if (PlayerInput := MaybeInput?):
                set Subscriptions += Button.Listen(PlayerInput, CrouchAction)

    OnEndSimulation<override>():void =
        for (Each : Subscriptions):
            Each.Cancel()
        set Subscriptions = array{}
        StandUp()
        set Motor = false
        (super:)OnEndSimulation()

    OnPreMove<private>(DeltaTime:float):void =
        if (Found := Motor?):
            Wanted := if (not Found.IsInputLocked[], (Button.IsDown[] or CodeInput?)) then true else false
            if (Wanted?, not Crouch?):
                set Crouch = option{Found.PushCrouch(CrouchHeightScale)}
                if (CrouchSpeedMultiplier <> 1.0):
                    set Slow = option{Found.AddModifier(character_modifier{SpeedMultiplier := CrouchSpeedMultiplier})}
                CrouchingChangedEventInternal.Signal(true)
            else if (not Wanted?, Crouch?, Found.CanHaveHeightScale[1.0]):
                # stands up only when there is room above
                StandUp()
                CrouchingChangedEventInternal.Signal(false)
            if (Crouch?, not Found.IsGrounded[], not Found.IsClinging[]):
                Found.ScaleGravityThisFrame(AirGravityMultiplier)

    StandUp<private>():void =
        Crouch.CancelIfSet()
        set Crouch = false
        Slow.CancelIfSet()
        set Slow = false
