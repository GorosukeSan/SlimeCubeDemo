using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { Library.ActivationSystem }
using { Package.CharacterSystem }
using { CoreSystem }
using { GimmickSystem.TooltipKit }
using { GimmickSystem.TagKit }

# What it does: a hidden platform (Kind = hidden in the level editor). Starts in the StartVisible state (hidden by default: invisible, no collision, no touch), flips on an activation signal, and returns to the initial state on a deactivation signal or a map reset
#   The signals come from the pickup_stage_target_component (Group) on the same entity, which relays an orb effect (pickup_stage_signal_component). Example: PF_Effect_RevealPlatforms shows that map's Group = reveal platforms for 10 seconds
# Placement: the block's entity (same entity as gimmick_block_component, the mesh, character_surface_component and pickup_stage_target_component)
# When: set to the initial state at start, then on every signal
# Tags: gimmick_reveal_tag on this entity (derived from core_block_tag; gimmick_block_component's core_block_tag is also attached)
# ⚠ Unverified: hiding relies on Disable + Collidable = false stopping the custom character's sweep; see the note on SetBlockPresence in GimmickShared.verse
gimmick_reveal_component<public> := class<final_super>(component, core_resettable):

    # On: visible at first and vanishes on the activation signal (a vanishing platform). Off: hidden at first and appears on the activation signal (a hidden platform). Default off
    @editable:
        ToolTip := RevealStartVisibleToolTip
        Categories := array{GimmickCategory}
    StartVisible<public>:logic = false

    RoleTags<private>:core_entity_tags = core_entity_tags{}

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        RoleTags.Add(Entity, gimmick_reveal_tag{})
        Show(StartVisible)

    OnEndSimulation<override>():void =
        RoleTags.RemoveAll()
        (super:)OnEndSimulation()

    OnReceive<override>(SceneEvent:scene_event):logic =
        if (activated_event[SceneEvent]):
            Show(logic{not StartVisible?})
            if (not StartVisible?):
                spawn{Entity.PlayBlockBurst(GimmickBurstAppear())}
        else if (deactivated_event[SceneEvent]):
            Show(StartVisible)
        false

    # Returns to the initial state (core_resettable)
    Reset<override>():void =
        Show(StartVisible)

    # Shows or hides the mesh and touch box on the same entity
    Show<private>(Visible:logic):void =
        Entity.SetBlockPresence(Visible, Visible)
