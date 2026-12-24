using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { Library.SessionSystem.TooltipKit }

# Role: keeps this entity (and everything under it) only in the session environments that are turned on, and removes it from the world in the others
#   For debug content: a debug map, test props, the MCP inbox. Nothing else needs to know; lookups by tag or component simply no longer find it
# Placement: attach to the root entity of what to keep or remove (a top-level entity is best: removing it disturbs nothing else)
# When: once, at the start of the simulation (OnBeginSimulation). The environment comes from GetSessionEnvironment, so session_environment_override_component can emulate Private / Live
# From outside: IsAllowedIn[Environment] (whether this gate keeps the entity in that environment)
# Requirements / notes: the defaults keep the entity only in Edit (InEdit on, InPrivate / InLive off)
#   ⚠ Unverified: other components of this entity may already have begun (OnBeginSimulation) before it is removed; they get OnEndSimulation right after.
#   Code that must never run outside Edit, not even for a moment, should also ask IsEditSession itself
#   ⚠ Unverified: whether an entity placed in the level comes back on a round reset (it would be removed again, since this component begins again with it)
session_environment_gate_component<public> := class<final_super>(component):

    # Keep it in Edit (a session started from UEFN). Default on
    @editable:
        ToolTip := SessionGateInEditToolTip
        Categories := array{SessionCategory}
    InEdit<public>:logic = true

    # Keep it in Private (a playtest). Default off
    @editable:
        ToolTip := SessionGateInPrivateToolTip
        Categories := array{SessionCategory}
    InPrivate<public>:logic = false

    # Keep it in Live (the published island). Default off
    @editable:
        ToolTip := SessionGateInLiveToolTip
        Categories := array{SessionCategory}
    InLive<public>:logic = false

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        Current := Entity.GetSessionEnvironment()
        if (not IsAllowedIn[Current]):
            Print("[session_environment_gate_component] Not kept in {SessionEnvironmentName(Current)}: removed from the world")
            Entity.RemoveFromParent()

    # Succeeds when this gate keeps its entity in InEnvironment
    IsAllowedIn<public>(InEnvironment:session_environment)<decides><transacts>:void =
        Kept := case (InEnvironment):
            session_environment.Edit => InEdit
            session_environment.Private => InPrivate
            session_environment.Live => InLive
        Kept?
