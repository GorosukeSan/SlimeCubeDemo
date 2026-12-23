# CharacterSystem

A System for "custom characters": entities driven from Verse without using the Fortnite character's movement. The body (`character_motor_component`) handles its own gravity, capsule sweep and grounding; walking, jumping, dashing, facing, input, reactions and conditions are added with components on the same entity or its descendants.

## Setup (placement)

| component | Where to place | What it does |
|---|---|---|
| `character_motor_component` | the custom character's entity (the parent of the visual mesh). To drive one per player, put that entity in a loadout prefab (LoadoutSystem's `loadout_component.Prefab`) | Every frame, adds gravity to the velocity (stronger while falling), sweeps the capsule and slides along surfaces hit (ceiling corners and low steps are corrected and passed), probes for ground and decides grounding (snaps to slopes and low steps). Knows nothing about input (`LockInput` locks the components' input) |
| `character_walk_component` (MoveKit) | the same entity as `character_motor_component` | Walks / runs by accelerating toward the input direction. Stops without input. Turnarounds accelerate harder |
| `character_jump_component` (MoveKit) | same | Jumps on input (coyote time, input buffering, air jumps, lower on release, a slight hang at the apex) |
| `character_dash_component` (MoveKit) | same | A short, sharp dash on input (fixed time / distance. Drops to walking speed when it ends. Cooldown, air dashes, energy) |
| `character_face_movement_component` (BodyKit) | same | Turns the entity's horizontal facing. Where it faces follows walk's side-input style (`Turn` = the movement direction, `Strafe` = the front of the walking direction, `TankTurn` = not turned (walk turns it)). `Turn` without walk |
| `character_owner_stasis_component` (BodyKit) | same | While running, pins the owner's Fortnite character in place with PutInStasis and hides it (the custom character moves independently. The Fortnite character is not moved) |
| `character_input_mapping_component` (BodyKit) | the custom character's entity or a descendant (where there is an owner) | Adds input mappings (`input_mapping`) to the owner and removes them when stopped |
| `character_action_trigger_component` (EventKit) | the custom character's entity or a descendant | Whenever the chosen action (landing, jump, ...) happens, sends an activation signal to `Targets` (this entity and its descendants if empty) |
| `character_motor_condition_component` (ConditionKit) | a descendant of the custom character's entity, directly under the entity of `ability_grant_condition_component` / `game_transition_component` / `condition_all` / `condition_any` | Satisfied while the body is in the chosen state (airborne, moving, ...) |
| `character_camera_component` (CameraExperimentalKit) | the same entity as `character_motor_component` | Makes the owner's view a camera following the custom character (experimental) |
| `character_surface_component` (SurfaceKit) | the entity of a platform, wall, gimmick or goal (the same entity as the mesh) | A box the custom character can "touch" or "step on" (derived from the entity's position, rotation and scale). Attaches `character_surface_tag` at start |
| `character_touch_component` (SurfaceKit) | the same entity as `character_motor_component` | Every frame, compares the body's box with nearby surface boxes and reports started touching / stopped touching / stepped on / stepped off |
| `character_ride_component` (SurfaceKit) | the same entity as `character_motor_component` | When the object the body stands on (the entity hit by the ground sweep) moves, moves the body by the same amount (riding MoverSystem's moving platforms). Inherits the platform's velocity when leaving. Neither `character_touch_component` nor the platform's `character_surface_component` is needed |
| `character_buff_component` (BuffKit) | wherever the activation signal arrives (a PickupSystem effect prefab, inside a loadout, a child of the body) | From the activation signal to the deactivation signal, stacks speed / jump / gravity multipliers onto the body (stacked ones multiply. Always removed when stopped) |
| `character_move_grant_component` (BuffKit) | same | From the activation signal to the deactivation signal, adds air jumps to the body and grants dash (dash's `RequiresGrant`) |
| `character_action_cell_component` (CellKit) | the same entity as `character_motor_component` | Action cells: the charge shared by air jump, boost (dash) and wall kick. Grants (`AddGrant`) add actions and cells; each use spends one. Single-use grants disappear when used up. While a timed grant (Refills) is attached, cells refill on landing |
| `character_action_cell_grant_component` (CellKit) | wherever the activation signal arrives (the root or a child of a PickupSystem effect prefab) | From the activation signal to the deactivation signal, adds a grant to the body's action cells (`Action`, `Cells`, `Refills`). When used up, sends `activation_finished_event` (ActivationSystem) upward; in an effect prefab, the effect ends |

The components that are part of a body (MoveKit, BodyKit's face / stasis, EventKit, ConditionKit, SurfaceKit's touch / ride, CellKit's `character_action_cell_component`, ClingKit, LookKit, the camera) find the body with `FindCharacterMotorAbove` (the same entity or an ancestor). BuffKit's components and CellKit's `character_action_cell_grant_component` use `FindEffectTargetMotor` (the body above -> the owner's body -> the body of the agent who caused the activation signal), so they also work inside an effect prefab that is not under the body. `character_input_mapping_component` only needs an owner, and `character_surface_component` is not part of a body.

Example: "give everyone a custom character that walks and jumps, and play a sound on landing" (to ride moving platforms, also add `character_ride_component` to the body. To know about touching / stepping on, also add `character_touch_component` to the body and `character_surface_component` to the platforms)
```
Loadout (loadout_component (LoadoutSystem), Prefab = the prefab below, ActiveOnBegin = true)

Prefab
└ Body (character_motor_component + character_walk_component + character_jump_component + character_owner_stasis_component)
  ├ Visuals (mesh)
  └ Landing (character_action_trigger_component, Action = Landed)
    └ Sound (device_audio_component (FNDeviceSystem))
```
The prefab is created under each player's slot, so that player becomes the body's owner. To use walking input (`MoveAction` or the 4 buttons), add a mapping holding those inputs to the owner with `character_input_mapping_component`. The default jump `Character.Jump` is part of Fortnite's `TraversalMapping`.

## Settings (@editable)
Body (`character_motor_component`)
- `RadiusCm : float = 40.0` — capsule radius (cm, 5..1000).
- `HeightCm : float = 180.0` — capsule height (cm, feet to head, 10..2000). The entity's position is the feet (bottom center).
- `GravityCmPerSecondSquared : float = 1960.0` — gravitational acceleration (cm/s^2, 0..20000).
- `MaxFallSpeedCmPerSecond : float = 4000.0` — maximum fall speed (cm/s).
- `MaxSlopeDegrees : float = 50.0` — maximum slope you can stand on (degrees, 0..89). Steeper surfaces slide as walls.
- `FallGravityMultiplier : float = 1.6` — multiplier on gravity while falling (vertical speed negative) (0.1..10). 1 is the same as rising (the previous behavior). Applies not only after a jump but also when walking off an edge or falling after a launch.
- `GroundProbeCm : float = 10.0` — distance to probe down from the feet for ground while falling from the air (cm, 0..200). Snaps if ground is within it.
- `GroundSnapCm : float = 20.0` — downward probe distance (cm, 0..200) for a body that was grounded and is moving along the ground (not leaving by a jump or launch). Snaps without floating when going down slopes or low steps. `GroundProbeCm` if smaller than it. 0 disables.
- `StepUpCm : float = 15.0` — maximum height (cm, 0..200) of a step corner the feet may hit and climb while grounded (not about to leave by a jump) and moving horizontally. For stairs. Not used in the air. 0 disables.
- `LedgeAssistCm : float = 0.0` — maximum height (cm, 0..200. Assist for a jump that fell slightly short) of a ledge corner the feet may hit and climb while falling in the air. 0 disables.
- `CornerCorrectionCm : float = 12.0` — maximum sideways shift (cm, 0..100) to keep rising when the head grazes the corner of a ceiling (downward-facing surface) while rising. Speed is not lost. Not used for walls. 0 disables.
- `MovingSpeedCmPerSecond : float = 10.0` — "moving" when the horizontal speed exceeds this.
- `AxisLock : character_axis_lock = None` — restricts movement to a plane. `Left` keeps the Left position where it was at start (or at `TeleportTo`) (side-scroller).
- `SpawnAtOwner : logic = true` — when on, moves to the owner's Fortnite character at start.

Walk (`character_walk_component`)
- `MoveAction : ?input_action(vector3) = false` — direction input. `ForwardAction` / `BackAction` / `LeftAction` / `RightAction : ?input_action(logic) = false` — 4 buttons. `SprintAction : ?input_action(logic) = false` — run while held. These three kinds of input and `SetMoveInput` from code are summed (length up to 1).
- `Space : character_walk_space = View` — what the walking direction is aligned to (View = the owner's view, World = the world, Facing = the character's facing, SideView = side-scroller. Side input moves along the world's forward / back).
- `MaxSpeedCmPerSecond : float = 600.0`, `AccelerationCmPerSecondSquared : float = 4000.0`, `BrakingCmPerSecondSquared : float = 5000.0`.
- `SprintMultiplier : float = 1.6` — multiplier while running (1..10).
- `TurnAroundMultiplier : float = 2.0` — multiplier on acceleration on a ground turnaround (input direction more than 90 degrees from the current horizontal motion) (1..10). 1 is the same as normal acceleration. In the air, `AirTurnAroundMultiplier`.
- Air control (while the body is not grounded):
  - `AirControlRatio : float = 0.6` — multiplier on `AccelerationCmPerSecondSquared` when accelerating toward the input direction in the air (0..1. 0 gives no air control). By default 2400 cm/s^2 (about 0.25 s from 0 to 600 cm/s. A jump stays airborne about 0.8 s by default).
  - `AirBrakingRatio : float = 0.2` — multiplier on `BrakingCmPerSecondSquared` without input in the air (0..1. 0 gives no braking). By default 1000 cm/s^2 (about 0.6 s from 600 cm/s to 0. A short jump keeps momentum, a long jump nearly stops at the end).
  - `AirTurnAroundMultiplier : float = 2.0` — upper bound of the multiplier on air acceleration on an air turnaround (1..10. Instead of the ground's `TurnAroundMultiplier`). The more the input opposes the current motion, the more applies (1x at a right angle, this multiplier when fully opposed. No abrupt change at 90 degrees). By default 4800 cm/s^2 when fully opposed (about 0.25 s from 600 cm/s to 600 cm/s the other way. 0.6x the ground turnaround of 8000 cm/s^2 = consistent with `AirControlRatio`).
  - `KeepAirMomentum : logic = true` — when on, speed above the cap (walk / run speed) in the air (gained from knockback or a launch) is only bent toward the input direction, never reduced (reduced only when the input opposes it). Input never exceeds the cap. When off, approaches the input speed in the air too (reduced to the cap). Dash speed does not remain, because dash cuts it to the cap when it ends.
  - The velocity inherited from moving ground (the body's `GetInheritedVelocity`. SurfaceKit's `character_ride_component`) is not braked even without input (jumping keeps moving with the floor). It shrinks when opposed by input or hitting a wall, and the lost part does not come back (input in the same direction later does not restore it as a non-braked part).
  - While something else sets the velocity (the body's `IsMoveOverridden`: a `PushMoveOverride` hold such as a dash, or clinging), walk leaves the velocity alone (only records the input direction).
- `SideStyle : character_side_style = Turn` — what to do with side input (base value). `Turn` = move sideways, the body turns toward the movement (as before). `Strafe` = move sideways, but the body keeps facing the front of the walking direction (the view direction when `Space = View`) (crab walk. Turns toward the front while standing still too). `TankTurn` = no sideways movement, turns in place; forward / back move along the body's facing (`Space` is not used). While a modifier on the body (`character_modifier.SideStyle`, BuffKit) decides it, that takes precedence.
- `TankTurnDegreesPerSecond : float = 180.0` — with `TankTurn`, degrees turned per second by side input (0..3600).
- `SideStyleToggleAction : ?input_action(logic) = false` — button that toggles the base between `SideStyle` and `ToggleSideStyle` on each press (empty if unused). `ToggleSideStyle : character_side_style = Strafe` — the style to toggle to.

Jump (`character_jump_component`)
- `JumpAction : input_action(logic) = Character.Jump`.
- `JumpSpeedCmPerSecond : float = 900.0` — upward speed at the moment of jumping. `AirJumps : int = 0` — number of jumps in the air (1 for a double jump).
- `CoyoteSeconds : float = 0.12` — seconds after walking off the ground during which a jump still counts as a ground jump (0 disables). Not available after leaving by your own jump. A coyote-time jump does not consume air jumps.
- `BufferSeconds : float = 0.12` — seconds to remember a jump pressed before landing and jump at the moment of landing (0 disables. Even at 0, presses since the previous frame are used). With air jumps remaining, the press becomes an air jump instead (not buffered).
- `ReleaseCutRatio : float = 0.5` — multiplier on the upward speed when released while rising after a jump (1 leaves it unchanged). Once per jump, not after starting to fall.
- `ApexSpeedThresholdCmPerSecond : float = 150.0` — apex hang: while held after a jump and the vertical speed (absolute) in the air is below this, gravity is weakened (cm/s, 0..5000). 0 disables.
- `ApexGravityMultiplier : float = 0.5` — gravity multiplier during the apex hang (0..1. Used instead of the body's `FallGravityMultiplier`). 1 does not weaken.

Dash (`character_dash_component`)
- `DashAction : ?input_action(logic) = false` — if empty, only `Dash` from code dashes.
- `DashSpeedCmPerSecond : float = 2200.0`, `DurationSeconds : float = 0.18` (distance = speed x time = 396 cm by default. Independent of frame length), `CooldownSeconds : float = 0.8` (counted from the moment of dashing), `AirDashes : int = 1` (dashes allowed in the air. Restored on landing).
- `DashEndSpeedRatio : float = 1.0` — when the dash ends, the speed along the dash direction is cut to "walk's speed cap (`GetSpeedCapCmPerSecond`: `MaxSpeedCmPerSecond` x the modifiers' speed multiplier, excluding the run button) x this" (0..2. 0 stops on the spot). The sideways speed is removed. Without walk, 600 cm/s is taken as the walking speed.
- `DashGravityScale : float = 0.0` — multiplier on gravity during the dash (0..1. 0 keeps the height of an air dash). Applied with the body's `ScaleGravityThisFrame` (`SetGravityScale` is untouched).
- Sequence (default values): at 0 s pick the direction (walk's input direction -> current horizontal motion -> body facing. The `AxisLock` axis is removed), set the horizontal velocity to 2200 cm/s, zero the vertical speed in the air -> for 0.18 s the same speed every frame (gravity x0, walk leaves the velocity alone) -> at the end cut the speed along the dash direction to 600 cm/s (the walking speed cap) -> the next dash is available 0.8 s after dashing. Jumping (`Jumped` / `AirJumped`) or `LockInput` mid-dash ends it on the spot and cuts the speed the same way (no jumping at dash speed). At the moment of dashing, the velocity inherited from moving ground (`GetInheritedVelocity`) is cleared.
- `EnergyCost : float = 0.0` — energy spent per dash (0 spends none). Paid from the `energy_component` found by `FindEnergyAbove` (EnergySystem); cannot dash without enough.

BodyKit
- `character_face_movement_component.TurnSpeedDegreesPerSecond : float = 720.0` — degrees turned per second (0 faces instantly). Both `Turn` and `Strafe` turn at this speed (`TankTurn` uses walk's `TankTurnDegreesPerSecond`).
- `character_face_movement_component.AirFacesInput : logic = true` — when on, with `Turn`, in the air turns toward walk's input direction (`GetInputDirection`) instead of the movement direction (unchanged without input. Does not turn toward momentum inherited from a moving floor or a knockback direction). When off, toward the movement direction in the air too (the previous behavior). On the ground, the movement direction either way.
- `character_owner_stasis_component` — no settings (only pins and hides. There is no follow setting: the custom character has all its physics, collision and movement of its own).
- `character_input_mapping_component.Mapping : ?input_mapping = false` / `SecondMapping : ?input_mapping = false` — mappings to add (up to 2. Asset arrays cannot be written through MCP, so one field each. For 3 or more, put another of this component on a child entity). `RemoveOnEnd : logic = true` — removed when stopped (turn it off for Fortnite mappings such as `TraversalMapping`).

EventKit / ConditionKit
- `character_action_trigger_component.Action : character_action = Landed` — what to watch for. `Targets : []entity = array{}` — entities to send the activation signal to (this entity and its descendants if empty). `CooldownSeconds : float = 0.0` — seconds to ignore further occurrences.
- `character_motor_condition_component.State : character_motor_state = Airborne` — state to satisfy.

- `RequiresGrant : logic = false` — when on, dashing is possible only while a modifier "granting dash" (`character_modifier.GrantsDash`. BuffKit's `character_move_grant_component.GrantsDash`) is stacked on the body (a pickup ability).

BuffKit (which body it affects: the body on this entity or an ancestor -> the owner's body -> the body of the agent in an activation signal that says who triggered it)
- `character_buff_component.SpeedMultiplier : float = 1.0` (on walk's top speed), `JumpMultiplier : float = 1.0` (on the jump speed. Height roughly squares), `GravityMultiplier : float = 1.0` (on gravity), `ActiveOnBegin : logic = false` (when on, from start). All 0..10.
- `character_buff_component.OverrideSideStyle : logic = false` — when on, sets walk's side-input style to `SideStyle : character_side_style = Strafe` while stacked (an effect that switches to crab walk or turning in place on pickup. No code needed inside a PickupSystem effect prefab). With several stacked, the last one wins; when all are removed, walk's base returns.
- `character_move_grant_component.ExtraAirJumps : int = 1` (added to the air jumps. Usable right away when gained in the air), `GrantsDash : logic = false`, `GrantsCling : logic = false` (lets ClingKit's `character_cling_component` with `RequiresGrant` cling), `ActiveOnBegin : logic = false`.

SurfaceKit
- `character_surface_component.SizeCm : vector3 = vector3{}` — box size (cm). Used if all components are above 0, ignoring the entity's scale. `MeshSizeCm : float = 100.0` — the edge length multiplied by the entity's scale (Scale) when `SizeCm` is not used (100 for a 100 cm cube mesh). `PivotAtBottom : logic = true` — the entity's position is the center of the box's bottom face (off: the center of the box).
- `character_touch_component.TouchMarginCm : float = 8.0` — margin added to the body's box (the body stops 2 cm short of surfaces, so make it larger than that). `StandToleranceCm : float = 15.0` — "standing on" when the feet are within this distance of the surface's top face. `SearchRadiusCm : float = 3000.0` — only surfaces within this distance of the feet are candidates. `RefreshSeconds : float = 0.5` — interval for refreshing the candidates.
- `character_ride_component.MaxCarryCm : float = 300.0` — does not follow a floor that moved more than this in one frame (so a warp / reset does not drag the body along). `FollowYaw : logic = true` — when the floor turns in yaw, the body's position is also rotated around the floor's position (the entity's origin) by the same amount (the body's facing is unchanged. E.g. a platform turned by MoverSystem's `mover_spline_route_component.FaceTravelDirection`). When off, only the floor's positional motion is added.
- `character_ride_component.GraceSeconds : float = 0.1` — if grounding drops for a moment while the same floor is still within 50 cm below the feet, keeps carrying as if riding for up to this many seconds (0..2. Not used when leaving upward (jump)). 0 disables.
- `character_ride_component.InheritVelocity : logic = true` — when on, when leaving a moving floor (jump, falling off the edge, `GraceSeconds` elapsed), adds the floor's velocity (excluding downward speed. For a rotating floor, the speed at the feet) to the body's velocity (walk does not brake this part in the air). When landing from the air, removes from the body's horizontal velocity the part along the floor's direction of motion, up to the floor's speed (no sliding when jumping and landing back on the same floor. Landing on a stopped floor has nothing to remove, so the body moves with the floor from the moment of landing). When off, nothing is added or removed.

CameraExperimentalKit (`character_camera_component`)
- `Projection : character_camera_projection = Perspective`, `OffsetCm : vector3 = vector3{Forward := -600.0, Up := 250.0}` (offset from the feet), `YawDegrees : float = 0.0`, `PitchDegrees : float = -15.0` (negative looks down), `FieldOfViewDegrees : float = 90.0` (horizontal field of view for Perspective), `OrthographicWidthCm : float = 3000.0` (length across the screen width for Orthographic), `Priority : int = 10`.
- `Rig : character_camera_rig = Orbit` — `Orbit`: the owner turns the camera around the character with the view input; `Fixed`: the camera follows at `OffsetCm` / `YawDegrees` / `PitchDegrees`.
- Orbit rig: `OrbitDistanceCm : float = 600.0` (distance from the orbit center), `OrbitHeightCm : float = 150.0` (height of the orbit center above the feet), `OrbitCollision : logic = false` / `OrbitCollisionRadiusCm : float = 0.0` (the engine's camera collision and its probe radius; 0 = engine default), `OrbitAvoidWalls : logic = false` / `OrbitMinDistanceCm : float = 120.0` (wall avoidance done in Verse and the nearest it may come), `CutToOtherCameras : logic = false` (cut instead of blending when the view changes to / from other cameras).

## Events
- `character_action_event` (scene_event, SendUp): `Trigger : character_action_trigger_component`, `Action : character_action`. From the `character_action_trigger_component` entity to the root. Not consumed.
- Activation signals: `character_action_trigger_component` sends `SendActivatedBy(owner)` (`activated_by_agent_event`) to `Targets` if there is an owner, otherwise `SendActivated`.
- `character_motor_component.PreMoveEvent : listenable(float)` — every frame before moving (seconds since the previous frame). Movement components call `AddVelocity` / `SetVelocity` here.
- `character_motor_component.PostMoveEvent : listenable(float)` — every frame after moving. Used by components that read the position and follow it (facing, conditions).
- `character_motor_component.ActionEvent : listenable(character_action)` — arrives whenever something happens. `Landed` / `LeftGround` / `StartedMoving` / `StoppedMoving` / `HitWall` are reported by the body, `Jumped` / `AirJumped` / `WallKicked` by jump, `Dashed` by dash, `ClingStart` / `ClingEnd` by ClingKit's `character_cling_component` (through `ReportAction`).
- `character_motor_component.LandedEvent : listenable(float)` — arrives whenever the body lands from the air, with the downward speed at that moment (cm/s, 0 or more). Right after `Landed` on `ActionEvent` (a handler of `Landed` can read the same value with `GetLastLandingSpeed`). For landing squash, dust, sound volume (the body has no visuals). Also arrives when step correction climbs onto a ledge.
- `character_walk_component.SideStyleChangedEvent : listenable(character_side_style)` — arrives with the new style whenever the current side-input style (`GetSideStyle`) changes. Immediately for `SetSideStyle`, `SwitchSideStyle` and the toggle button; before the next frame's move when a modifier on the body is added or removed (walk compares every frame). The style at start does not arrive (read it with `GetSideStyle`).
- `character_action_trigger_component.TriggeredEvent : listenable(character_action)` — whenever `Action` happens (except those ignored by `CooldownSeconds`).
- `character_motor_condition_component` sends `condition_changed_event` upward (ConditionSystem). Checks the state every frame after the body moves, and only when it changes.
- `character_surface_contact_event` (scene_event, SendUp): `Surface : character_surface_component`, `Motor : character_motor_component`, `Agent : ?agent` (the body's owner), `Contact : character_surface_contact` (`Touched` / `Untouched` / `SteppedOn` / `SteppedOff`). From the surface entity to the root. Sent by `character_touch_component`. Not consumed.
- `character_touch_component.ContactEvent : listenable(tuple(character_surface_component, character_surface_contact))` — on the body's side. (that surface, contact kind) whenever the contact changes. Order: stepped off -> stopped touching -> started touching -> stepped on.
- `character_surface_component.ContactEvent : listenable(tuple(character_motor_component, character_surface_contact))` — on the surface's side. The same notification arrives as (that body, contact kind). Gimmicks subscribe to this.

## Tags
- `character_modified_tag` (subclass of `player_state_tag`, abstract) and its subclasses `character_speed_modified_tag` / `character_jump_modified_tag` / `character_gravity_modified_tag` (a `character_buff_component` with a multiplier other than 1) / `character_air_jumps_added_tag` / `character_dash_granted_tag` / `character_cling_granted_tag` (`character_move_grant_component` with `ExtraAirJumps` / `GrantsDash` / `GrantsCling`) / `character_side_style_modified_tag` (a `character_buff_component` with `OverrideSideStyle`) — on the body's owner while stacked (stacking attaches two or more of the same type).
- `custom_character_tag` (subclass of `player_state_tag`) — a `character_motor_component` with an owner attaches it to the owner (agent) while running and removes it when stopped.
- `character_surface_tag` (an entity role tag. Subclass of `tag`) — `character_surface_component` attaches it to its own entity at start and removes it when stopped. `character_touch_component` finds surfaces by this tag (`SetSearchRoot` narrows the search).

## Owner
A body placed under a player's slot (inside a loadout, etc.) gets an owner (`FindOwningPlayer`) and becomes that player's character. The owner is decided once, in `OnBeginSimulation`.
- `character_motor_component`: attaches `custom_character_tag` to the owner. With `SpawnAtOwner`, moves to the owner's Fortnite character. Does not collide with the owner's Fortnite character. Physics runs without an owner too (the tests use this form).
- walk / jump / dash: read the owner's input (`AwaitPlayerInput`). Without an owner no input is received, but `SetMoveInput` / `Jump` / `Dash` work from code. walk's `Space = View` is the owner's view direction.
- `character_owner_stasis_component`, `character_camera_component`, `character_input_mapping_component`: do nothing without an owner (camera and input_mapping log to the output log).
- `character_action_trigger_component`: with an owner, the activation signal says that player triggered it (readable with `FindActivatingAgent`).
- `Entity.FindCharacterMotorFor[Agent]`: finds that player's slot via the scope's `player_manager_component` and returns the body under it whose owner is that player.

## Public API
```verse
character_action<public> := enum:
    Jumped
    AirJumped
    WallKicked                                                         # kicked off a wall in the air (jump, through CellKit's WallKick cell)
    Dashed
    Landed
    LeftGround
    StartedMoving
    StoppedMoving
    HitWall
    ClingStart                                                         # clung to a wall or ceiling (ClingKit)
    ClingEnd                                                           # left the wall or ceiling (ClingKit)

character_cling_surface<public> := enum:                               # what the body clings to (decided by ClingKit, remembered by the body)
    Wall
    Ceiling

character_motor_state<public> := enum:
    Grounded
    Airborne
    Rising
    Falling
    Moving
    Still
    Clinging                                                           # clinging to a wall or ceiling (also Airborne)

character_axis_lock<public> := enum:
    None
    Left
    Forward

character_side_style<public> := enum:                                  # what to do with side input (held by walk, read by face)
    Turn                                                               # move sideways, the body turns toward the movement (default)
    Strafe                                                             # move sideways, the body keeps facing the front of the walking direction (crab walk)
    TankTurn                                                           # side input turns in place, forward / back move along the body's facing

custom_character_tag<public> := class(player_state_tag):

character_motor_component<public> := class<final_super>(component):
    RadiusCm<public>:float
    HeightCm<public>:float
    GravityCmPerSecondSquared<public>:float
    MaxFallSpeedCmPerSecond<public>:float
    FallGravityMultiplier<public>:float                                     # gravity multiplier while falling
    MaxSlopeDegrees<public>:float
    GroundProbeCm<public>:float
    GroundSnapCm<public>:float                                              # downward probe distance while moving along the ground
    StepUpCm<public>:float                                                  # maximum step height to climb (only while grounded)
    LedgeAssistCm<public>:float                                             # maximum ledge height to climb while falling in the air (0 disables)
    CornerCorrectionCm<public>:float                                        # maximum sideways shift at a ceiling corner
    MovingSpeedCmPerSecond<public>:float
    AxisLock<public>:character_axis_lock
    SpawnAtOwner<public>:logic
    PreMoveEvent<public><final>:listenable(float)
    PostMoveEvent<public><final>:listenable(float)
    ActionEvent<public><final>:listenable(character_action)
    LandedEvent<public><final>:listenable(float)                            # downward speed at the moment of landing (cm/s)
    FindOwner<public>()<decides><transacts>:player                          # the owner. Fails where there is no owner
    GetVelocity<public>()<transacts>:vector3                               # cm/s, world space
    SetVelocity<public>(NewVelocity:vector3):void
    AddVelocity<public>(Delta:vector3):void
    IsGrounded<public>()<decides><transacts>:void
    IsInState<public>(State:character_motor_state)<decides><transacts>:void
    GetGroundNormal<public>()<transacts>:vector3                           # the last ground stood on when not grounded
    FindGroundEntity<public>()<decides><transacts>:entity                    # the object stood on (entity hit by the ground sweep). Fails when not grounded
    GetGroundVelocity<public>()<transacts>:vector3                         # velocity of the ground carrying the body (set by character_ride_component. 0 without it)
    GetInheritedVelocity<public>()<transacts>:vector3                      # velocity inherited when leaving moving ground (world space; 0 on landing)
    GetBodyInheritedVelocity<public>()<transacts>:vector3                  # the same in body space
    SetGravityScale<public>(Scale:float):void                              # 1.0 for the default, 0 for zero gravity
    GetGravityScale<public>()<transacts>:float
    ScaleGravityThisFrame<public>(Multiplier:float):void                   # multiplies this frame's gravity only (call inside PreMoveEvent. Resets to 1 every frame)
    GetLastLandingSpeed<public>()<transacts>:float                         # downward speed at the last landing (cm/s)
    LockInput<public>()<transacts>:cancelable                              # locks the components' input. Remove with Cancel on the returned cancelable (stackable)
    IsInputLocked<public>()<decides><transacts>:void                       # succeeds if at least one LockInput is active
    TeleportTo<public>(Position:vector3):void                              # moves the feet to Position without checking collisions. Velocity unchanged
    ReportAction<public>(Action:character_action):void                     # delivers to ActionEvent (from your own movement components)
    AddModifier<public>(Modifier:character_modifier)<transacts>:cancelable  # stacks a modifier onto the body. Remove with Cancel on the returned cancelable
    GetModifierCount<public>()<transacts>:int
    GetSpeedMultiplier<public>()<transacts>:float                          # product of the stacked modifiers (1 if none)
    GetJumpMultiplier<public>()<transacts>:float
    GetGravityMultiplier<public>()<transacts>:float                        # applied separately from SetGravityScale
    GetExtraAirJumps<public>()<transacts>:int                              # sum (0 if none)
    IsDashGranted<public>()<decides><transacts>:void                       # succeeds if at least one GrantsDash modifier
    IsClingGranted<public>()<decides><transacts>:void                      # succeeds if at least one GrantsCling modifier
    IsClinging<public>()<decides><transacts>:void                          # clinging to a wall or ceiling (ClingKit)
    FindClingSurface<public>()<decides><transacts>:character_cling_surface # Wall / Ceiling. Fails while not clinging
    GetClingNormal<public>()<transacts>:vector3                            # normal of the surface clung to (world space; GetBodyClingNormal in body space)
    FindSideStyleOverride<public>()<decides><transacts>:character_side_style  # the last added modifier with a SideStyle. Fails if none

character_modifier<public> := struct:
    SpeedMultiplier<public>:float = 1.0
    JumpMultiplier<public>:float = 1.0
    GravityMultiplier<public>:float = 1.0
    ExtraAirJumps<public>:int = 0
    GrantsDash<public>:logic = false
    GrantsCling<public>:logic = false                                     # ClingKit's character_cling_component (RequiresGrant on) may cling while stacked
    SideStyle<public>:?character_side_style = false                       # walk's side-input style while stacked (the last one added wins)

(InEntity:entity).FindCharacterMotorFor<public>(Agent:agent)<decides><transacts>:character_motor_component
(InEntity:entity).FindCharacterMotorAbove<public>()<decides><transacts>:character_motor_component   # InEntity or an ancestor
(Context:entity).FindEffectTargetMotor<public>(Activator:?agent)<decides><transacts>:character_motor_component   # the body above -> the owner's body -> Activator's body (BuffKit / CellKit grants)
StepVectorToward<public>(Current:vector3, Target:vector3, MaxStep:float)<transacts>:vector3          # Current moved toward Target by at most MaxStep

# MoveKit
character_walk_space<public> := enum:
    View
    World
    Facing
    SideView

character_walk_component<public> := class<final_super>(component):
    MoveAction<public>:?input_action(vector3)
    ForwardAction<public>:?input_action(logic)
    BackAction<public>:?input_action(logic)
    LeftAction<public>:?input_action(logic)
    RightAction<public>:?input_action(logic)
    SprintAction<public>:?input_action(logic)
    Space<public>:character_walk_space
    MaxSpeedCmPerSecond<public>:float
    AccelerationCmPerSecondSquared<public>:float
    BrakingCmPerSecondSquared<public>:float
    AirControlRatio<public>:float                                          # multiplier on air acceleration
    AirBrakingRatio<public>:float                                          # multiplier on braking without input in the air
    AirTurnAroundMultiplier<public>:float                                  # multiplier on acceleration on an air turnaround
    KeepAirMomentum<public>:logic                                          # do not reduce speed above the cap in the air
    SprintMultiplier<public>:float
    TurnAroundMultiplier<public>:float                                     # multiplier on acceleration on a ground turnaround
    SideStyle<public>:character_side_style
    TankTurnDegreesPerSecond<public>:float
    SideStyleToggleAction<public>:?input_action(logic)
    ToggleSideStyle<public>:character_side_style
    SideStyleChangedEvent<public><final>:listenable(character_side_style)  # whenever the current style changes (the new style)
    SetMoveInput<public>(Input:vector3):void                               # Forward = forward, Left = left. Stays until the next call
    GetSideStyle<public>()<transacts>:character_side_style                 # current style (the modifier on the body if any, otherwise the base)
    GetBaseSideStyle<public>()<transacts>:character_side_style             # base (changed by SetSideStyle / toggle. SideStyle if unchanged)
    SetSideStyle<public>(Style:character_side_style):void                  # changes the base (while a modifier decides, takes effect once it is removed)
    SwitchSideStyle<public>():void                                         # toggles the base between SideStyle and ToggleSideStyle (same as the button)
    GetWalkBasis<public>()<transacts>:tuple(vector3, vector3)              # (forward, left) of the current walking direction. Body facing with TankTurn; forward is vector3{} in SideView
    GetWalkFront<public>()<transacts>:vector3                              # the forward of GetWalkBasis (where face turns with Strafe)
    GetRawMoveAxis<public>()<transacts>:vector3                            # diagnostics: the raw value of MoveAction
    GetInputDirection<public>()<transacts>:vector3                         # input direction of the last frame (body space, across the body's up. Length 0..1. 0 while locked)
    GetMoveInput<public>()<transacts>:vector3                              # input of the last frame before it is turned into a direction (Forward = forward, Left = left. Length 0..1)
    GetSpeedCapCmPerSecond<public>()<transacts>:float                      # MaxSpeedCmPerSecond x the body's speed multiplier (the run button not included). dash cuts to this
    FindViewOverride<public>()<decides><transacts>:vector3                 # the direction set with SetViewOverride. Fails when none is set

(Motor:character_motor_component).FindCharacterWalk<public>()<decides><transacts>:character_walk_component  # the body's walk (on the body entity, otherwise a descendant)

character_jump_component<public> := class<final_super>(component):
    JumpAction<public>:input_action(logic)
    JumpSpeedCmPerSecond<public>:float
    AirJumps<public>:int
    CoyoteSeconds<public>:float
    BufferSeconds<public>:float
    ReleaseCutRatio<public>:float
    ApexSpeedThresholdCmPerSecond<public>:float                            # speed range of the apex hang (0 disables)
    ApexGravityMultiplier<public>:float                                    # gravity multiplier during the apex hang
    Jump<public>():logic                                                   # jump without input. false if it cannot. Counted as held until ReleaseJump or landing
    ReleaseJump<public>():void                                             # release the jump from code (height control if still rising)

character_dash_component<public> := class<final_super>(component):
    DashAction<public>:?input_action(logic)
    DashSpeedCmPerSecond<public>:float
    DurationSeconds<public>:float
    DashEndSpeedRatio<public>:float                                        # fraction of the walking speed cap to cut to at the end
    DashGravityScale<public>:float                                         # gravity multiplier during the dash
    CooldownSeconds<public>:float
    AirDashes<public>:int
    EnergyCost<public>:float
    RequiresGrant<public>:logic
    IsDashing<public>()<decides><transacts>:void
    Dash<public>():logic                                                   # false if on cooldown, out of air dashes or energy

character_wall_slide_condition<public> := enum:                            # when a body may slide slowly down a wall
    Always
    WallKickAvailable                                                      # only while the action cells can use WallKick
    ClingGranted                                                           # only while the body may cling
    WallKickOrCling

character_wall_slide_component<public> := class<final_super>(component):   # falls slowly while pushing into a wall in the air
    Condition<public>:character_wall_slide_condition                       # default WallKickOrCling
    SlideGravityScale<public>:float                                        # gravity multiplier while sliding (default 0.3)
    MaxSlideSpeedCmPerSecond<public>:float                                 # fall speed cap while sliding (default 280)
    ContactGraceSeconds<public>:float                                      # keeps sliding this long after the wall contact stops (default 0.12)
    SlidingChangedEvent<public><final>:listenable(logic)                   # true when the slide starts, false when it ends
    IsSliding<public>()<decides><transacts>:void

# character_crouch_component and character_swing_component (MoveKit): see "Crouch, body height, rope swing and camera walls" below
# character_cling_component (ClingKit): see ClingKit/README.md. character_squash_stretch_component (LookKit): see LookKit/README.md

# BodyKit
character_face_movement_component<public> := class<final_super>(component):
    TurnSpeedDegreesPerSecond<public>:float
    AirFacesInput<public>:logic                                            # with Turn, face the input direction in the air

character_owner_stasis_component<public> := class<final_super>(component):
    FindParkedCharacter<public>()<decides><transacts>:fort_character   # the Fortnite character currently pinned

character_input_mapping_component<public> := class<final_super>(component):
    Mapping<public>:?input_mapping
    SecondMapping<public>:?input_mapping
    RemoveOnEnd<public>:logic

# EventKit
character_action_event<public> := class(scene_event):
    Trigger<public>:character_action_trigger_component
    Action<public>:character_action

character_action_trigger_component<public> := class<final_super>(component):
    Action<public>:character_action
    Targets<public>:[]entity
    CooldownSeconds<public>:float
    TriggeredEvent<public><final>:listenable(character_action)

# ConditionKit
character_motor_condition_component<public> := class<final_super>(condition_component):
    State<public>:character_motor_state

# SurfaceKit
character_surface_contact<public> := enum:
    Touched
    Untouched
    SteppedOn
    SteppedOff

character_surface_box<public> := struct<computes>:
    MinCm<public>:vector3
    MaxCm<public>:vector3

character_surface_contact_event<public> := class(scene_event):
    Surface<public>:character_surface_component
    Motor<public>:character_motor_component
    Agent<public>:?agent
    Contact<public>:character_surface_contact

character_surface_tag<public> := class(tag):

character_surface_component<public> := class<final_super>(component):
    SizeCm<public>:vector3
    MeshSizeCm<public>:float
    PivotAtBottom<public>:logic
    ContactEvent<public><final>:listenable(tuple(character_motor_component, character_surface_contact))
    GetBox<public>()<transacts>:character_surface_box                     # world-axis-aligned box (a rotated surface becomes its enclosing box)
    SetActive<public>(Value:logic):void                                    # not touchable while false (collision and visuals unchanged)
    IsActive<public>()<decides><transacts>:void

character_touch_component<public> := class<final_super>(component):
    TouchMarginCm<public>:float
    StandToleranceCm<public>:float
    SearchRadiusCm<public>:float
    RefreshSeconds<public>:float
    ContactEvent<public><final>:listenable(tuple(character_surface_component, character_surface_contact))
    SetSearchRoot<public>(Root:?entity):void                               # narrows the surface search to descendants of Root (false for the world)
    GetTouchingSurfaces<public>()<transacts>:[]character_surface_component
    IsTouching<public>(Surface:character_surface_component)<decides><transacts>:void
    FindStandingSurface<public>()<decides><transacts>:character_surface_component

character_ride_component<public> := class<final_super>(component):
    MaxCarryCm<public>:float
    FollowYaw<public>:logic
    GraceSeconds<public>:float                                             # seconds to keep carrying after grounding drops for a moment
    InheritVelocity<public>:logic                                          # inherit the floor's velocity on leaving, remove it on landing
    FindRidingEntity<public>()<decides><transacts>:entity                  # the object currently ridden
    GetRideVelocity<public>()<transacts>:vector3                           # its velocity (0 if not riding)

# BuffKit
character_modified_tag<public> := class<abstract>(player_state_tag):
character_speed_modified_tag<public> := class(character_modified_tag):
character_jump_modified_tag<public> := class(character_modified_tag):
character_gravity_modified_tag<public> := class(character_modified_tag):
character_air_jumps_added_tag<public> := class(character_modified_tag):
character_dash_granted_tag<public> := class(character_modified_tag):
character_side_style_modified_tag<public> := class(character_modified_tag):
character_cling_granted_tag<public> := class(character_modified_tag):

character_buff_component<public> := class<final_super>(component):
    SpeedMultiplier<public>:float
    JumpMultiplier<public>:float
    GravityMultiplier<public>:float
    OverrideSideStyle<public>:logic
    SideStyle<public>:character_side_style
    ActiveOnBegin<public>:logic
    Apply<public>(Activator:?agent):void
    Remove<public>():void
    IsApplied<public>()<decides><transacts>:void

character_move_grant_component<public> := class<final_super>(component):
    ExtraAirJumps<public>:int
    GrantsDash<public>:logic
    GrantsCling<public>:logic
    ActiveOnBegin<public>:logic
    Apply<public>(Activator:?agent):void
    Remove<public>():void
    IsApplied<public>()<decides><transacts>:void

# CellKit (action cells: the charge shared by air jump, dash and wall kick)
character_cell_action<public> := enum:
    AirJump
    Dash
    WallKick

character_cell_grant<public> := class<unique><internal>:                   # one grant, returned by AddGrant
    Action<public>:character_cell_action
    Cells<public>:int
    Refills<public>:logic
    ExhaustedEvent<public><final>:listenable(tuple())                      # the cells are used up and the grant is gone (grants without Refills)
    IsActive<public>()<decides><transacts>:void

character_action_cell_component<public> := class<final_super>(component):  # on the body
    MaxCells<public>:int
    RefillOnCling<public>:logic
    ChangedEvent<public><final>:listenable(tuple())
    SpentEvent<public><final>:listenable(character_cell_action)
    AddGrant<public>(Action:character_cell_action, Cells:int, Refills:logic):character_cell_grant
    RemoveGrant<public>(Grant:character_cell_grant):void
    GetCapacity<public>()<transacts>:int
    GetCells<public>()<transacts>:int
    GetSingleUseCells<public>()<transacts>:int
    HasAction<public>(Action:character_cell_action)<decides><transacts>:void
    CanUse<public>(Action:character_cell_action)<decides><transacts>:void  # the action is granted and a cell is left
    TrySpend<public>(Action:character_cell_action):logic                   # spends one cell. true if it did
    Refill<public>():void

character_action_cell_grant_component<public> := class<final_super>(component):   # adds a grant from the activation signal to the deactivation signal
    Action<public>:character_cell_action
    Cells<public>:int
    Refills<public>:logic
    ActiveOnBegin<public>:logic
    Apply<public>(Activator:?agent):void
    Remove<public>():void
    IsApplied<public>()<decides><transacts>:void

# CameraExperimentalKit
character_camera_projection<public> := enum:
    Perspective
    Orthographic

character_camera_rig<public> := enum:
    Orbit                                                # the owner turns the camera around the character with the view input
    Fixed                                                # follows at OffsetCm / YawDegrees / PitchDegrees

# Adds a camera to Agent's camera_director_component. Cancel the result to remove it. Fails when no director is found or the camera cannot be added
(Agent:agent).AddCameraToDirector<public>(Lens:camera_component, Priority:int)<decides><transacts>:cancelable

character_camera_component<public> := class<final_super>(component):
    Rig<public>:character_camera_rig
    OrbitDistanceCm<public>:float                        # Orbit: distance from the orbit center
    OrbitHeightCm<public>:float                          # Orbit: height of the orbit center above the feet
    OrbitCollision<public>:logic                         # Orbit: the engine's camera collision
    OrbitCollisionRadiusCm<public>:float                 # its probe radius (0 = engine default)
    OrbitAvoidWalls<public>:logic                        # Orbit: wall avoidance done in Verse (a sphere sweep from the orbit center every frame)
    OrbitMinDistanceCm<public>:float                     # the nearest the wall avoidance brings the camera
    CutToOtherCameras<public>:logic                      # cut instead of blending to / from other cameras (perspective only)
    PushOtherCameraView<public>():cancelable             # another camera takes the view until canceled
    FindCameraEntity<public>()<decides><transacts>:entity   # the camera entity. Fails before it is created
    HasOrbit<public>()<decides><transacts>:void          # the orbit modifier is on the camera
    Projection<public>:character_camera_projection
    OffsetCm<public>:vector3
    YawDegrees<public>:float
    PitchDegrees<public>:float
    FieldOfViewDegrees<public>:float
    OrthographicWidthCm<public>:float
    Priority<public>:int

# A camera orbiting a chosen point (not a component. Overview map, looking over the stage, etc.)
MakePlayerOrbitCamera<public>(Player:player, ?FieldOfViewDegrees:float = 60.0, ?Priority:int = 100, ?MinPitchDegrees:float = -89.0, ?MaxPitchDegrees:float = 89.0):player_orbit_camera
player_orbit_camera<public> := class<internal>:
    Player<public>:player
    FieldOfViewDegrees<public>:float                     # horizontal field of view at 16:9 (degrees)
    Priority<public>:int
    MinPitchDegrees<public>:float
    MaxPitchDegrees<public>:float
    Attach<public>(Parent:entity)<suspends>:logic        # creates a camera as a child of Parent and adds it to Player's camera_director_component one frame later. true if added
    Detach<public>():void                                # removes and destroys it (back to the previous camera)
    IsAttached<public>()<decides><transacts>:void
    SetOrbit<public>(Pivot:vector3, YawDegrees:float, PitchDegrees:float, DistanceCm:float):void   # Yaw turns left seen from above (0 = Forward), Pitch negative looks down
    RotateBy<public>(DeltaYawDegrees:float, DeltaPitchDegrees:float):void
    SetDistance<public>(DistanceCm:float):void
    GetPivot / GetYawDegrees / GetPitchDegrees / GetDistanceCm / GetRotation / GetTransform   # feed GetTransform to WidgetSystem PointerKit's MakeScreenProjectionInView to convert world positions to screen ratios
    FitDistanceCm<public>(Points:[]vector3, ?MarginRatio:float = 1.1, ?AspectRatio:float = 16:9, ?MinDistanceCm:float = 100.0)<transacts>:float   # the distance at which all Points are visible with the current rotation
```

## Up direction and body space (2026-11-11)

The body has its own "up". By default it is world up; `PushUpDirection(Up)` turns the whole body so that `Up` is its up until the returned
`cancelable` is canceled (calls stack, the last one wins, and with none left the body returns to world up). Gravity pulls the other way, the
capsule stands along it, "ground" is whatever faces it, jump goes along it, walk / dash / cling work on the plane across it, and the entity
(with the visual children) is rotated with it. A gravity zone is one `PushUpDirection` per body inside.

Everything the body and the kits compute is in **body space** (`Up` = the body's up). With the default up, body space equals world space.

```
    PushUpDirection<public>(Up:vector3)<transacts>:cancelable              # make Up (world direction) the body's up until canceled
    GetUpDirection<public>()<transacts>:vector3                            # the body's up (world unit vector)
    ToWorld<public>(V:vector3)<transacts>:vector3                          # direction / velocity: body space -> world space
    ToBody<public>(V:vector3)<transacts>:vector3                           # direction / velocity: world space -> body space
    GetCenter<public>()<transacts>:vector3                                 # center of the body (world position)

    # No prefix = world space, Body = body space
    GetVelocity / SetVelocity / AddVelocity                                # world
    GetBodyVelocity / SetBodyVelocity / AddBodyVelocity                    # body ("falling" is Up < 0 whatever the gravity direction)
    GetGroundNormal / GetBodyGroundNormal
    GetInheritedVelocity / GetBodyInheritedVelocity
    GetClingNormal / GetBodyClingNormal

    GetBodyYawDegrees<public>()<transacts>:float                           # facing around the body's up
    SetBodyYawDegrees<public>(Yaw:float)<transacts>:void                   # set the facing (do not write the entity's rotation directly)
    GetBodyFacing<public>()<transacts>:vector3                             # the entity's forward in body space

    PushMoveOverride<public>()<transacts>:cancelable                       # walk leaves the velocity alone until canceled (your own mover sets it)
    IsMoveOverridden<public>()<decides><transacts>:void                    # a PushMoveOverride hold is in effect, or the body clings
```

walk:

```
    SetViewOverride<public>(Front:?vector3):void                           # Space = View: use this world direction as "where the player looks" (a camera of your own)
    GetMoveInputToward<public>(WorldDirection:vector3)<transacts>:vector3  # the move input that walks toward a world direction
    SetMoveInputToward<public>(WorldDirection:vector3, Strength:float):void # for bodies driven from code (NPCs, tools)
```

MoveKit also has `character_wall_slide_component`: while pushing into a wall in the air the fall slows down (`Condition`: `Always` /
`WallKickAvailable` / `ClingGranted` / `WallKickOrCling`, `SlideGravityScale`, `MaxSlideSpeedCmPerSecond`, `ContactGraceSeconds`, `SlidingChangedEvent`).

Notes:
- `AddModifier`, `PushUpDirection`, `PushMoveOverride` and `LockInput` all return the same kind of handle; cancel it to take that one thing back.
- Sweeps ignore meshes whose collision is off (`Collidable = false`): on v43.00 a sweep that starts outside such a mesh still reports its faces.
- `AxisLock` locks an axis of body space. The camera kit's camera is a child of the body, so it turns with the up direction.
- SurfaceKit: under a turned up direction "standing on a surface" is decided by the ground entity only (the box test assumes world up).
- Moving a body made from a prefab in the frame it was added leaves its child entities behind (v43.00). The body moves to its owner one frame
  late for this reason; if you place bodies yourself, wait a moment before `TeleportTo`.

## Crouch, body height, rope swing and camera walls

```
character_motor_component
    PushCrouch<public>(Scale:float)<transacts>:cancelable            # crouch until canceled: height = HeightCm x Scale; calls stack (lowest wins)
    IsCrouching<public>()<decides><transacts>:void                   # at least one PushCrouch is in effect
    GetHeightCm<public>()<transacts>:float                           # HeightCm x the height scale (the feet stay in place)
    GetHeightScale<public>()<transacts>:float
    GetRadiusCm<public>()<transacts>:float                           # RadiusCm, or half the current height when the body is lower than it is wide
    CanHaveHeightScale<public>(Scale:float)<decides><transacts>:void # room above the head for that height?

MoveKit: character_crouch_component (same entity as the body or below it)
    CrouchAction (default Character.Crouch), CrouchHeightScale 0.55, CrouchSpeedMultiplier 0.5, AirGravityMultiplier 1.6
    SetCrouchInput<public>(Value:logic):void                         # crouch from code (NPCs, tools)
    IsHolding<public>()<decides><transacts>:void                     # this component holds the body down
    CrouchingChangedEvent<public>:listenable(logic)

MoveKit: character_swing_component (rope swing; a child with character_swing_rope_component and a 100 cm box mesh shows the rope)
    Grant<public>()<transacts>:cancelable                            # the body may swing until canceled (calls stack)
    CanSwing / IsSwinging / FindAnchor / FindRopeCm
    TryGrab<public>():logic                                          # shoot the rope where the player looks (AimWithView), in the air only
    TryGrabAuto<public>():logic                                      # the same aimed up and ahead of the body (NPCs, tools)
    Release<public>():void
    FindTarget<public>()<decides><transacts>:vector3                 # where the rope would grab now (light a reticle while it succeeds and the body is in the air)
    SetGrabBodies<public>(Bodies:[]character_motor_component):void   # other bodies the rope may catch (the game keeps the list)
    SetReelInput<public>(Extend:logic, Reel:logic):void
    SwingingChangedEvent<public>:listenable(logic)
    Settings: SwingAction (default Character.Jump) / ListensToInput, RangeCm 1400, MinRopeCm 250, AimWithView, AimPivotHeightCm 150, AimAhead,
              PumpCmPerSecondSquared, ReleaseBoostCmPerSecond, MaxSpeedCmPerSecond, BodyAimDot, BodyTugRatio, ReleaseOnLanding (off),
              AutoReel (off), ExtendAction / ReelAction (empty), ReelCmPerSecond 500
```

- While crouching the body is lower (fits under things), slower on the ground and falls faster in the air. Letting go stands up as soon as
  there is room above; under a low ceiling it stays crouched. A body lower than its diameter collides as a smaller ball on the same feet.
- ClingKit reads `IsCrouching`: on a wall the body climbs down whatever the move input says; on a ceiling it lets go and drops.
- LookKit's squash-stretch draws a crouching body with `CrouchScale`. A game with its own look reads `IsCrouching` itself.
- The rope stays out when the body lands (unless `ReleaseOnLanding`): on the ground it is a leash, and the body swings again when it
  leaves the ground. Turn `ListensToInput` off when the game's own button shoots the rope (`TryGrab` / `Release`).
- `TeleportTo` under a turned up direction (inside a gravity zone) puts the body's middle half a body above `Position`, as if it stood
  there with world up. With the default up nothing changes.
- A steady push away from the ground (wind) never lifts a standing body: the ground stick (200 cm/s) holds it. Kick it off once
  (`AddVelocity` along the ground normal, above that speed) and let the push carry it.

CameraExperimentalKit, `character_camera_component` (orbit rig):

```
    OrbitCollision / OrbitCollisionRadiusCm     # the engine's camera collision and its probe radius (0 = engine default)
    OrbitAvoidWalls / OrbitMinDistanceCm        # the same job done in Verse: a sphere sweep from the orbit center every frame
    CutToOtherCameras                           # change to / from other cameras at once instead of blending (perspective only)
    PushOtherCameraView<public>():cancelable    # another camera takes the view until canceled: this one cuts and rests its wall avoidance
    PushViewOverride<public>(View:transform, ?ViewFovDegrees:float = 0.0):cancelable   # render from a fixed view through THIS camera until canceled (takes effect next frame)
```

As of v43.00:
- The engine collision with its default probe pulled the camera to the orbit center while the body stood on the ground; with
  `OrbitCollisionRadiusCm = 10` it works for walls, but it has no minimum distance and also came in for a zone volume whose mesh has no
  collision. `OrbitAvoidWalls` only counts meshes with collision and keeps `OrbitMinDistanceCm`.
- The director blends between two cameras for about two seconds by default. `CutToOtherCameras` / `PushOtherCameraView` (or your own
  camera class overriding `GetEnterTransition` / `GetExitTransition` with `camera_mode_blend_pop`) cuts instead; the override on the
  camera being left is the one that counted, and a `Duration` of 0 was not instant (use a small positive value).
- For a view that must be there at a known moment (a result screen opening), prefer `PushViewOverride` to a second camera: even with
  the cut transitions the director sometimes took about two seconds to change over.
- What is far from a player's view is not shown to them: after the view jumps to a place hundreds of meters away, the things there
  took up to a second or two to appear. Keep such a place near the player beforehand (move it there while it is still hidden).
- A camera handed to the director in the frame its entity was made took the view late: wait two frames. Meshes that were just enabled
  also take a moment to appear, so turn a backdrop on a moment before the view changes.

## Requirements, caveats and limits
- The body is kinematic. Collision uses `FindSweepHits` (excluding its own entity and descendants, and the owner's Fortnite character). Order within one frame:
  1. Reset this frame's gravity factor to 1.
  2. `PreMoveEvent`: components on the same entity set the velocity (in subscription order. walk, jump, dash and ride do not depend on each other's results).
     - ride (`character_ride_component`): carries the body by how much the object stood on moved since the remembered position (the body's velocity is unchanged). Derives the floor's velocity.
     - jump: if grounded, restores the air jumps and coyote time -> on a press (presses since the previous frame plus buffered input up to `BufferSeconds` before), jumps from the ground (including coyote time), then as an air jump. If it cannot, the press stays buffered -> if released, multiplies a rising jump by `ReleaseCutRatio` -> if held near the apex, `ScaleGravityThisFrame(ApexGravityMultiplier)`.
     - walk: on the ground, accelerates toward the input direction (`TurnAroundMultiplier` on a turnaround) and brakes at `BrakingCmPerSecondSquared` without input. In the air, acceleration x `AirControlRatio` (further up to x `AirTurnAroundMultiplier` the more the input opposes), braking x `AirBrakingRatio` without input. With `KeepAirMomentum`, speed above the cap is only bent, not reduced. The part inherited from moving ground is not braked (what is lost is also removed from the body's inherited velocity). Vertical speed is unchanged. Leaves the velocity alone during a dash.
     - dash: during the dash, sets the horizontal velocity and weakens gravity with `ScaleGravityThisFrame(DashGravityScale)`. Cuts the speed before the move of the frame after it ends.
  3. Gravity: only in the air or when about to leave the ground (jump). `GravityCmPerSecondSquared` x `SetGravityScale` x the modifiers' `GravityMultiplier` x `ScaleGravityThisFrame` x `FallGravityMultiplier` while falling (up to `MaxFallSpeedCmPerSecond`). Always 0 with `SetGravityScale(0)`.
  4. Sweep and move (up to 4 times). On every hit:
     - A hit touching from the start of the sweep (distance 0, about to penetrate): push out without using the returned normal (trying the physics normal -> outward direction of the last wall touched -> reverse of the horizontal motion -> reverse of the horizontal velocity -> straight up -> straight down, at 2.5 cm and 8 cm) and sweep again. If pushing out fails, ignore that object for this frame.
     - Otherwise, stop 2 cm (`SkinCm`) from the surface along its normal, then corner correction (rising and the head grazed the corner of a ceiling (downward-facing surface) -> shift sideways by up to `CornerCorrectionCm` and continue) -> step correction (grounded and the feet hit the corner of a step of `StepUpCm` or less -> climb onto it. While falling in the air, `LedgeAssistCm` or less) -> if neither works, slide along the surface.
     - Sliding: floors, slopes and ceilings remove the motion and velocity into the surface. Walls (non-walkable surfaces whose normal's vertical component is above -0.3) keep vertical motion and speed and remove only the horizontal part into the wall. Removing velocity into a non-walkable surface reports `HitWall`.
  5. Grounding: a body that was grounded probes down by `GroundSnapCm` unless leaving the ground; an airborne body probes by `GroundProbeCm` while falling; snaps and aligns velocity with the ground (stays grounded up and down slopes). Hits touching from the start of the sweep (side walls) are not ground (push out, or probe again excluding that object). On change, `LeftGround` / `Landed` (and `LandedEvent`).
  6. `PostMoveEvent`: components that read the position (face, camera, conditions, touch). Here ride switches floors when the object stood on (`FindGroundEntity`) changes, and when leaving (after waiting up to `GraceSeconds` for a momentary drop) adds the floor's velocity to the body.
  7. After physics (`TickEvents.PostPhysics`): ride carries once more by the floor's motion that happened after the body moved (realigns onto the floor at the end of the frame).
- While grounded, upward velocity away from the ground of 200 cm/s (`GroundStickSpeedCmPerSecond`, private) or less is removed by aligning with the ground (so the body does not float on slopes). To launch the body off the ground, `SetVelocity` / `AddVelocity` faster than that.
- Vertical motion along walls: jumping or falling while pressed against a wall is not stopped by the wall (only the horizontal part into the wall is removed). The body stops 2 cm from the wall along its normal and pushes out when about to penetrate. Hitting a ceiling (normal below -0.3) stops upward motion.
- Steps up to `StepUpCm` can be climbed (make taller steps into slopes). Step correction works only while grounded (in the air, `LedgeAssistCm`. Default 0, unused). It advances to where the body will not slide off the corner, so it may move a few cm further than this frame's motion. The body alone does not move with a moving floor (add SurfaceKit's `character_ride_component` to be carried. The object stood on is the entity hit by the ground sweep = `FindGroundEntity`).
- Locking input (`LockInput`): walk treats input as 0 (only braking continues, no turning even with TankTurn, the toggle button is ignored), jump does not jump and discards presses (the apex hang stops too), dash does not dash and ends a dash in progress (cutting the speed to walking speed), face does not turn. Body physics (gravity, sweep, grounding) keep running, so to freeze the whole body also call `SetGravityScale(0)` and `SetVelocity(vector3{})` (dash does not change `SetGravityScale`, so the call order does not matter). Each caller keeps its returned cancelable and `Cancel`s it to unlock (input returns when all are removed). Your own movement components should check `IsInputLocked` too.
- Finding walk: face, dash, cling, swing and MCPSystem's CharacterKit (and your own components) find walk with the motor's `FindCharacterWalk` (the body entity, otherwise any one of its descendants). face and cling remember it once found. If you place walk on a descendant, place only one.
- Modifiers (`AddModifier`, BuffKit): multipliers multiply, counts add. Removing all restores the `@editable` values of each component. Speed applies to walk's top speed (also when running), jump to jump's jump speed, gravity to the body's gravity (applied separately from the `SetGravityScale` factor. Even if dash or a freeze resets `SetGravityScale` to 1, the modifiers' share remains). The side-input style (`SideStyle`) is the last modifier added; when all are removed, walk's base (`GetBaseSideStyle`) returns. BuffKit components remove on both the deactivation signal and `OnEndSimulation`, so nothing lingers when an effect prefab (PickupSystem) disappears. Only custom character bodies are affected (not the Fortnite character).
- SurfaceKit: a custom character moves with its own capsule, so mesh overlap notifications (`EntityEnteredEvent`) never arrive. "Touched / stepped on" is decided by `character_touch_component` comparing the body's box with the `character_surface_component` boxes (world-axis-aligned cuboids) (if the entity the body stands on by the ground sweep carries a surface, the body counts as standing on it without comparing boxes). Moving so fast that a surface is passed within one frame does not touch it (make thin surfaces thicker). When "standing on" a rotated surface is decided by boxes, the box is the world-axis box enclosing the rotated one, so on a platform rotated about 45 degrees the body may count as standing on it outside the corners.
- Moving floors (`character_ride_component`): what carries the body is the entity it stands on by the ground sweep (a collidable mesh). Surfaces without collision (only a `character_surface_component` box) do not carry. Only the body's position is carried (the facing is unchanged). When the floor turns in yaw, `FollowYaw` (default on) rotates the body's position around the floor too. Pitch / roll of the floor are not followed. Vertical motion is applied as is (no sweeping while penetrating a floor that rose); horizontal motion stops short on hitting anything other than the floor (no penetrating walls while carried. Being pushed off the floor by a wall can happen). Not pushed back when squeezed against a ceiling above. Not carried along the axis locked by the body's `AxisLock`.
- Places to update when adding a side-input style (a value of `character_side_style`): `SideInputTurnsBody` in `CharacterMotorComponent.verse`, BodyKit's `character_face_movement_component.OnPostMove` (the `case` for where to face), MCPSystem's CharacterKit (the `case`s of `SideStyleName` / `SideStyleTitle` and the lookup-by-name list), TooltipKit's `WalkSideStyleToolTip`, this README. None of the `case`s writes `_`, so forgetting one fails to compile (only the lookup-by-name list is an array and compiles even if forgotten).
- When several modifiers on the body (`character_modifier.SideStyle`) are stacked, the last one added wins (by rule). When it is removed, the last of those added before it; when all are removed, walk's base returns.
- Side-input style: a single value (walk's `GetSideStyle`) is read by walk, face and MCP (changed through `SideStyle` (@editable), `SetSideStyle` / `SwitchSideStyle`, `SideStyleToggleAction`, `character_modifier.SideStyle` (BuffKit's `OverrideSideStyle`) and MCP's `character.set_side_style`). With `TankTurn`, walk turns the body (the motor entity) and face does nothing. The front for `Strafe` is `GetWalkFront` (with `Space = Facing` it is the body's own facing, so no turning; `SideView` has no front, so no turning). The yaw direction is matched with `YawSign` (directly under CharacterSystem. In UEFN v43.00, positive yaw turns right).
- During a dash, gravity is weakened every frame with `ScaleGravityThisFrame(DashGravityScale)` (`SetGravityScale` is untouched, so a factor set by other components remains). walk leaves the velocity alone during a dash, so the distance is the same regardless of component order (the order `PreMoveEvent` arrives in).
- `character_owner_stasis_component` does not move the Fortnite character. Point the view at the custom character with `character_camera_component` (CameraExperimentalKit) or similar (the standard camera stays on the pinned Fortnite character).
- Turn `character_input_mapping_component`'s `RemoveOnEnd` on only for mappings dedicated to the custom character (removing a Fortnite mapping disables other controls too).
- When building a level through MCP: Fortnite's standard `input_action` / `input_mapping` (`Character.Jump`, `TraversalMapping`, etc.) cannot be set as references with MCP's `SetComponentProperty`. Using them as code defaults (`JumpAction = Character.Jump`, etc.) is fine. To use something else, such as putting `TraversalMapping` in `Mapping`, pick it in the editor.
- Reactions inside a loadout (components under `character_action_trigger_component`, etc.) also receive the activation signal that arrives the frame after the loadout is attached, and the deactivation signal when it is removed (LoadoutSystem).
- `Character.Move` (Fortnite's movement direction input) is `@experimental` (v43.00 digest). Code using it for `MoveAction` lives in an `...ExperimentalKit` (`_Samples/Platformer2DSampleExperimentalKit` has this form).
- `CameraExperimentalKit` uses the `@experimental` camera API (`perspective_camera_component` / `orthographic_camera_component` added to `camera_director_component`). Using it prevents publishing the island. Leave this folder out of a project that must be publishable.
- ⚠ Unverified (as noted in the code):
  - Whether `FindSweepHits` with a capsule returns hits, normals and distances as described (CharacterMotorComponent.verse). Corner / step correction rely on the height and sideways offset of `ContactPosition` (the contact point), so whether that value is as described (if not, the corrections simply do nothing and the body slides as usual).
  - Whether `FindSweepHits` returns a hit at distance 0 (`StartHitCm` = 0.01 cm or less) when touching from the start of the sweep (about to penetrate), and whether the normal is then the reverse of the sweep (inferred from UE physics conventions. The suspected cause of the wall-sticking issue). Whether the push-out clearance check (sweep 2 cm the other way and look for a distance-0 hit) can detect penetration.
  - The feel of the new defaults for motion along walls, dash and air control (`AirBrakingRatio = 0.2`, `AirTurnAroundMultiplier = 2.0`, dash 2200 cm/s x 0.18 s).
  - The feel of the defaults for fall gravity, apex hang, turnaround, coyote time and input buffering (values to be tuned in the editor).
  - The positive direction of Yaw in `character_face_movement_component`. If it faces backward, place the visual mesh rotated 180 degrees (BodyKit/CharacterBodyComponents.verse).
  - Whether the standard camera follows smoothly when the pinned Fortnite character's position is rewritten every frame during stasis (BodyKit/CharacterBodyComponents.verse).
  - The direction of `MoveAction`'s value (read as Forward = forward, Left = left) (MoveKit/CharacterWalkComponent.verse).
  - How `Strafe` / `TankTurn` look in the editor (the turn direction of `TankTurn`'s side input, the direction `Strafe` turns to follow the view) (MoveKit/CharacterWalkComponent.verse, BodyKit/CharacterBodyComponents.verse).
  - The positive direction of the camera's Yaw / Pitch (CameraExperimentalKit/CharacterCameraComponent.verse).
  - `player_orbit_camera`: whether a camera moved with `SetGlobalTransform` every frame renders smoothly. How the view returns to the previous camera after `Detach` (CameraExperimentalKit/PlayerOrbitCamera.verse). Rotations are built with `MakeRotationDegrees` (axis and angle. Right-handed), so they do not rely on the sign of `MakeRotationFromYawPitchRollDegrees`.
  - Whether `GetGlobalTransform` of a floor driven by keyframed_movement_component returns the moved position every frame on the server. Whether the carried body (which receives the server position) and the floor (played back on the client) stay aligned on the client's screen (SurfaceKit/CharacterSurfaceComponents.verse).
  - Whether moving the body in `TickEvents.PostPhysics` puts that position into the visuals and the replicated position within the same frame (ride's second carry).

## Verifying
- Test: `character_system_test_component` in `_Test/CharacterSystemTest/`. Place one entity with `player_manager_component` and one with this component, and start with one player standing on a flat floor. It creates an ownerless body (`AxisLock = Left`, `SpawnAtOwner = false`) 3 m in front of and 3 m above the player and checks that it has no owner, falls by gravity and lands (`IsGrounded`, `Landed` once), moves forward with `SetVelocity` while `AxisLock` keeps Left unchanged, and moves with `TeleportTo`. It also checks the landing speed (`GetLastLandingSpeed` above 100 cm/s) and that with two `LockInput`s stacked, removing one keeps it locked and removing both unlocks. Takes about 4 s. Results go to the output log as `[TEST] CharacterSystem`. Walking, jumping, input, the owned form, corner / step correction and slope snapping are not tested.
- Manual checks (play and watch):
  - Coyote time: you can jump right after walking off an edge. After leaving the edge by a jump, you cannot jump without air jumps.
  - Input buffering: pressing slightly before landing jumps at the moment of landing. With air jumps remaining, it jumps in the air when pressed.
  - Height control and apex hang: a short press jumps low, a long press high, with a slightly longer hang at the apex. Falling is faster than rising.
  - Corner correction: grazing a ceiling corner with the head does not stop you; the body shifts sideways a little and keeps rising. Step correction: low steps (up to 15 cm) can be walked up. Only with `LedgeAssistCm` set can you land on a ledge you slightly missed.
  - Slopes: `LeftGround` / `Landed` do not keep firing while going up and down (check with a sound on `Landed` of `character_action_trigger_component`).
  - `LockInput`: while locked, walking, jumping, dashing and facing do not change (also with TankTurn and Strafe). Unlocking restores them.
  - Air control: releasing input during a short jump keeps the momentum, and a long jump nearly stops at the end (`AirBrakingRatio`). Reversing input in the air changes direction faster the more opposed it is (`AirTurnAroundMultiplier`. Diagonal-back input does not change abruptly). With `Turn`, the body faces the input direction in the air (`AirFacesInput`).
  - Walls: jumping, falling or double-jumping while pressed against a wall does not stop halfway up the wall (vertical speed unchanged. `HitWall` does fire). You can jump while standing on the ground next to a wall.
  - Dash: travels the same distance every time (396 cm by default) and returns to walking speed when it ends (holding forward in the air does not keep drifting at dash speed). An air dash keeps its height. Jumping mid-dash gives a normal jump.
  - Moving floors (`character_ride_component` on the body): on a floor moved by MoverSystem's `mover_component` (both Keyframe and Physics), the body moves with floors going up, down, sideways and rotating (`FaceTravelDirection`), neither penetrating nor floating. Jumping on the floor keeps moving with it and lands back on the same floor. Jumping off or falling off the floor flies with the floor's velocity.
- Test: `character_surface_test_component` in `_Test/CharacterSystemTest/CharacterSurfaceTest.verse` (SurfaceKit). Same placement as the test above (needs a 5 m square floor 3 m in front of the player). It drops an ownerless body (motor + touch + ride) onto the floor, creates an invisible surface (a `SizeCm` box) at floor height and checks stepping on (`Touched`, `SteppedOn` once, `FindStandingSurface`), that ride rides the floor stood on (`FindGroundEntity`), that moving the non-collidable surface 150 cm forward does not carry the body (`GetGroundVelocity` is 0), that `SetActive(false)` gives stopped touching / stepped off, and that `GetBox` matches size, rotation and bottom origin (being carried by a moving floor is not tested since meshes cannot be created; see the manual checks above). About 5 s. Results go to the output log as `[TEST] CharacterSurface`.
- Test: `character_buff_test_component` in `_Test/CharacterSystemTest/CharacterBuffTest.verse` (modifiers and BuffKit). Just place one entity with this component (no player needed). It creates an ownerless body in the air and checks that `AddModifier` multiplies / adds and `Cancel` restores, and that `character_buff_component` / `character_move_grant_component` under the body stack on the activation signal and remove on the deactivation signal and when the entity is destroyed. About 1 s. Results go to the output log as `[TEST] CharacterBuff`.
- Sample: `platformer_2d_sample_component` in `_Samples/Platformer2DSampleExperimentalKit/` (experimental. Only for projects with "include experimental"). Attached to an empty entity on a floor, it creates a body for each joining player under their slot (motor `AxisLock = Left`, walk `SideView` (`Character.Move`), jump (double jump), body_link (not hidden), orthographic camera) for side-scrolling play. Entering the goal box returns you to the start. One `player_manager_component` is needed in the scope (or the world).

## Rounds
- `character_motor_component.ResetOnRoundStart` (default on): whenever a Fortnite round starts, clears velocity and moves to the owner's Fortnite character (respawned at the spawn point). Uses `round_watcher`.
- The 2D sample (`_Samples/Platformer2DSampleExperimentalKit`) turns this off on the body and returns everyone to the start at round start.

## Changes

Earlier changes and how to follow them are in [CHANGELOG.md](CHANGELOG.md).
