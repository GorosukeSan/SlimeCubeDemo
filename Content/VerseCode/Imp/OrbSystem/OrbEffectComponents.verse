using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { /Verse.org/Random }
using { Library.ActivationSystem }
using { Library.PlayerSystem }
using { Library.SceneGraphSystem }
using { Library.CharacterSystem }
using { Library.CharacterSystem.MoveKit }
using { Library.PickupSystem }
using { CoreSystem }
using { OrbSystem.TooltipKit }

# What it does: the orb effect "shorten the time". On the activation signal (effect start), if the effect's owner is playing a map (core_playing_tag), sends core_time_bonus_request_event to that player's body (the component that runs the body's flow shortens the time by Seconds)
# Placement: the root or a child of the effect prefab (the Library's pickup_effect_component on the root, with Instant on)
# When: once on the activation signal (the deactivation signal does not undo it)
orb_time_bonus_component<public> := class<final_super>(component):

    # Seconds to subtract. Default 3
    @editable_number(float):
        ToolTip := TimeBonusSecondsToolTip
        Categories := array{OrbCategory}
        MinValue := option{0.0}
        MaxValue := option{600.0}
    Seconds<public>:float = 3.0

    OnReceive<override>(SceneEvent:scene_event):logic =
        if (activated_event[SceneEvent]):
            if (Agent := Entity.FindEffectAgent[SceneEvent], Agent.HasPlayerTag[core_playing_tag], Motor := Entity.FindCharacterMotorFor[Agent]):
                Motor.Entity.SendDown(core_time_bonus_request_event{Sender := Self, Agent := Agent, Seconds := Seconds})
        false

# What it does: the orb effect "make this the checkpoint". On the activation signal (effect start), if the effect's owner is playing a map, sends core_respawn_point_request_event to that player's body (the component that runs the body's flow changes the respawn point)
#   Position: with AtPlayer off, the position of the orb that was picked up (the effect's GetOriginTransform); with it on, the body's feet at the moment of pickup. Both + RespawnOffsetCm. Facing is the body's current facing
# Placement: the root or a child of the effect prefab (the Library's pickup_effect_component on the root, with Instant on)
# When: once on the activation signal
orb_checkpoint_here_component<public> := class<final_super>(component):

    # Offset of the return position (cm, world axes). Default 5 up
    @editable:
        ToolTip := CheckpointHereOffsetToolTip
        Categories := array{OrbCategory}
    RespawnOffsetCm<public>:vector3 = vector3{Up := 5.0}
    # On: the body's feet at the moment of pickup become the respawn point. Off: the position of the orb that was picked up. Default off
    @editable:
        ToolTip := CheckpointHereAtPlayerToolTip
        Categories := array{OrbCategory}
    AtPlayer<public>:logic = false

    OnReceive<override>(SceneEvent:scene_event):logic =
        if (activated_event[SceneEvent]):
            if (Agent := Entity.FindEffectAgent[SceneEvent], Agent.HasPlayerTag[core_playing_tag], Motor := Entity.FindCharacterMotorFor[Agent]):
                Base := if (not AtPlayer?, Effect := Entity.FindPickupEffect[]) then Effect.GetOriginTransform().Translation else Motor.Entity.GetGlobalTranslation()
                Yaw := Motor.Entity.GetGlobalTransform().Rotation.GetYawPitchRollDegrees()(0)
                Motor.Entity.SendDown(core_respawn_point_request_event{Sender := Self, Agent := Agent, RespawnPosition := Base + RespawnOffsetCm, RespawnYawDegrees := Yaw})
        false

# What it does: the orb effect "rope swing". From the activation signal (effect start) to the deactivation signal (effect end), the effect's owner can swing:
#   it holds character_swing_component.Grant on that player's body (the item button shoots the rope in the air and releases it; that input is handled outside this folder)
# Placement: the root or a child of the effect prefab (the Library's pickup_effect_component on the root decides how long it lasts)
# When: from the activation signal to the deactivation signal (or until this component stops)
orb_swing_effect_component<public> := class<final_super>(component):

    var<private> Hold:?cancelable = false

    OnReceive<override>(SceneEvent:scene_event):logic =
        if (activated_event[SceneEvent]):
            if (not Hold?, Agent := Entity.FindEffectAgent[SceneEvent], Motor := Entity.FindCharacterMotorFor[Agent], Swing := Motor.Entity.GetComponent[character_swing_component]):
                set Hold = option{Swing.Grant()}
        else if (deactivated_event[SceneEvent]):
            Drop()
        false

    OnEndSimulation<override>():void =
        Drop()
        (super:)OnEndSimulation()

    Drop<private>():void =
        Hold.CancelIfSet()
        set Hold = false

# What it does: the orb effect "something random". On the activation signal (effect start), picks one of Effects at random and gives it to the
#   effect's owner as if they had picked that item up (the Library's GrantPickupEffect: it shows in the HUD and counts as that item everywhere)
# Placement: the root or a child of the effect prefab (the Library's pickup_effect_component on the root, with Instant on)
# When: once on the activation signal
orb_random_effect_component<public> := class<final_super>(component):

    # The effect prefabs to choose from (each as likely as the others; list one twice to make it twice as likely)
    @editable:
        ToolTip := RandomEffectsToolTip
        Categories := array{OrbCategory}
    Effects<public>:[]concrete_subtype(entity) = array{}

    OnReceive<override>(SceneEvent:scene_event):logic =
        if (activated_event[SceneEvent]):
            if (Effects.Length > 0, Agent := Entity.FindEffectAgent[SceneEvent], Picked := Effects[GetRandomInt(0, Effects.Length - 1)]):
                Origin := if (Own := Entity.FindPickupEffect[]) then Own.GetOriginTransform() else Entity.GetGlobalTransform()
                Source:?entity = if (Own := Entity.FindPickupEffect[], Found := Own.FindSource[]) then option{Found} else false
                Entity.GrantPickupEffect(Agent, Picked, Origin, Source)
        false

# The player receiving the effect: whoever caused the activation signal (the effect's owner), or else the owner of this entity (under a player's slot). Fails if neither exists
(InEntity:entity).FindEffectAgent<internal>(SceneEvent:scene_event)<decides><transacts>:agent =
    if (Agent := SceneEvent.FindActivatingAgent[]) then Agent else InEntity.FindOwningPlayer[]
