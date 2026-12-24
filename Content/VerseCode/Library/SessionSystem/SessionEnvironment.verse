using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { Library.SceneGraphSystem }
using { Library.SessionSystem.TooltipKit }

# Which session environment to pretend to be in (session_environment_override_component.Emulate)
#   Actual: the real one (GetSession().Environment()). Edit / Private / Live: pretend to be in that environment
session_environment_emulation<public> := enum:
    Actual
    Edit
    Private
    Live

# Role: makes the session pretend to be in another environment (Private = playtest, Live = published), to check from UEFN what a playtest or the published island would show
#   Everything that asks through GetSessionEnvironment / IsEditSession (session_environment_gate_component included) sees the emulated environment
# Placement: one per world (or per scope, game_scope_component), on any entity. A top-level entity of its own keeps the editor lock (Lore) small
# When: read when someone asks (GetSessionEnvironment). The gate reads it once at start, so restart the session after changing Emulate
# Requirements / notes: only applies while the real environment is Edit. A playtest (Private) and the published island (Live) always report their real environment,
#   so an override left in the level can never turn on Edit-only features there
session_environment_override_component<public> := class<final_super>(component):

    # Environment to pretend to be in. Actual = no emulation. Default Actual
    @editable:
        ToolTip := SessionEmulateToolTip
        Categories := array{SessionCategory}
    Emulate<public>:session_environment_emulation = session_environment_emulation.Actual

# The real environment of this session (Edit = started from UEFN, Private = playtest, Live = published). Ignores session_environment_override_component
GetActualSessionEnvironment<public>()<transacts>:session_environment =
    GetSession().Environment()

# The environment this session behaves as: the real one, or the emulated one when the real one is Edit and a session_environment_override_component
#   in InEntity's scope (the world without a scope; FindScopedComponent) has Emulate other than Actual
(InEntity:entity).GetSessionEnvironment<public>()<transacts>:session_environment =
    Actual := GetActualSessionEnvironment()
    if (Actual = session_environment.Edit, Override := InEntity.FindScopedComponent[session_environment_override_component]):
        EmulatedEnvironment(Override.Emulate, Actual)
    else:
        Actual

# Emulate as a session_environment (Actual gives back Actual)
EmulatedEnvironment<internal>(Emulate:session_environment_emulation, Actual:session_environment)<computes>:session_environment =
    case (Emulate):
        session_environment_emulation.Edit => session_environment.Edit
        session_environment_emulation.Private => session_environment.Private
        session_environment_emulation.Live => session_environment.Live
        session_environment_emulation.Actual => Actual

# Succeeds when the session behaves as Edit (GetSessionEnvironment). Use it for debug features: shown and running only while developing in UEFN
(InEntity:entity).IsEditSession<public>()<decides><transacts>:void =
    InEntity.GetSessionEnvironment() = session_environment.Edit

# Succeeds when the session behaves as Live, the published island (GetSessionEnvironment)
(InEntity:entity).IsLiveSession<public>()<decides><transacts>:void =
    InEntity.GetSessionEnvironment() = session_environment.Live

# Name of the environment for logs ("Edit" / "Private" / "Live")
SessionEnvironmentName<public>(InEnvironment:session_environment)<computes>:string =
    case (InEnvironment):
        session_environment.Edit => "Edit"
        session_environment.Private => "Private"
        session_environment.Live => "Live"
