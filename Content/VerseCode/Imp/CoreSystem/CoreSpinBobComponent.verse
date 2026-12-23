using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { CoreSystem.TooltipKit }

# Role: slowly spins this entity in place and bobs it up and down (visual only; crystals, keys, decorations). The pose is centered on the start position/rotation and depends only on the time it has been running (no drift)
#   It runs as <predicts>: each player's own machine turns it every frame, so it stays smooth whatever the connection
# Placement: place it in the editor, or the logic component of the thing that spins (a crystal, a key, a ghost) creates it at start if missing with FindOrAddSpinBob (receives no scene events)
# Note: the whole entity moves, so a touch box (character_surface_component) on the same entity moves with it. To keep the box still, put the mesh on a child entity and place this there
# From outside: SetActive (stop / resume; stopping returns to the start pose), (entity).FindOrAddSpinBob
core_spin_bob_component<public> := class<final_super>(component):

    # Degrees turned per second. 0 means no spin. Default 90
    @editable_number(float):
        ToolTip := SpinBobSpinToolTip
        Categories := array{CoreLookCategory}
        MinValue := option{-3600.0}
        MaxValue := option{3600.0}
    SpinDegreesPerSecond<public><predicts>:float = 90.0
    # Bob distance (cm, each way). 0 means no bob. Default 0
    @editable_number(float):
        ToolTip := SpinBobHeightToolTip
        Categories := array{CoreLookCategory}
        MinValue := option{0.0}
        MaxValue := option{1000.0}
    BobHeightCm<public><predicts>:float = 0.0
    # Seconds for one up-and-down cycle. Default 2
    @editable_number(float):
        ToolTip := SpinBobSecondsToolTip
        Categories := array{CoreLookCategory}
        MinValue := option{0.1}
        MaxValue := option{60.0}
    BobSeconds<public><predicts>:float = 2.0

    var<private> Subscription:?cancelable = false
    var<private> Home<predicts>:transform = transform{}
    # Seconds it has been running
    var<private> Elapsed<predicts>:float = 0.0
    var<private> Active<predicts>:logic = true

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        set Home = Entity.GetGlobalTransform()
        if (SpinDegreesPerSecond <> 0.0 or BobHeightCm > 0.0):
            set Subscription = option{TickEvents.PrePhysics.Subscribe(OnTick)}

    OnEndSimulation<override>():void =
        if (Found := Subscription?):
            Found.Cancel()
        set Subscription = false
        (super:)OnEndSimulation()

    # Run (true) or stop (false; returns to the start position and rotation)
    SetActive<public>(Value:logic):void =
        set Active = Value
        if (not Value?):
            Entity.SetGlobalTransform(Home)

    OnTick<private>(DeltaTime:float)<predicts>:void =
        if (Active?):
            set Elapsed += DeltaTime
            Yaw := Home.Rotation.GetYawPitchRollDegrees()(0) + SpinDegreesPerSecond * Elapsed
            Bob := if (BobHeightCm > 0.0) then BobHeightCm * Sin(2.0 * PiFloat * Elapsed / BobSeconds) else 0.0
            Entity.SetGlobalTransform(transform{Translation := Home.Translation + vector3{Up := Bob}, Rotation := MakeRotationFromYawPitchRollDegrees(Yaw, 0.0, 0.0), Scale := Home.Scale})

# The spin-bob on InEntity. If it has none, adds one with the given values and returns it (one that is already there keeps its own values)
#   For logic components that want their entity to spin / bob without asking the level to place the visual part
(InEntity:entity).FindOrAddSpinBob<public>(SpinDegreesPerSecond:float, ?BobHeightCm:float = 0.0, ?BobSeconds:float = 2.0):core_spin_bob_component =
    if (Found := InEntity.GetComponent[core_spin_bob_component]):
        Found
    else:
        Made := core_spin_bob_component{Entity := InEntity, SpinDegreesPerSecond := SpinDegreesPerSecond, BobHeightCm := BobHeightCm, BobSeconds := BobSeconds}
        InEntity.AddComponents(array{Made})
        Made
