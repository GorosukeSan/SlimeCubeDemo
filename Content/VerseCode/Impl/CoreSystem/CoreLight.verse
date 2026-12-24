using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }

# The shared interface connecting SlimeCube "light sources" with "things visible only when lit" (it crosses folders, so it lives in CoreSystem)
# What it does: types and functions only. Nothing is placed in the level
#   A light source (a component implementing core_light_source; e.g. the light a body carries) registers itself in the session table at start (RegisterLightSource) and unregisters when it stops
#   A lit-only thing (e.g. a platform that shows only while lit) reads only the sources that are lit now (GetLitLightSources) and compares distances (no tag search of the world each time)
# The table is per session (weak_map(session, ...)). weak_map(player, ...) would be treated as save data, so it is not used
# Dependency direction: the folders of the light sources and of the lit-only things do not use each other. Both look only here

# A light a body carries that others may ask to be on (the base class; the body's own light derives from it). Whoever wants it on
#   (e.g. an item's effect) finds it under the body with FindCarriedLight and keeps the cancelable Acquire returns
core_carried_light_component<public> := class<abstract><final_super>(component):
    # Requests the light to be on. Cancel on the returned cancelable withdraws it. The light is on while at least one request remains
    Acquire<public>()<transacts>:cancelable

# The carried light under InEntity (the body). Fails if there is none
(InEntity:entity).FindCarriedLight<public>()<decides><transacts>:core_carried_light_component =
    Found := for (Light : InEntity.FindDescendantComponents(core_carried_light_component)):
        Light
    Found[0]

# A light source
core_light_source<public> := interface:
    # Succeeds if it is lit now (including while turning on or fading out)
    IsLit<public>()<decides><transacts>:void
    # Center of the light (world, cm)
    GetLightPosition<public>()<transacts>:vector3
    # Radius lit right now (cm). Small while turning on or fading out, 0 when off
    GetRadiusCm<public>()<transacts>:float

# One registration. Unregister removes it from the table (safe to call repeatedly)
core_light_registration<public> := class<unique>:
    # The registered source
    Source<public>:core_light_source

    # Removes it from the table
    Unregister<public>()<transacts>:void =
        Registry := GetLightRegistry()
        set Registry.Entries = for (Each : Registry.Entries, Each <> Self):
            Each

# Contents of the per-session table
core_light_registry<internal> := class:
    var Entries<internal>:[]core_light_registration = array{}

# The per-session table (weak_map(session, ...); not save data)
var LightRegistryTable<internal>:weak_map(session, core_light_registry) = map{}

# The table of the current session (created and stored if missing)
GetLightRegistry<internal>()<transacts>:core_light_registry =
    if (Found := LightRegistryTable[GetSession()]):
        Found
    else:
        Made := core_light_registry{}
        if (set LightRegistryTable[GetSession()] = Made) {}
        Made

# Registers Source in the table. Unregister on the returned core_light_registration removes it (always do so when stopping)
RegisterLightSource<public>(Source:core_light_source)<transacts>:core_light_registration =
    Registry := GetLightRegistry()
    Made := core_light_registration{Source := Source}
    set Registry.Entries += array{Made}
    Made

# The registered sources that are lit now (in registration order)
GetLitLightSources<public>()<transacts>:[]core_light_source =
    for (Each : GetLightRegistry().Entries, Each.Source.IsLit[]):
        Each.Source
