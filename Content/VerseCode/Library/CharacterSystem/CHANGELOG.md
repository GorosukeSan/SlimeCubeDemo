# CharacterSystem changes

- Added `character_camera_component.PushViewOverride(View, ?ViewFovDegrees)`: a fixed view shown through the character's own camera (a camera
  modifier that replaces the render location and rotation), for views that must be in place on the next frame.
- Added `SceneGraphSystem`'s `entity_keep_children_component` (moved in from an example game) and `pickup_component.Consume`.

## 2026-11-11 (cleanup before publishing; small breaking changes)

Added:

- `character_walk_component.GetSpeedCapCmPerSecond()`: the walk's current speed cap (`MaxSpeedCmPerSecond` x the body's speed multiplier, the run
  button not included). dash cuts its end speed to it instead of computing the same thing itself.
- CameraExperimentalKit: `(Agent:agent).AddCameraToDirector[Lens, Priority]` returns the `cancelable` of the director's `AddCamera` and fails when
  no `camera_director_component` is found. `character_camera_component` and `player_orbit_camera` use it (their "not found" log no longer
  prints the number of directors).
- `LookCrouchScaleToolTip` (LookKit's `CrouchScale` had no tooltip) and the editor category `CharacterConditionCategory` for
  `character_motor_condition_component` (it used the EventKit category).

Changed / removed:

- Tooltip `CellGrantActiveOnBeginToolTip` is gone: `character_action_cell_grant_component.ActiveOnBegin` uses `BuffActiveOnBeginToolTip`
  like the BuffKit components.
- `character_cell_grant.ExhaustedEvent` is `<final>` like the other events.
- MCPSystem's CharacterKit: the internal `McpReadInputRaw` is `ReadInputRaw` (next to `ReadInput`).

Inside (same behavior):

- walk: the `case` that picks the walk basis has no unreachable `SideView` arm any more (each `Space` returns its own basis).
- crouch reads its button with `character_button_tracker`, like walk, jump and dash.
- face (BodyKit) and cling (ClingKit) shared an identical "remember the walk" lookup: it is now one internal class, `character_walk_lookup`
  (the motor's `FindCharacterWalk` searches the descendants on every call, so it was not replaced by it).
- swing: the numbers in its logic are named private constants (`ReleaseBoostMinSpeedCmPerSecond`, `MinGrabBodyDistanceCm`, `GrabProbeRadiusCm`,
  `MinGrabHitDistanceCm`, `RopeSpringPerSecond`, `RopeSpringMaxCmPerSecond`, `LeashMaxStepCm`, `RopeThicknessScale`, `RopeMeshHeightCm`).

Elsewhere in the library (same day):

- SceneGraphSystem has `MathHelpers.verse`: `WrapRadians`, `FlatDirection`, `MakeLookRotation`, `SmoothStep`, `MixColor` (MoverSystem's private
  `WrapRadians` is gone).
- WidgetSystem: HudKit's `reticle_hud_component`, `hold_gauge_hud_component`, `hud_notice` / `(entity).MakeHudNotice`, and the layout helpers
  `MakeRatioRectSlot`, `MakeWrappedText`, `MakeRowLabel`, `MakeCenteredLabel`.
- Tooltips of CollectionSystem and SceneGraphSystem moved into their own `TooltipKit` modules (`CollectionSystem.TooltipKit`,
  `SceneGraphSystem.TooltipKit`).

## 2026-11-11 (refactor before publishing; breaking)

Renamed (same behavior):

| Before | After |
|---|---|
| `GetGroundEntity`, `GetClingSurface`, `GetSideStyleOverride` (motor), `GetViewOverride` (walk) | `FindGroundEntity`, `FindClingSurface`, `FindSideStyleOverride`, `FindViewOverride` (every `<decides>` getter is `Find*`) |
| `character_motor_component.CanCling` | `IsClingGranted` (next to `IsDashGranted`) |
| `character_move_grant_component.GrantDash` / `GrantCling` | `GrantsDash` / `GrantsCling` (as in `character_modifier`). Set the properties again on prefabs |
| `character_cell_action.Boost` | `character_cell_action.Dash`. Set `Action` again on prefabs |
| `character_cell_grant_component.RefillOnLanding` | `Refills`. Set it again on prefabs |

Replaced:

- `SetCrouching(logic)` / `SetHeightScale(float)` -> `PushCrouch(Scale):cancelable` (stacks; cancel to stand up). `IsCrouching`, `GetHeightScale` stay.
- `character_camera_component.SetCutToOtherCameras(logic)` / `SetOrbitAvoidWallsPaused(logic)` -> one `PushOtherCameraView():cancelable`.
- `character_cling_component.IsClinging` / `GetClingSurface` / `GetClingNormal` are gone: ask the body (its `GetClingNormal` is world space, `GetBodyClingNormal` body space).
- MCP: `McpWorldToMoveInput(Walk, Motor, Dir)` is gone: call `Walk.GetMoveInputToward(Dir)`. The state field `cell_actions` says `dash`, not `boost`.

Also: `StepVectorToward(Current, Target, MaxStep)` and `(entity).FindEffectTargetMotor[Activator]` are public helpers now (walk / cling and
BuffKit / CellKit each had their own copy).

Added: `character_swing_component` / `character_swing_rope_component` (MoveKit), `character_crouch_component.IsHolding`, `GetRadiusCm`,
`CutToOtherCameras`, tooltips for every orbit and swing setting. `TeleportTo` under a turned up direction places the body's middle (see the README).

## 2026-11-11, up direction
- Breaking: `GetInheritedVelocity` and `GetClingNormal` now return world space (use the `Body` variants where you worked with the old values;
  they were the same under the default up). The internal `SetMoveOverride(logic)` is gone: take a `PushMoveOverride()` hold instead (dash does).
- Unchanged for callers: `GetVelocity` / `SetVelocity` / `AddVelocity` / `GetGroundNormal` / `TeleportTo` are world space as before.
- The plain setters (`SetVelocity`, `AddVelocity`, `SetBodyVelocity`, `AddBodyVelocity`, `SetGravityScale`, `ScaleGravityThisFrame`) are now `<transacts>`, so they can be called from a `Cancel`.
- Additions only: everything in the section above, `IsMoveOverridden` made public.

## 2026-11-09, action cells
Air jump, boost and wall kick can now be performed from a shared charge (action cells. CellKit).
- Added: CellKit (`character_action_cell_component` / `character_action_cell_grant_component` / `character_cell_action` / `character_cell_grant`), `character_action.WallKicked`, jump's `WallKickReachCm` / `WallKickAwaySpeedCmPerSecond` / `WallKickUpSpeedCmPerSecond`, ActivationSystem's `activation_finished_event` (PickupSystem effects end with it).
- Behavior changes:
  - jump: when jump is pressed in the air, if the body's action cells have WallKick and a wall is nearby, it kicks the wall before air-jumping. When `AirJumps` are used up, it jumps with the cells' AirJump. Without action cells, same as before.
  - dash: even without the `RequiresGrant` grant or remaining air dashes, dashes by spending one cell if the cells have Boost (no cell is spent when a grant / air dash allows it). Without action cells, same as before.
  - A value was added to `character_action`, so code that `case`s over all of them must add `WallKicked`.

## 2026-11-09, wall / dash / air feel
Fixes from playtesting (getting stuck when moving up / down while pressed against a wall, a dash that felt like a boost, odd air control). Default values that change behavior (and the values that restore the previous behavior):
- Body (the wall-sticking issue): two causes overlapped. (1) On a hit, the body stopped 2 cm back along the sweep direction, so on every shallow approach to a wall (jumping or falling while pressed against it) the gap shrank, reaching 0 within a few frames. (2) Sweeping with a 0 gap returns a hit touching from the start (distance 0) whose normal is the reverse of the sweep (straight up when falling), so the wall was mistaken for a floor / ceiling, vertical velocity was removed, and the ground probe "stood" halfway up the wall with gravity stopped (hypothesis. Listed under Unverified). In addition, a wall normal with a slight vertical component shaved vertical speed on every slide.
  - The stop distance is now 2 cm along the surface normal. Distance-0 hits are pushed out without using the normal (if that fails, the object is ignored for the frame). Grounding and ride's `GraceSeconds` probe no longer treat distance-0 hits as ground. Walls (non-walkable surfaces that are not ceilings) no longer change vertical motion or speed. There is no value to restore the previous behavior.
  - `StepUpCm` is used only while grounded (it used to apply while falling in the air too). The air ledge assist is the new `LedgeAssistCm` (default 0). For the previous behavior, `LedgeAssistCm = 15`.
  - `CornerCorrectionCm` is used only for ceilings (normal's vertical component below -0.3) (it used to apply to any slightly downward-facing surface).
- dash: it used to set the gravity scale 0 -> 1 with `SetGravityScale` and drop to 600 cm/s at the end (ignoring walk's speed. On frames where walk ran first, it shaved the dash speed, so the distance depended on component order).
  - Defaults changed to `DashSpeedCmPerSecond = 2000 -> 2200` and `DurationSeconds = 0.2 -> 0.18` (distance 400 -> 396 cm. Faster and shorter). For the previous behavior, 2000 / 0.2.
  - New `DashEndSpeedRatio = 1.0`: at the end, the speed along the dash direction is cut to walk's speed cap x (the modifiers' speed multiplier) x this, and the sideways speed is removed (it used to be a fixed 600 cm/s). New `DashGravityScale = 0`: gravity is weakened with `ScaleGravityThisFrame` (`SetGravityScale` is untouched. It used to be reset to 1 at the end).
  - The direction now prefers walk's input direction (it used to be current horizontal motion -> body facing). The `AxisLock` axis is removed.
  - Jumping or `LockInput` mid-dash ends it on the spot and cuts the speed (the dash used to continue at dash speed after a jump, and `LockInput` left the speed as is).
  - walk leaves the velocity alone during a dash (the body's `SetMoveOverride` / `IsMoveOverridden`, internal). The velocity inherited from moving ground is cleared at the moment of dashing.
  - Sequence: 0 s pick the direction and set 2200 cm/s (vertical 0 in the air) -> 0.18 s at the same speed (gravity x0. The last frame moves at dash speed only for the remaining seconds, so the distance is 396 cm regardless of frame length) -> before the next frame's move, cut to 600 cm/s (the walking speed cap) -> the next dash is available 0.8 s after dashing.
- walk (air control): `AirBrakingRatio = 0.1 -> 0.2` (releasing input, 600 cm/s stops in 0.6 s instead of 1.2 s. It kept drifting like on ice). `AirTurnAroundMultiplier = 2.5 -> 2.0`, applied smoothly by the degree of opposition (it used to jump from 2400 to 6000 cm/s^2 at the 90-degree boundary, turning abruptly only for diagonal-back input). `AirControlRatio = 0.6` is unchanged. For the previous behavior, `AirBrakingRatio = 0.1` and `AirTurnAroundMultiplier = 2.5` (the smooth application cannot be reverted).
  - When the velocity inherited from moving ground shrinks from opposing input or a wall, the body's inherited velocity shrinks too (after hitting a wall, input in the same direction used to restore the non-braked inherited speed, which kept drifting after release).
- Additions only (no migration needed): the body's `LedgeAssistCm`, dash's `DashEndSpeedRatio` / `DashGravityScale`. Internal `SetInheritedVelocity` / `SetMoveOverride` / `IsMoveOverridden`.

## 2026-11-09, air control and moving floors
Air control was split up and riding moving floors was rebuilt. Default values that change behavior (and the values that approximate the previous behavior):
- walk: `AirControlRatio` now applies only to air acceleration (it used to apply to both acceleration and braking). The default was raised from 0.35 to 0.6. Braking without input in the air is the new `AirBrakingRatio = 0.1` (it used to be 0.35, same as `AirControlRatio`), and air turnarounds use the new `AirTurnAroundMultiplier = 2.5` (it used to be `TurnAroundMultiplier` x `AirControlRatio`). For the previous behavior, `AirControlRatio = 0.35`, `AirBrakingRatio = 0.35`, `AirTurnAroundMultiplier = 2`, `KeepAirMomentum = false`.
- walk: `KeepAirMomentum = true` (speed above the cap in the air is not reduced unless the input opposes it). It used to approach the input speed in the air too (dash and knockback momentum was lost to input). `false` for the previous behavior.
- face: `AirFacesInput = true` (with `Turn`, turns toward the input direction in the air. No turning without input). `false` for the previous behavior (the movement direction in the air too).
- ride: the object ridden is now decided by the entity hit by the body's ground sweep (`FindGroundEntity`) instead of `character_touch_component`'s `FindStandingSurface` (surface boxes). `character_touch_component` and the platform's `character_surface_component` are no longer needed (leaving them is fine). Surfaces without collision (box only) no longer carry when moved (they used to).
- ride: carrying switched from `TeleportTo` to the body's `CarryBy` (internal). Horizontal motion stops short on hitting anything other than the floor (it used to penetrate walls). Not carried along the axis locked by the body's `AxisLock` (the locked position used to move with the floor). Carrying no longer cancels the `SpawnAtOwner` move one frame later (it used to, being treated as a TeleportTo).
- ride: `InheritVelocity = true` (inherit the floor's velocity on leaving, remove it on landing). `false` for the previous behavior (the floor's motion vanished the moment you left). `GraceSeconds = 0.1` (0 for the previous behavior). Now also carries after physics (`TickEvents.PostPhysics`).
- touch: if the entity the body stands on carries a `character_surface_component`, the body counts as standing on that surface without comparing boxes (even if the box size / origin settings are off).
- Additions only (no migration needed): the body's `FindGroundEntity` / `GetGroundVelocity` / `GetInheritedVelocity`, walk's `GetInputDirection`, ride's `FindRidingEntity` / `GetRideVelocity`.

## 2026-11-09, feel
Movement feel was added. Default values that change behavior (and the values that restore the previous behavior):
- Body: `FallGravityMultiplier = 1.6` (falls faster. 1 for the previous behavior), `GroundSnapCm = 20` (snaps when going down slopes and steps up to 20 cm. 0 for the previous behavior), `StepUpCm = 15` (climbs steps up to 15 cm and onto ledges. 0 for the previous behavior), `CornerCorrectionCm = 12` (shifts sideways at ceiling corners. 0 for the previous behavior).
- Body: while grounded, upward velocity of 200 cm/s or less is now removed by aligning with the ground (any upward velocity used to lift the body briefly). The body stays grounded while going up slopes (it used to alternate between airborne and grounded, firing `LeftGround` / `Landed` repeatedly). On grounding, the velocity is aligned with the ground (only the downward speed used to be zeroed).
- walk: `TurnAroundMultiplier = 2` (faster turnarounds. 1 for the previous behavior).
- jump: `ApexSpeedThresholdCmPerSecond = 150` / `ApexGravityMultiplier = 0.5` (hangs at the apex while held. 0 / 1 for the previous behavior). `Jump` from code (including MCP's `jump`) used to get height control applied immediately, giving a low jump; it is now counted as held until `ReleaseJump` is called or the body lands (a high jump). For a low jump, call `ReleaseJump` after jumping.
- jump: at most one jump per frame. Even with `BufferSeconds = 0`, presses since the previous frame can jump (at 0 it used to hardly jump at all). Height control no longer applies to a jump that started falling or to a launch.
- face: finds walk on the body's descendants as well as the body entity (`FindCharacterWalk`).
- Additions only (no migration needed): `LandedEvent`, `GetLastLandingSpeed`, `ScaleGravityThisFrame`, `LockInput` / `IsInputLocked`, `ReleaseJump`, `FindCharacterWalk`.
- MCPSystem's CharacterKit still finds walk only on the body entity (`Motor.Entity.GetComponent[character_walk_component]`). To use a walk on a descendant too, change that to `Motor.FindCharacterWalk[]`. (Done since: CharacterKit now finds walk with `Motor.FindCharacterWalk[]`.)

## 2026-11-09
- Additions only (no migration needed): the side-input style `character_side_style` (walk's `SideStyle` (default `Turn`, as before), `TankTurnDegreesPerSecond`, `SideStyleToggleAction`, `ToggleSideStyle`, `GetSideStyle` / `GetBaseSideStyle` / `SetSideStyle` / `SwitchSideStyle` / `GetWalkFront` / `SideStyleChangedEvent`, `character_modifier.SideStyle`, `character_motor_component.FindSideStyleOverride`, `character_buff_component.OverrideSideStyle` / `SideStyle`, `character_side_style_modified_tag`). `YawSign` moved from BodyKit to directly under CharacterSystem (internal. No effect unless used from outside).

## 2026-11-08
- Added `character_ride_component.FollowYaw` (default on): when the surface ridden turns in yaw, the body's position is now rotated around the surface too. Surfaces that do not rotate behave as before. Turn it off for the previous behavior (positional motion only).
- Additions only (no migration needed): `character_modifier` and `character_motor_component.AddModifier` etc., `character_dash_component.RequiresGrant` (default off, as before), BuffKit.
- `character_body_link_component` (OffsetCm / HideBody) -> `character_owner_stasis_component` (no settings). The behavior of making the Fortnite character follow the custom character was dropped (the custom character is meant to move entirely on its own). Needs re-placing

## 2026-11-09, clinging to walls and ceilings
The slime ability (clinging to and crawling on walls and ceilings) was added. See `ClingKit/README.md` for details. Mostly additions, but enumerators were added, so the following needs fixing:
- `ClingStart` / `ClingEnd` were added to `character_action` and `Clinging` to `character_motor_state` (both appended at the end). Code that `case`s over them without `_` no longer compiles, so add the two / the one (MCPSystem's CharacterKit is already fixed).
- The body's `IsMoveOverridden` (internal) now also succeeds while clinging (tracked separately from dash's `SetMoveOverride`). Without the cling component, same as before.
- Additions only (no migration needed): `character_cling_surface`, `character_modifier.GrantsCling`, the body's `IsClingGranted` / `IsClinging` / `FindClingSurface` / `GetClingNormal` (and the internals for ClingKit), walk's `GetMoveInput`, BuffKit's `character_move_grant_component.GrantsCling` and `character_cling_granted_tag`, ClingKit's `character_cling_component`.
- Behavior that changes only with the cling component present: walk leaves the velocity alone while clinging and does not turn the body on a wall even with TankTurn. jump jumps off the cling first (air jumps are restored while clinging). dash does not dash while clinging and ends a dash in progress on attaching. face faces the wall on a wall. The body does not probe for ground while clinging and rising.

## 2026-11-09, overview camera
- Additions only (no migration needed): CameraExperimentalKit's `player_orbit_camera` / `MakePlayerOrbitCamera` (a camera orbiting a chosen point. Rotation and distance are changed from code).
