---
name: slimecube-versecode
description: Minimal rules for reading, fixing and extending the VerseCode (Library, Package and Impl) of SlimeCubeDemo. Covers the design approach, how to add a feature, and how to work with MCPSystem. Use it when touching Verse code in this folder.
---

# VerseCode Rules (Short Version)

Read this before touching the Verse in this folder. It covers only the approach; detailed procedures and tools are not included.

## Folders
```
VerseCode/
  VerseCodeModules.verse   module declarations for Library, Package and Impl
  Library/                 the foundation: players, signals, conditions, widgets, input ... Uses only Library
  Package/                 features chosen one by one: characters, movers, pickups ... Uses only Library, never another package
  Impl/                    this game, and the wiring between packages. Uses Library and Package
    ImplModules.verse      module declarations for the Systems
    <Name>System/          one mechanism. The central component and its events sit directly inside
      <Name>Kit/           swappable parts and displays
      WireKit/             components of that System that connect it to another package
      TooltipKit/          descriptions shown in the editor
      <Name>Tags.verse     tags this System defines anew
      TagKit/              tags that extend a tag of another System
      <Name>Theme.verse    that System's colors, sizes, texts and durations
```
- Library and Package are copies of [uefn-verse-library](https://github.com/GorosukeSan/uefn-verse-library). Even if they lack something, do not rewrite them here: cover it in Impl and pass it on as a request.
- Does it make sense in another game, without this one's tags, colors and save data? Then it can become a Package. Otherwise it stays in Impl.
- When two packages have to work together, connect them in `Impl/<Name>System/WireKit`, where `<Name>` is the package the component is named after. Example: `pickup_on_surface_component` in `Impl/PickupSystem/WireKit` lets a custom character pick things up by touch. Only Systems sit directly under `Impl`.
- Where a type goes: what a System defines anew sits directly in it. What extends a type of another System goes in a Kit named after what it is. For tags: a tag that extends only the engine's `tag` is directly in the System; one that extends a tag of another System, with its own subclasses, is in `TagKit` (`gimmick_key_tag` extends `core_block_tag`, so it is in `GimmickSystem/TagKit`).
- Use assets (meshes, materials, UI) through the `VerseAsset` modules. Write `using` with relative module names (never a path containing an account).

## Design Approach
1. **Composition**: do not fill gaps with inheritance; combine components side by side on the same entity. "What it does" and "when / to whom" are separate components. Inheritance goes one level at most, to "have one body written".
2. **One-way dependencies**: Systems never form cycles. A lower System does not know the ones above it. The upper one subscribes to the lower one's events.
   `Core <- Ui / Course / Gimmick <- Save / Lighting / Avatar / Orb / MapSelect / Result <- Flow (the top)`
   Save data lives only in `SaveSystem` (never in Library or Package): members are add-only once published, and every access checks `Player.IsActive[]`.
3. **Two kinds of events**: what is exposed outward is a `listenable` (wrap an internal `event` with `MakeProxyListenable` so nobody outside can Signal it). Delivery inside the tree uses types derived from `scene_event`, named `*_event` for something that happened (past tense), `*_changed_event` for a change and `*_request_event` for a request. As a rule nobody consumes requests or notices.
4. **Express kinds with components**: do not make an enum of kinds. Put a marker component and feature components on the same entity, and let each component add its own role tag.
5. **Separate logic from looks**: logic only announces "this changed". Display, light and sound are handled by other components.
6. **Location defines meaning**: only tags that several Systems look at go in Core. Other tags, theme values and descriptions live in the System that uses them. Keep "deleting the folder removes the feature" true. Experimental APIs stay inside `…ExperimentalKit` only.
7. **Cleanup**: unsubscribe in OnEndSimulation. Give back exactly the tags you added and the input you borrowed (`defer`). Run each player's progression as a single task, with the stop event and the cleanup in one place.
8. **Names**: classes start with the System name (`course_map_component`). Queries that can fail are `<decides>` `Find*` / `Is*` / `Has*`; `Get*` never fails. Numbers carry units (`Cm` / `Seconds` / `Degrees`). Name things by intent, not for a tool's convenience.
9. **Descriptions**: each component starts with Role, Placement, Parent, Children, Same entity and Events. Every `@editable` gets a ToolTip and a category.

## Screens (UI)
- Buttons are named actions: bind with `View.BindAction(IntentName, Button)` and have the screen wait on `View.AwaitAction()` in one place. Do not tell them apart by number; make the names constants.
- Route things other than buttons (such as a widget's Verse Event) through the same entry point (`BindEvent` / `BindValueEvent`).
- A derived screen only writes the part that builds its widgets. Keep it so that derived screens need no changes when the base gains features.

## Adding a Feature
1. Decide which System it belongs to. If it fits none, create a new `<Name>System` and add it to `ImplModules.verse`. Decide what it depends on first, and do not break the one-way rule above.
2. First look for usable parts in Library and Package. If there are any, combine them (on the same entity).
3. Write one central component. Settings are `@editable`. Announce changes with a `listenable` or a `scene_event`.
4. Looks, HUD and conditions go in separate components (a Kit if they are swappable). Tags, theme values and descriptions go inside that System.
5. To tell another System something, send an event instead of calling it. If needed, the upper System (Flow) connects them.
6. Verify: report separately whether the type check passed, the UEFN build passed, and it worked in a session.

## MCPSystem
- The MCPSystem package lets you send commands to the game in a running session from outside and read the replies. **Adding it is optional**; the game runs without it.
- Put nothing MCP-related on the game side. Only `Impl/FlowSystem/McpKit/` and `Impl/MCPSystem/WireKit/` may `using` MCPSystem. Do not let MCP constrain design or naming (MCP is the side that adapts).
- What to place: the inbox `mcp_inbox_component` and the components of the toolsets you use, on one entity. The game-specific entry point is a component implementing `mcp_controllable` (in this game, `flow_mcp_component`).
- Screens need nothing: place the widget toolset and every screen's named actions become visible and pressable. A press takes the same path as a real click. Write no MCP code in screens.
- To drive a new feature from MCP, leave the feature untouched and add a tool to McpKit.
- MCP is a development tool: it exists only in sessions started from UEFN (Edit). The inbox stays idle elsewhere by itself, and the MCP setup puts `session_environment_gate_component` (SessionSystem) on the inbox entity, so keep game toolsets (`flow_mcp_component`) on that entity: they are removed with it outside Edit, emulation included.
- Debug-only content in general: put `session_environment_gate_component` on its root, or ask `Entity.IsEditSession[]` in code. Never call `GetSession().Environment()` directly (the emulation would not reach it).
