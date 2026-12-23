# SessionSystem

Tells which **session environment** the game is running in and shows or removes content per environment, with a way to **emulate** the other environments from UEFN.

| Environment | `session_environment` | When |
|---|---|---|
| Edit | `session_environment.Edit` | a session started from UEFN |
| Private | `session_environment.Private` | a playtest |
| Live | `session_environment.Live` | the published island |

Typical use: debug maps, test props and development tools (such as the MCPSystem inbox) exist only in Edit, so a playtest or the published island never shows or runs them.

Verified against **UEFN v43.00** with the standalone type checker only (⚠ Unverified in a session: see "Verifying").

## Contents
| File | Contents |
|---|---|
| `SessionEnvironment.verse` | `GetActualSessionEnvironment`, `GetSessionEnvironment`, `IsEditSession`, `IsLiveSession`, `SessionEnvironmentName`, the emulation enum `session_environment_emulation` and `session_environment_override_component` |
| `SessionEnvironmentGateComponent.verse` | `session_environment_gate_component` (keeps its entity only in the environments that are on) |
| `TooltipKit` | descriptions shown in the editor |

Depends on SceneGraphSystem only (`FindScopedComponent`).

## Placement
```
Debug_Map (top level)                     ← removed at start outside Edit
  session_environment_gate_component (InEdit = on, InPrivate = off, InLive = off)
  ... the debug content (children, components)
Session_Environment (top level, optional) ← only while checking Private / Live from UEFN
  session_environment_override_component (Emulate = Live)
```
- Put the gate on the **root** of what to keep or remove. Prefer a top-level entity: removing it disturbs nothing else, and lookups by tag or component simply stop finding it (nothing else needs to know about the environment).
- Place at most one override per world (or per scope, `game_scope_component`).

## Settings (@editable)
- `session_environment_gate_component.InEdit : logic = true`, `InPrivate : logic = false`, `InLive : logic = false` — the environments in which the entity is kept.
- `session_environment_override_component.Emulate : session_environment_emulation = Actual` — `Actual` (the real environment), `Edit`, `Private`, `Live`.

## Public API
```verse
GetActualSessionEnvironment<public>()<transacts>:session_environment                       # GetSession().Environment(); ignores the override
(InEntity:entity).GetSessionEnvironment<public>()<transacts>:session_environment             # the real one, or the emulated one (only while the real one is Edit)
(InEntity:entity).IsEditSession<public>()<decides><transacts>:void                           # for debug features
(InEntity:entity).IsLiveSession<public>()<decides><transacts>:void
SessionEnvironmentName<public>(InEnvironment:session_environment)<computes>:string             # "Edit" / "Private" / "Live" for logs
session_environment_gate_component.IsAllowedIn<public>(InEnvironment:session_environment)<decides><transacts>:void
```
Code that needs the environment asks through `GetSessionEnvironment` / `IsEditSession` (not `GetSession().Environment()` directly), so that the emulation reaches it too.

## Requirements and caveats
- **Emulation only ever applies in Edit.** A playtest or the published island always reports its real environment, so an override left in the level cannot turn Edit-only content on there.
- The gate reads the environment once, at the start of the simulation. Restart the session after changing `Emulate`.
- ⚠ Unverified: other components of a gated entity may already have begun (`OnBeginSimulation`) before the gate removes it; they get `OnEndSimulation` right after. Code that must never run outside Edit, not even for a moment, should also check `IsEditSession` itself.
- ⚠ Unverified: whether a level entity removed by the gate comes back on a round reset (if it does, its gate removes it again).
- ⚠ Unverified: how Private and Live are reported on a real playtest / the published island (only Edit has been seen). The API is `(Session:session).Environment()<transacts>` (`@available {MinUploadedAtFNVersion := 3800}`).

## Verifying
- `_Test/SessionSystemTest` (`session_system_test_component`): place it anywhere and start a session from UEFN. It builds scopes at runtime, emulates Live and Actual, and checks the gate removing and keeping entities.
- To see the real content per environment, place `session_environment_override_component` with `Emulate = Private` or `Live` and restart the session.

## Changelog
- 1.0.0 (2026-11-11): first version.
