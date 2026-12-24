using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { Library.SceneGraphSystem }
using { Library.SessionSystem }
using { _Test }

# Role: verification of SessionSystem. Checks the real environment (a session started from UEFN is Edit), emulation inside a scope (session_environment_override_component),
#   and the gate (session_environment_gate_component) removing an entity that is not kept in the emulated environment while keeping one that is
# Test level: place this test component anywhere (it builds its own scopes at runtime). Start the session from UEFN (Edit)
# Result: [TEST] SessionSystem in the output log
session_system_test_component<public> := class<final_super>(component):

    OnSimulate<override>()<suspends>:void =
        Results := test_log{Name := "SessionSystem"}
        TickEvents.PrePhysics.Await()
        Actual := GetActualSessionEnvironment()
        Results.Check("a session started from UEFN is Edit (got {SessionEnvironmentName(Actual)})", if (Actual = session_environment.Edit) then true else false)
        if (Simulation := Entity.GetSimulationEntity[]):
            # Scope emulating Live: a gate with the defaults (Edit only) removes its entity, a gate with InLive keeps it
            LiveScope := MakeScope(session_environment_emulation.Live)
            Simulation.AddEntities(array{LiveScope})
            Probe := entity{}
            LiveScope.AddEntities(array{Probe})
            Results.Check("emulated Live is seen inside the scope", if (Probe.GetSessionEnvironment() = session_environment.Live) then true else false)
            Results.Check("IsEditSession fails while emulating Live", if (Probe.IsEditSession[]) then false else true)
            Results.Check("IsLiveSession succeeds while emulating Live", if (Probe.IsLiveSession[]) then true else false)
            EditOnly := entity{}
            EditOnly.AddComponents(array{session_environment_gate_component{Entity := EditOnly}})
            KeptInLive := entity{}
            KeptInLive.AddComponents(array{session_environment_gate_component{Entity := KeptInLive, InLive := true}})
            LiveScope.AddEntities(array{EditOnly, KeptInLive})
            TickEvents.PrePhysics.Await()
            Results.Check("the Edit-only gate removed its entity under emulated Live", if (EditOnly.GetParent[]) then false else true)
            Results.Check("the gate with InLive kept its entity under emulated Live", if (KeptInLive.GetParent[]) then true else false)
            # Scope with Actual: the real environment (Edit) is seen, and the Edit-only gate keeps its entity
            ActualScope := MakeScope(session_environment_emulation.Actual)
            Simulation.AddEntities(array{ActualScope})
            KeptInEdit := entity{}
            KeptInEdit.AddComponents(array{session_environment_gate_component{Entity := KeptInEdit}})
            ActualScope.AddEntities(array{KeptInEdit})
            TickEvents.PrePhysics.Await()
            Results.Check("Actual gives the real environment", if (KeptInEdit.GetSessionEnvironment() = Actual) then true else false)
            Results.Check("the Edit-only gate kept its entity in Edit", if (KeptInEdit.GetParent[]) then true else false)
            LiveScope.RemoveFromParent()
            ActualScope.RemoveFromParent()
        else:
            Results.Fail("setup", "not in the world")
        if (Results.Finish[]) {}

    # A scope root (game_scope_component) with a session_environment_override_component set to Emulate
    MakeScope<private>(Emulate:session_environment_emulation):entity =
        Scope := entity{}
        Scope.AddComponents(array{game_scope_component{Entity := Scope}, session_environment_override_component{Entity := Scope, Emulate := Emulate}})
        Scope
