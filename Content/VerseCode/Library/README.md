# Library

The foundation: helpers and base parts that every package uses. Install all of it. It never refers to `Package` or `Impl`.

| System | What it does |
|---|---|
| [AbilitySystem](AbilitySystem/README.md) | the base of abilities (`ability_component`) and the parts that decide who gets them |
| [ActivationSystem](ActivationSystem/README.md) | activation / deactivation signals (including `activated_by_agent_event`, which tells who triggered it), activate on begin, enable / disable on the signal |
| [ConditionSystem](ConditionSystem/README.md) | condition base, all / any, satisfied by a received scene_event (`event_received_condition_component`) |
| [EnergySystem](EnergySystem/README.md) | an amount that abilities use up and other parts restore |
| [GridSystem](GridSystem/README.md) | grid positions, reserving cells, paths |
| [InputSystem](InputSystem/README.md) | input helpers (`AwaitPlayerInput`, etc.), input parts, ready-up |
| [ItemSystem](ItemSystem/README.md) | inventory items: who holds one, granting, equip rules |
| [MovementSystem](MovementSystem/README.md) | position, velocity, view direction and lift of Fortnite characters |
| [PlayerSystem](PlayerSystem/README.md) | participant slots, per-player views, tags, owner (`FindOwningPlayer`), body (`possessable_component`), things attached to a player, reactions to Fortnite character motion, conditions on the player count / group count (`player_count_condition_component` / `player_group_count_condition_component`) |
| [SceneGraphSystem](SceneGraphSystem/README.md) | scopes (`game_scope_component`), finding one thing in the scope / finding and remembering it (`ResolveScopedComponent` / `AwaitScopedComponent`) / sending, finding from the nearest ancestor (`FindNearestAncestorComponent`), cancelable, map helpers, small math helpers (angles, directions, easing, colors) |
| [SessionSystem](SessionSystem/README.md) | the session environment (Edit = started from UEFN / Private = playtest / Live = published): `GetSessionEnvironment` / `IsEditSession`, a gate that keeps an entity only in chosen environments (debug content), and emulation of Private / Live from UEFN |
| [WidgetSystem](WidgetSystem/README.md) | per-player screens (HUD, menus), text, gauges, notifications, choice menus, hiding the standard HUD |

The design rules are in [DESIGN.md](../../DESIGN.md).
