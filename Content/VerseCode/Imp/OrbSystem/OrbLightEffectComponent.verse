using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { Library.ActivationSystem }
using { Library.PlayerSystem }
using { Library.CharacterSystem }
using { Library.PickupSystem }
using { CoreSystem }

# What it does: the orb effect "light". From the activation signal (effect start) to the deactivation signal (effect end), turns on the carried light (CoreSystem's core_carried_light_component; the avatar's light derives from it) of the effect owner's body
#   The body is the custom character (FindCharacterMotorFor) of whoever caused the activation signal, or else of this entity's owner (under a player's slot). The light is found among that body's descendants (FindCarriedLight)
#   The light is asked through a request (the cancelable returned by Acquire), so stacked light effects keep it on until the last one ends
#   Every way an effect ends is a deactivation signal (timeout, EndPickupEffectsFor on a state change, the reset on respawn). The request is also always released when stopping (OnEndSimulation)
# Placement: the root or a child of the effect prefab (the Library's pickup_effect_component on the root). PF_Effect_Light (permanent; for a map's default_items) / PF_Effect_Light_Timed (20 seconds; for orbs)
# When: from the activation signal to the deactivation signal
# Requires: the body (PF_Character) has Char_Light (a sphere_light_component with a carried light component)
orb_light_effect_component<public> := class<final_super>(component):

    var<private> Request:?cancelable = false

    OnReceive<override>(SceneEvent:scene_event):logic =
        if (activated_event[SceneEvent]):
            Begin(SceneEvent)
        else if (deactivated_event[SceneEvent]):
            Release()
        false

    OnEndSimulation<override>():void =
        Release()
        (super:)OnEndSimulation()

    # Succeeds if it is keeping the light on now
    IsLighting<public>()<decides><transacts>:void =
        Request?

    Begin<private>(SceneEvent:scene_event):void =
        if (Request?):
            return
        if (Agent := Entity.FindEffectAgent[SceneEvent], Motor := Entity.FindCharacterMotorFor[Agent], Light := Motor.Entity.FindCarriedLight[]):
            set Request = option{Light.Acquire()}
        else:
            Print("[orb_light_effect_component] The carried light (core_carried_light_component) was not found on the owner's body (check that PF_Character has Char_Light)")

    Release<private>():void =
        if (Found := Request?):
            Found.Cancel()
        set Request = false
