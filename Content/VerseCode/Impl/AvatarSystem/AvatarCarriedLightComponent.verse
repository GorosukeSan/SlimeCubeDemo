using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { Library.SceneGraphSystem }
using { CoreSystem }

# What it does: the light the custom character carries (the "Light" item). Turns on the sphere_light_component on the same entity while there are requests
#   Requests: the cancelable returned by Acquire (Cancel withdraws it). The light is on while at least one request remains and goes out when all are withdrawn (picking up stacked light effects keeps it on until the last one ends)
#   On / off: the brightness level (0 to 1) moves smoothly over CarriedLightFadeInSeconds / FadeOutSeconds, and Intensity = CarriedLightIntensity × level² × flicker (every frame; Sleep(0.0)). Disabled when the level is 0
#   Lit range: GetRadiusCm = CarriedLightRevealRadiusCm × level (used by GimmickSystem's gimmick_light_reveal_component for platforms revealed by light; the range shrinks as the light fades)
#   At start it registers itself in the SlimeCube light source table (RegisterLightSource) and unregisters when it stops. The color and reach (AttenuationRadius) are also written at start from the AvatarSystem theme (AvatarTheme.verse)
# Placement: Char_Light, a direct child of the body root of the loadout prefab (PF_Character), at the core height of 55 cm; the same entity as sphere_light_component (one light_component per entity)
#   Do not put it under Char_Look (Look squashes, stretches and turns).
# When: from when the loadout is attached until it is removed. Off at first
# Requested by: OrbSystem's orb_light_effect_component (the "Light" effect). To find it from outside the body: Motor.Entity.FindCarriedLight[] (CoreSystem; returns the base core_carried_light_component)
# Tags: avatar_carried_light_tag on this entity
# From outside: Acquire / IsLit / GetRadiusCm / GetLightPosition / GetLevel / IsRequested
# ⚠ Unverified: whether writing the sphere_light_component Intensity every frame changes it without flickering. The cost of one shadow-casting point light per player (turn shadows off for large player counts)
avatar_carried_light_component<public> := class<final_super>(core_carried_light_component, core_light_source):

    RoleTags<private>:core_entity_tags = core_entity_tags{}
    var<private> Light:?sphere_light_component = false
    var<private> Registration:?core_light_registration = false
    # Number of requests not yet withdrawn
    var<private> Requests:int = 0
    # Brightness level (0 to 1)
    var<private> Level:float = 0.0

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        RoleTags.Add(Entity, avatar_carried_light_tag{})
        if (Found := Entity.GetComponent[sphere_light_component]):
            set Light = option{Found}
            set Found.ColorFilter = CarriedLightColor()
            set Found.AttenuationRadius = option{CarriedLightAttenuationCm()}
            set Found.Intensity = 0.0
            Found.Disable()
        else:
            Print("[avatar_carried_light_component] No sphere_light_component on the same entity (Char_Light in the character prefab needs one)")
        set Registration = option{RegisterLightSource(Self)}

    OnEndSimulation<override>():void =
        if (Found := Registration?):
            Found.Unregister()
        set Registration = false
        set Requests = 0
        set Level = 0.0
        if (Found := Light?):
            set Found.Intensity = 0.0
            Found.Disable()
        set Light = false
        RoleTags.RemoveAll()
        (super:)OnEndSimulation()

    OnSimulate<override>()<suspends>:void =
        var LastSeconds:float = GetSimulationElapsedTime()
        loop:
            if (Requests = 0, Level <= 0.0):
                # Off: just check for requests now and then
                Sleep(CarriedLightIdleSeconds())
                set LastSeconds = GetSimulationElapsedTime()
            else:
                Sleep(0.0)
                Now := GetSimulationElapsedTime()
                Step(Max(Now - LastSeconds, 0.0), Now)
                set LastSeconds = Now

    # Requests the light to be on. Cancel on the returned cancelable withdraws it (safe to call more than once). The light is on while at least one request remains
    Acquire<override>()<transacts>:cancelable =
        set Requests += 1
        avatar_carried_light_request{Light := Self}

    # Withdraws one request (from avatar_carried_light_request.Cancel)
    DropRequest<internal>()<transacts>:void =
        if (Requests > 0):
            set Requests -= 1

    # Succeeds if the light is on now (including while fading in or out)
    IsLit<override>()<decides><transacts>:void =
        Level > 0.0

    # Center of the light (world, cm)
    GetLightPosition<override>()<transacts>:vector3 =
        Entity.GetGlobalTranslation()

    # Radius lit right now (cm)
    GetRadiusCm<override>()<transacts>:float =
        CarriedLightRevealRadiusCm() * Level

    # Brightness level (0 to 1)
    GetLevel<public>()<transacts>:float =
        Level

    # Succeeds if there is at least one request
    IsRequested<public>()<decides><transacts>:void =
        Requests > 0

    # Moves the level toward its target (1 with requests, 0 without) by DeltaSeconds and writes it to the light
    Step<private>(DeltaSeconds:float, Now:float):void =
        if (Requests > 0):
            set Level = Min(Level + DeltaSeconds / Max(CarriedLightFadeInSeconds(), 0.01), 1.0)
        else:
            set Level = Max(Level - DeltaSeconds / Max(CarriedLightFadeOutSeconds(), 0.01), 0.0)
        if (Found := Light?):
            if (Level > 0.0):
                Phase := Now * CarriedLightFlickerHz() * 2.0 * PiFloat
                Flicker := 1.0 + CarriedLightFlicker() * (0.65 * Sin(Phase) + 0.35 * Sin(Phase * 2.7 + 1.3))
                set Found.Intensity = CarriedLightIntensity() * Level * Level * Flicker
                if (not Found.IsEnabled[]):
                    Found.Enable()
            else:
                set Found.Intensity = 0.0
                Found.Disable()

# The cancelable returned by avatar_carried_light_component.Acquire for withdrawing the request (runtime only)
avatar_carried_light_request<internal> := class<internal>(cancelable):
    Light<internal>:avatar_carried_light_component
    var<private> Canceled:logic = false

    Cancel<override>()<transacts>:void =
        if (not Canceled?):
            set Canceled = true
            Light.DropRequest()
