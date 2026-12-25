using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { /Verse.org/Colors }
using { Library.SceneGraphSystem }
using { Library.PlayerSystem }
using { Package.CharacterSystem }
using { Package.PickupSystem }
using { Library.WidgetSystem }
using { CoreSystem }
using { UiSystem }
using { AvatarSystem.TooltipKit }
using { CoreSystem.TagKit }

# The "current state" look of the core and shell. avatar_core_color_component moves it smoothly toward the target every frame
avatar_core_state<internal> := struct<computes>:
    # Core light color, intensity and pulse
    Color<public>:color
    Intensity<public>:float
    Pulse<public>:float
    # Shell rim light, color (before the core color is blended in) and opacity
    Rim<public>:float
    ShellTint<public>:color
    ShellOpacity<public>:float

# What it does: shows movement, state and picked-up effects through the colors of the custom character's (PF_Character) core (M_Core) and shell (M_Shell). Squash and stretch is done by the character_squash_stretch_component on the same body
#   One frame after start: creates materials M_Core{} / M_Shell{} just for this body and assigns them to CoreMesh / ShellMesh (the mesh_component of an SM_Box) as BoxMat (CoreSystem's core_cube_look, which also writes them)
#   Every frame (the body's PostMoveEvent):
#     State look: standing still → running (blended by horizontal speed), in the air. During the clear sequence and the result screen (owner has core_clearing_tag / core_result_tag) it cycles through ThemeCoreClearColors and pulses strongly
#       While a picked-up effect lasts (non-Instant effects): the color is the AccentColor of the card_info_component on the effect prefab's root (there is no per-effect code; effects without a card_info_component do not change the color)
#         Core: cycles through the colors of the active effects every ThemeCoreBuffCycleSeconds (most recently picked first; a single effect just uses its color). The core glows inside the shell, so using the effect color shows from a distance what is active
#         Shell: blends in the color of the most recently picked effect by ThemeShellEffectTintStrength and sets the opacity to ThemeShellEffectOpacity (translucent green for slime). When that effect ends it moves to the next newest effect's color, or back to the normal color if there is none
#       The state look (core color, intensity and pulse; shell rim light, color and opacity) approaches the target smoothly at ThemeCoreFadePerSecond (also when returning after an effect ends)
#     Event flash (avatar_core_flash in AvatarTheme.verse): the core jumps instantly to that color and intensity and returns to the state look over Seconds (fading with the square of the remainder; not replaced if the remainder of the current flash is stronger). The shell's Flash is ShellFlash × remainder
#       Jump, air jump, dash (the body's ActionEvent), landing (LandedEvent; faster is stronger), touching a hazard (core_respawn_request_event), respawning (core_respawned_event),
#       picking up an orb (Started / Renewed of pickup_effect_owner_event; the AccentColor of the picked effect, or the ThemeCorePickupFlash color if it has none), the clear sequence starting (core_clearing_tag added to the owner)
#   Shell material (core_cube_look.Write): TintR/G/B = the state's shell color with the core's current color blended in by ThemeShellTintCoreMix, Opacity, RimIntensity, Flash, CoreR/G/B = the core's current color
#   All colors, intensities and durations are read from the AvatarSystem theme (the custom character section of AvatarTheme.verse) and from the effects' card_info_component. Frames where no value changed do not write to the materials
# Placement: the body entity of the loadout prefab (PF_Character); the same entity as character_motor_component. Set CoreMesh / ShellMesh to the mesh_component of the core / shell entities
# When: from when the loadout is attached until it is removed
# Events received: core_respawn_request_event (hazard), pickup_effect_owner_event (picked-up effect; SendDown from the owner's slot). Neither is consumed
#   Active effects are re-read from the owner's effects (Entity.GetActivePickupEffects) on every event and every BuffRefreshSeconds to confirm them (this also picks up effects that were active before any event)
# Requires / notes: the meaning of the material values (Pulse of M_Core = pulse strength 0 to 1, Flash of M_Shell = shell flash strength 0 to 1, Opacity = shell opacity) follows how the materials are built
#   ⚠ Unverified: whether rewriting a material's var values after it is assigned to a mesh_component changes the look right away (it does for the UI materials M_Card / M_Transition; not confirmed in-game for meshes as of v43.00)
#   Nobody consumes the request / notification events (core_respawn_request_event / core_respawned_event), so this receives them alongside the body's flow component. If they do not reach the other components on the same entity, the hazard flash does not show 
avatar_core_color_component<public> := class<final_super>(component):

    # Core mesh (the SM_Box on Char_Core). If empty, the core color is not changed
    @editable:
        ToolTip := CoreColorCoreMeshToolTip
        Categories := array{AvatarCategory}
    CoreMesh<public>:?mesh_component = false
    # Shell mesh (the SM_Box on Char_Shell). If empty, the shell color is not changed
    @editable:
        ToolTip := CoreColorShellMeshToolTip
        Categories := array{AvatarCategory}
    ShellMesh<public>:?mesh_component = false

    # Interval for re-reading the active effects (seconds; after an effect event they are re-read on the next frame)
    BuffRefreshSeconds<private>:float = 0.5
    # Changes smaller than this are not written
    WriteEpsilon<private>:float = 0.002

    var<private> Motor:?character_motor_component = false
    var<private> Owner:?player = false
    var<private> Subscriptions:[]cancelable = array{}
    # The body's own core / shell materials (CoreSystem's core_cube_look)
    Look<private>:core_cube_look = core_cube_look{}
    # Current state look (after smoothing). false until the first frame
    var<private> Current:?avatar_core_state = false
    # The event flash, and its starting strength (0 to 1) and start time
    var<private> Flash:?avatar_core_flash = false
    var<private> FlashStrength:float = 0.0
    var<private> FlashStartSeconds:float = 0.0
    # Active effects (non-Instant, with a color). Most recently picked first
    var<private> Buffs:[]pickup_effect_component = array{}
    var<private> NextBuffRefreshSeconds:float = 0.0
    var<private> WasClearing:logic = false
    # Last written values (core color x3, intensity, pulse; shell color x3, opacity, rim light, flash strength)
    var<private> LastWritten:[]float = array{}

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        if (Found := Entity.FindCharacterMotorAbove[]):
            set Motor = option{Found}
            if (Player := Found.FindOwner[]):
                set Owner = option{Player}
        else:
            Print("[avatar_core_color_component] character_motor_component not found (place this on the same entity as the custom character's body)")

    # Materials are assigned and things start one frame after start (once the prefab's children are in the scene)
    OnSimulate<override>()<suspends>:void =
        Sleep(0.0)
        Start()

    OnEndSimulation<override>():void =
        for (Subscription : Subscriptions):
            Subscription.Cancel()
        set Subscriptions = array{}
        set Buffs = array{}
        (super:)OnEndSimulation()

    OnReceive<override>(SceneEvent:scene_event):logic =
        if (Request := core_respawn_request_event[SceneEvent]):
            if (IsMine[Request.Agent]):
                StartFlash(ThemeCoreHitFlash(), 1.0)
        else if (Respawned := core_respawned_event[SceneEvent]):
            if (IsMine[Respawned.Agent]):
                StartFlash(ThemeCoreRespawnFlash(), 1.0)
        else if (Changed := pickup_effect_owner_event[SceneEvent]):
            if (IsMine[Changed.Agent]):
                if (Changed.Notice = pickup_effect_notice.Started or Changed.Notice = pickup_effect_notice.Renewed):
                    OnPicked(Changed.Picked, Changed.Effect)
                # Re-read the active effects on the next frame (an ended effect may still be there)
                set NextBuffRefreshSeconds = 0.0
        false

    Start<private>():void =
        SetupMaterials()
        if (Found := Motor?):
            set Subscriptions += array{Found.PostMoveEvent.Subscribe(OnPostMove), Found.ActionEvent.Subscribe(OnAction), Found.LandedEvent.Subscribe(OnLanded)}

    # Creates materials just for this body and assigns them to the core / shell meshes
    SetupMaterials<private>():void =
        if (Mesh := CoreMesh?):
            CoreReady := Look.SetupCore(Mesh)
            if (not CoreReady?):
                Print("[avatar_core_color_component] CoreMesh is not an SM_Box mesh (the core color will not change)")
        else:
            Print("[avatar_core_color_component] CoreMesh is empty (the core color will not change)")
        if (Mesh := ShellMesh?):
            ShellReady := Look.SetupShell(Mesh)
            if (not ShellReady?):
                Print("[avatar_core_color_component] ShellMesh is not an SM_Box mesh (the shell color will not change)")
        else:
            Print("[avatar_core_color_component] ShellMesh is empty (the shell color will not change)")

    OnAction<private>(Action:character_action):void =
        if (Action = character_action.Jumped):
            StartFlash(ThemeCoreJumpFlash(), 1.0)
        else if (Action = character_action.AirJumped):
            StartFlash(ThemeCoreAirJumpFlash(), 1.0)
        else if (Action = character_action.Dashed):
            StartFlash(ThemeCoreDashFlash(), 1.0)

    # Landing: strength 0 to 1 for speeds from ThemeCoreLandMinSpeedCmPerSecond to ThemeCoreLandFullSpeedCmPerSecond
    OnLanded<private>(SpeedCmPerSecond:float):void =
        Range := Max(ThemeCoreLandFullSpeedCmPerSecond() - ThemeCoreLandMinSpeedCmPerSecond(), 1.0)
        Strength := Clamp((SpeedCmPerSecond - ThemeCoreLandMinSpeedCmPerSecond()) / Range, 0.0, 1.0)
        if (Strength > 0.0):
            StartFlash(ThemeCoreLandFlash(), Strength)

    # Picked up an orb: flashes in the color of the picked effect Picked (or the ThemeCorePickupFlash color if it has none), and moves the lasting effect Effect (the extended one on a re-pick) to the front (the shell color)
    OnPicked<private>(Picked:pickup_effect_component, Effect:pickup_effect_component):void =
        Style := ThemeCorePickupFlash()
        FlashColor := if (Found := EffectColor[Picked]) then Found else Style.Color
        StartFlash(avatar_core_flash{Color := FlashColor, Intensity := Style.Intensity, ShellFlash := Style.ShellFlash, Seconds := Style.Seconds}, 1.0)
        if (IsBuff[Effect]):
            Others := for (Each : Buffs, Each <> Effect):
                Each
            set Buffs = array{Effect} + Others

    # Effect color (AccentColor of the card_info_component on the effect prefab's root). Fails if there is no card_info_component
    EffectColor<private>(Effect:pickup_effect_component)<decides><transacts>:color =
        Effect.Entity.GetComponent[card_info_component].AccentColor

    # Succeeds if the effect changes the core / shell colors (active, not Instant, has a color)
    IsBuff<private>(Effect:pickup_effect_component)<decides><transacts>:void =
        Effect.IsActive[]
        not Effect.Instant?
        EffectColor[Effect]

    # Starts an event flash at strength Strength (0 to 1). Does nothing if the remainder of the current flash is stronger (a weak landing does not cancel the dash flash)
    StartFlash<private>(Style:avatar_core_flash, Strength:float):void =
        Now := GetSimulationElapsedTime()
        if (Active := Flash?, FlashWeight(Active, Now) > Strength):
            return
        set Flash = option{Style}
        set FlashStrength = Clamp(Strength, 0.0, 1.0)
        set FlashStartSeconds = Now

    # Current weight of the event flash (starts at FlashStrength, 0 after Seconds; fades with the square of the remainder)
    FlashWeight<private>(Style:avatar_core_flash, Now:float)<reads>:float =
        Progress := Clamp((Now - FlashStartSeconds) / Max(Style.Seconds, 0.01), 0.0, 1.0)
        Rest := 1.0 - Progress
        FlashStrength * Rest * Rest

    OnPostMove<private>(DeltaTime:float):void =
        if (Found := Motor?):
            Now := GetSimulationElapsedTime()
            Clearing := IsClearing()
            if (Clearing?, not WasClearing?):
                StartFlash(ThemeCoreClearFlash(), 1.0)
            set WasClearing = Clearing
            if (Now >= NextBuffRefreshSeconds):
                set NextBuffRefreshSeconds = Now + BuffRefreshSeconds
                RefreshBuffs()
            Target := PickState(Found, Clearing, Now)
            Blend := 1.0 - Exp(-Max(DeltaTime, 0.0) * ThemeCoreFadePerSecond())
            State := if (Previous := Current?) then AvatarMixState(Previous, Target, Blend) else Target
            set Current = option{State}
            WriteMaterials(State, Now)

    # true while the owner is in the clear sequence or on the result screen
    IsClearing<private>()<transacts>:logic =
        logic{Player := Owner?, (Player.HasPlayerTag[core_clearing_tag] or Player.HasPlayerTag[core_result_tag])}

    # Current state look (the target)
    #   Core: decided in the order clear → effect → ground (standing still to running) → air
    #   Shell: the color of the most recently picked effect and ThemeShellEffectOpacity if there is one, otherwise ThemeShellTint and ThemeShellOpacity (the effect color stays during the clear sequence too)
    PickState<private>(Found:character_motor_component, Clearing:logic, Now:float)<transacts>:avatar_core_state =
        Velocity := Found.GetVelocity()
        Speed := Sqrt(Velocity.Forward * Velocity.Forward + Velocity.Left * Velocity.Left)
        Run := Clamp(Speed / Max(ThemeCoreRunFullSpeedCmPerSecond(), 1.0), 0.0, 1.0)
        Grounded := logic{Found.IsGrounded[]}
        Moving := if (Grounded?) then Run else 1.0
        Rim := ThemeShellRimIdleIntensity() + (ThemeShellRimMoveIntensity() - ThemeShellRimIdleIntensity()) * Moving
        BuffColors := for (Effect : Buffs, Accent := EffectColor[Effect]):
            Accent
        var ShellTint:color = ThemeShellTint()
        var ShellOpacity:float = ThemeShellOpacity()
        if (Latest := BuffColors[0]):
            set ShellTint = MixColor(ThemeShellTint(), Latest, ThemeShellEffectTintStrength())
            set ShellOpacity = ThemeShellEffectOpacity()
        if (Clearing?):
            avatar_core_state{Color := AvatarCycleColor(ThemeCoreClearColors(), ThemeCoreClearCycleSeconds(), Now, ThemeCoreIdleColor()), Intensity := ThemeCoreClearIntensity(), Pulse := ThemeCoreClearPulse(), Rim := ThemeShellRimBuffIntensity(), ShellTint := ShellTint, ShellOpacity := ShellOpacity}
        else if (BuffColors.Length > 0):
            avatar_core_state{Color := AvatarCycleColor(BuffColors, ThemeCoreBuffCycleSeconds(), Now, ThemeCoreIdleColor()), Intensity := ThemeCoreBuffIntensity(), Pulse := ThemeCoreBuffPulse(), Rim := Max(Rim, ThemeShellRimBuffIntensity()), ShellTint := ShellTint, ShellOpacity := ShellOpacity}
        else if (Grounded?):
            avatar_core_state{Color := MixColor(ThemeCoreIdleColor(), ThemeCoreRunColor(), Run), Intensity := ThemeCoreIdleIntensity() + (ThemeCoreRunIntensity() - ThemeCoreIdleIntensity()) * Run, Pulse := ThemeCoreIdlePulse(), Rim := Rim, ShellTint := ShellTint, ShellOpacity := ShellOpacity}
        else:
            avatar_core_state{Color := ThemeCoreAirColor(), Intensity := ThemeCoreAirIntensity(), Pulse := ThemeCoreIdlePulse(), Rim := Rim, ShellTint := ShellTint, ShellOpacity := ShellOpacity}

    # Re-reads the active effects (pickup_effect_component under the owner's slot). Known effects keep their most-recently-picked order, ended ones are removed, and ones that were active before any event are appended
    RefreshBuffs<private>():void =
        if (Player := Owner?):
            Active := for (Effect : Entity.GetActivePickupEffects(Player), IsBuff[Effect]):
                Effect
            Known := for (Effect : Buffs, Active.Find[Effect]):
                Effect
            Unknown := for (Effect : Active, not Known.Find[Effect]):
                Effect
            set Buffs = Known + Unknown
        else:
            set Buffs = array{}

    # Writes to the core / shell materials, layering the event flash on top if there is one. Does not write if nothing changed from the last written values
    WriteMaterials<private>(State:avatar_core_state, Now:float):void =
        var CoreColor:color = State.Color
        var Intensity:float = State.Intensity
        var ShellFlash:float = 0.0
        if (Style := Flash?):
            Weight := FlashWeight(Style, Now)
            if (Weight > 0.0):
                set CoreColor = MixColor(State.Color, Style.Color, Weight)
                set Intensity = Max(State.Intensity, State.Intensity + (Style.Intensity - State.Intensity) * Weight)
                set ShellFlash = Style.ShellFlash * Weight
            else:
                set Flash = false
        Tint := MixColor(State.ShellTint, CoreColor, ThemeShellTintCoreMix())
        Values := array{CoreColor.R, CoreColor.G, CoreColor.B, Intensity, State.Pulse, Tint.R, Tint.G, Tint.B, State.ShellOpacity, State.Rim, ShellFlash}
        if (not ShouldWrite(Values)?):
            return
        set LastWritten = Values
        Look.Write(CoreColor, Intensity, State.Pulse, Tint, State.ShellOpacity, State.Rim, ShellFlash)

    # true if Values differ from the last written values by more than WriteEpsilon (or nothing has been written yet)
    ShouldWrite<private>(Values:[]float)<transacts>:logic =
        if (LastWritten.Length <> Values.Length):
            return true
        var Changed:logic = false
        for (Index -> Value : Values, Old := LastWritten[Index], Abs(Value - Old) > WriteEpsilon):
            set Changed = true
        Changed

    IsMine<private>(Agent:agent)<decides><transacts>:void =
        Player := Owner?
        Player = Agent


# The state look blended from A to B by T
AvatarMixState<internal>(A:avatar_core_state, B:avatar_core_state, T:float)<computes>:avatar_core_state =
    avatar_core_state:
        Color := MixColor(A.Color, B.Color, T)
        Intensity := A.Intensity + (B.Intensity - A.Intensity) * T
        Pulse := A.Pulse + (B.Pulse - A.Pulse) * T
        Rim := A.Rim + (B.Rim - A.Rim) * T
        ShellTint := MixColor(A.ShellTint, B.ShellTint, T)
        ShellOpacity := A.ShellOpacity + (B.ShellOpacity - A.ShellOpacity) * T

# The color at time Now when cycling through Colors every Seconds. Fallback if Colors is empty
AvatarCycleColor<internal>(Colors:[]color, Seconds:float, Now:float, Fallback:color)<reads>:color =
    if (Step := Floor[Now / Max(Seconds, 0.05)], Index := Mod[Step, Colors.Length], Picked := Colors[Index]) then Picked else Fallback
