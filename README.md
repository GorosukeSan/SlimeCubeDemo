# SlimeCubeDemo

A demo UEFN project built with Verse and Scene Graph: pick a map, run a slime cube through the course, and touch the crystal to clear it.

Unofficial. This project is not affiliated with or endorsed by Epic Games.

## Support

If this project helps you, please follow me on X: [@GorosukeSan](https://x.com/GorosukeSan). It is the best way to cheer the project on.

## Requirements

- UEFN v44.10 (the version this project was last checked with; it does not build in v43)
- Python 3 for the level editor (optional; checked with Python 3.15). Its push into UEFN needs v44.10

## Layout

```
LevelEditor/   level editor, its settings and the maps (see below)
Docs/images/   screenshots for this README
Content/
  VerseCode/
    Library/   the foundation (players, signals, conditions, widgets, input ...)
    Package/   features chosen one by one (characters, movers, pickups ...); they never refer to each other
    Impl/      this game, split into Systems, and the wiring between packages
    SKILL.md   short design notes for working in this code
  VerseAsset/  meshes, materials, textures and UI assets used from Verse
  VersePrefab/ prefabs of the game
```

## Stages

| ID | Name | Shape | What it shows |
|---|---|---|---|
| m01 | First Steps | short and straight | Running, jumping, a bounce pad, and a switch that makes a bridge appear |
| m02 | Long Bridge | long and narrow | Movers, crumbling floors, a platform woken by a switch, patrolling ghosts |
| m03 | Hazard Tower | tall | A spiral climb around a hazard pillar, with ghosts at the corners |
| m04 | Curved Paths | long, in the air | Platforms that glide along curves and loops |
| m05 | Darkness | dark | Platforms that are visible only while lit by the light you carry |
| m06 | Open Field | wide and open | Three keys to find in any order, a locked gate in the middle, ghosts that chase you |
| m07 | Endless Climb | straight up | A switchback staircase into the sky: crumbling steps, a lift, bounce pads and ghosts |
| m08 | Sticky Slime | long, with walls and ceilings | You are always a slime: climb walls and crawl along ceilings |
| m09 | Wind Tunnels | winding | Wind zones that blow forward, right and left carry you across gaps too wide to jump |
| m10 | Up and Down | tall and long | Gravity zones: fall up and walk on the ceiling, then float across gaps where gravity is light |
| m11 | Rope Swing | long, with beams overhead | The Swing orb: in the air, aim and hold Fire to shoot a rope, swing and let go |
| m12 | Party Run | wide | Made for two or more: a narrow bridge where players bounce off each other, beams to swing from, a wall to climb together |
| m13 | Bumper Climb | small platforms going up | Made for two or more: shared platforms where a bump sends you both flying |
| t01 | Tag Arena | walled field | The map of the Tag mode (opened from the Tag tab, not listed under Stages) |
| m99 | Debug | flat | One of everything, for testing |

The stages are generated from the map files in `LevelEditor/maps/`; open them in the level editor to change them.

## Level editor

The courses (maps) are not built by hand in UEFN. They are drawn in **CubeLevelEditor**, a small desktop editor for cube-only levels, and then pushed into UEFN.

- Written in Python 3 with the standard library only (tkinter). No install step.
- A map is one JSON file. Positions and sizes are in grid cells (1 cell = 100 cm in this project).
- "Push" compares the map with what is already in UEFN and only adds, changes or removes the blocks that differ (through UEFN's MCP).

The editor, this project's settings and all maps are in [`LevelEditor/`](LevelEditor):

| File | Contents |
|---|---|
| `editor.py`, `editor_*.py`, `model.py`, `views.py` | The editor (start, the parts of the window, map model, drawing) |
| `push.py`, `push_*.py` | Push to UEFN: what a map should look like, the differences, the settings |
| `uefn_editor.py`, `uefn_mcp.py` | Reading and writing entities in the open editor, and a minimal MCP client |
| `thumbnail.py` | Draws a map's thumbnail (the simple 3D picture) and imports it into UEFN |
| `editor_config.json` | Where the maps are and which settings to use |
| `kinds.json` | Block kinds: palette colour, default size, settings and checks |
| `push_config.json` | How each kind becomes entities and components in UEFN |
| `maps/*.json` | The courses (`m01`–`m13`, the Tag arena `t01`, plus `m99` for debugging) |
| `thumbnails/*.png` | The map thumbnails written by **Export thumbnail** |

### Running it

You need Python 3 (checked with 3.15; on Windows, the python.org installer includes tkinter). From the repository root:

```bash
python -I LevelEditor/editor.py
```

To push from the command line instead of the editor's **Push…** button:

```bash
python -I LevelEditor/push.py LevelEditor/maps/m01.json
```

```bash
python -I LevelEditor/push.py LevelEditor/maps/m01.json --apply --save
```

The first command is a dry run and never writes to UEFN. The second needs UEFN open with this project and its MCP server running (`http://127.0.0.1:8000/mcp`, set in `push_config.json`). `--save` saves only that map's package.

Do not start the editor from UEFN's Python console: a window running inside UEFN freezes the whole editor. If you do, it reopens itself in a separate Python process.

### The screen

![CubeLevelEditor overview](Docs/images/editor_overview.png)

| Area | What it shows |
|---|---|
| Top left | Map list (order, ID, name, number of blocks) and New / Duplicate / Rename / Move up / Move down / Delete |
| Top right | Undo / Redo / Save, **Validate**, **Show diff**, **Push…**, **Export thumbnail** |
| Left | Tools (Select, Place, Erase, Fill, Path points), the block kinds, the current layer (height) |
| Center | Top view of the current layer. Up = forward (+X), right = +Y. The layer below is drawn faintly and the layer above as dotted outlines |
| Right of center | Side view (top) and a simple 3D view (bottom). Click in the side view to select a block or change the layer |
| Right | Properties of the selected block, or of the map when nothing is selected (name, order, cell size, origin, map-select card) |
| Bottom | Validation results (click one to jump to that block) and the status line |

### Building a course

1. **Pick or create a map** in the map list. Each map has its own `origin` in the world, so maps never overlap.
2. **Choose a kind** in the palette (keys `1`–`9`) and the **Place** tool (`P`). Click or drag on the grid to place blocks. Change the layer with `PageUp` / `PageDown`.

   ![Placing blocks](Docs/images/editor_place.png)

3. **Select** (`S`) a block to edit it on the right: position, size, rotation, colour and the kind's own settings. Arrow keys move it, `R` rotates it, `Ctrl+D` duplicates it.
4. **Moving platforms**: select a moving platform and add **path points** with the Path tool (`W`). The route is drawn in all three views.

   ![A moving platform and its route](Docs/images/editor_select_mover.png)

   A *path* platform follows a smooth curve through its points, and can be closed into a loop.

   ![A curved, closed path](Docs/images/editor_path.png)

5. **Validate**. Errors (overlapping blocks, missing start or crystal, bad values) must be fixed before pushing; warnings are only shown.

   ![Validation error for overlapping blocks](Docs/images/editor_validate.png)

6. **Show diff** to see what a push would add, change or remove, without touching UEFN. Then **Push…** writes the changes into the open UEFN project and can save what it changed.

   ![The diff before a push](Docs/images/editor_diff.png)

### Thumbnails

The picture on each map-select card is the editor's simple 3D view of the map.

- In the editor, **Export thumbnail** writes `LevelEditor/thumbnails/T_Map_<id>.png` for the current map. If UEFN is open it then offers to import the picture as a texture (to `thumbnail_asset` in `push_config.json`) and use it as the map's card image; save and push the map to apply it.
- To redo every map at once:

```bash
python -I LevelEditor/thumbnail.py --import
```

Without `--import` it only writes the PNG files.

### Block kinds

| Kind | In the game |
|---|---|
| Solid | Plain platform |
| Hazard | Touching it sends the player back to the last checkpoint |
| Bounce | Launches the player upward |
| Mover | Moves along straight path points (ping-pong, loop or once) |
| Path | Moves along a smooth curve through its points; can be a closed loop |
| Crumble | Falls away shortly after being stepped on |
| Checkpoint | Respawn point |
| Start | Where the run begins (exactly one per map) |
| Orb | Pickup with an effect (speed, jump, time bonus …) |
| Hidden | Invisible until revealed |
| Shadow | Visible only while lit by the player's light |
| Key / Lock | Collect keys to open locked cubes |
| Ghost | A soul-shaped enemy that passes through walls. Touching it sends the player back to the checkpoint. Mode: `Fixed` (stays put), `Chase` (flies at players within `range`, then returns home) or `Path` (patrols its path points) |
| Switch | Link gimmick: touching it sends a signal to everything in the same map with the same `group`. `Activate` makes hidden platforms appear and starts waiting movers; `Deactivate` stops hazards and movers and banishes ghosts. `holdSeconds` 0 keeps it pressed until the map resets |
| Slime block | A sticky block. While touching it the player can cling: climb its sides and crawl under it, without the Slime orb. `grace` = seconds the ability stays after letting go |
| Gravity | A see-through zone inside which "down" points in `direction` (`Up` / `Down` / `Forward` / `Back` / `Left` / `Right`): the player falls that way, stands and walks on whatever faces it (a wall or a ceiling becomes the floor) and jumps away from it. `scale` = strength (below 1 is floaty), `camera` = also turn the camera so the pull is at the bottom of the screen |
| Wind | A see-through zone that pushes the player in `direction` with `acceleration`. "Down" stays down. `normalScale` = how much normal gravity remains (0 lets an upward or sideways wind carry the player) |
| Crystal | The goal. Touch it to clear the map |

Each kind has its own pattern in the game, so you can tell what a block does at a glance: chevrons climbing a bounce pad, cracks on a crumbling floor, a pulsing ring on a switch, a dashed outline on a hidden platform, bubbles on a slime block, arrows flowing the way a gravity zone (purple) pulls or a wind zone (pale blue) blows. The materials are `VerseAsset/Material/M_Block_*`, `M_Tile_*` (plain colours), `M_Gravity_*` and `M_Wind_*`; which kind uses which is the `materials` table in `push_config.json`.

Things a switch can drive have a `group` setting: Hidden, Hazard, Mover, Path, Ghost, Gravity and Wind. A Mover or Path with `startMoving` off waits until a switch activates it.

### Shortcuts

| Action | Keys |
|---|---|
| Tools | `S` Select, `P` Place, `E` Erase, `F` Fill, `W` Path points |
| Kind | `1`–`9` |
| Layer | `PageUp` / `PageDown` |
| Move / rotate / duplicate | Arrow keys, `R` / `Shift+R`, `Ctrl+D` |
| Copy / cut / paste | `Ctrl+C` / `Ctrl+X` / `Ctrl+V` (works across maps) |
| Undo / redo / save | `Ctrl+Z` / `Ctrl+Y` / `Ctrl+S` |
| Erase | Right mouse button with any tool, or `Delete` |
| View | Mouse wheel to zoom, middle-drag to pan |

### How a map lives in UEFN

Stages are not placed in the level. Each map is split in two (`"target": "stage"` in `push_config.json`):

- **Map root** – one small entity in the level (`Course_Map_<id>`) with the map's ID, card (name, description, thumbnail, order), unlock condition and lighting. The map select screen and the 3D map read only these, so they work without any stage loaded.
- **Stage prefab** – `Content/VersePrefab/Map/PF_Map_<id>` holds the start, crystals and blocks. The map root names it in `StagePrefabs`.

When the first player enters a map, `course_map_component` spawns the stage prefab under the map root while the screen is covered; a couple of seconds after the last player leaves (`UnloadDelaySeconds`), it removes it again. Every run therefore starts from a fresh stage, and adding maps does not make the level heavier.

**Debug maps.** A map JSON can say in which session environments the map exists with `show_in` (`{"edit": true, "private": false, "live": false}` for `m99`). The push then puts `session_environment_gate_component` (Library SessionSystem) on the map root, which removes the root at session start everywhere else, so the map is missing from map select in a playtest or the published island. Maps without `show_in` get no gate. The 3D map model leaves out maps that are off in Live.

**Checking what a playtest or the published island shows.** Islands can't be published or playtested from here yet, so put `session_environment_override_component` on a top-level entity and set `Emulate` to `Private` or `Live`, then restart the session. It only works in sessions started from UEFN, so leaving it in the level is harmless.

The other targets still work: `--target level` writes the blocks straight into the level under the map root (`StagePrefabs` is then empty and nothing is spawned), which is handy for looking at a whole stage in the UEFN viewport.

## Menu tabs, collection, save data and game modes

The lobby menu has tabs: **Stages** (the courses), **Collection** and **Tag**.

- **Tabs.** A tab is any component that implements `ui_menu_tab` (`Impl/UiSystem/UiMenuTab.verse`) and sits on the lobby entity or one of its direct children. The menu (`map_select_component`) finds them and builds the tab bar, so adding a tab needs no change to the menu.
- **Collection.** The generic part is the package `CollectionSystem`: `collection_component` (the collection), `collection_entry_component` + `card_info_component` (one entry), `collection_grant_component` (unlocks an entry when an activation signal arrives) and the abstract `collection_store_component` (where unlocks are kept). Here every item's effect prefab carries a grant, so **picking an item up unlocks it**; the Collection tab (`map_select_collection_tab_component`) shows names, pictures, descriptions and how long each effect lasts, and `???` for what you have not found.
- **Save data.** Everything saved lives in one place, `Impl/SaveSystem/SaveData.verse` (`save_data`): collection unlocks and best times. It is deliberately not in Library or Package. Two rules matter once an island is published: **never remove or change a member of `save_data`, only add new ones**, and **touch it only through the functions in that file, which check `Player.IsActive[]`**.
- **Game modes.** A map with `"mode": "<name>"` in its JSON stays off the Stages tab; a `map_select_mode_tab_component` with the same `Mode` offers it on its own tab. **Tag** is the first (a trial): `flow_tag_mode_component` on the game root picks who is IT, passes it on touch, counts down 60 seconds and sends everyone back to the lobby.
- **Missions.** A stage can carry extra goals that are checked at the clear and remembered in the save data: `"mission_ids"`, `"mission_kinds"` and `"mission_values"` in the map JSON (three lists of the same length). Kinds: `time` (clear within *value* seconds), `no_respawn` (never sent back), `no_items` (no item picked up), `items` (at least *value* items). They are listed at the start of a run and at the clear, and the stage list shows a star per mission. Never change an id after release. To add a kind, extend `Impl/CourseSystem/CourseMission.verse`.
- **Tag.** The Tag tab offers a rule and a level before you play. Rules: **Classic** (one IT; a touch passes it on; whoever is IT at the end loses), **Spread** (everyone IT touches becomes IT too; stay free until the time is up) and **Knockout** (whoever IT touches is out: an NPC vanishes, a player returns to the lobby). Levels: **Easy** (two slow NPCs), **Normal** (three), **Hard** (five quick ones that cut you off). Size: **Group** or **1 on 1** (just you and one NPC). Start: **Random**, **Chase** (you start as IT) or **Run** (an NPC starts as IT). Playing alone, NPCs join by themselves; with two or more players they stay out unless switched on from the menu that opens when you hold Secondary. Each NPC has a character made of one or two traits (`flow_tag_trait`: Pure, Tricky, Challenger, Team, Coward, Sleepy); the cast is the `TagCast` table in `Impl/FlowSystem/FlowTagModeComponent.verse`. The NPC body is the prefab `PF_TagBot`: a black cube with a glowing core you can see inside (material `M_TagBot`; red core `M_TagBotIt` while it is IT). The choices on the tab are data on `map_select_mode_tab_component` (`OptionGroups` / `OptionNames` / `OptionGroupOf` / `OptionDefaults` / `OptionHints`), so another mode can offer its own.
- **Leaving a stage.** Hold Secondary (right mouse button / LT): a gauge fills and shakes, and when it is full a menu asks whether to leave.
- **Sound.** The effects are synthesized (no samples): `VerseAsset/Sound/S_*`, played by `flow_sound_component` on the character through the project's one-shot sound preset. A cue without a sound is silent, so they can be replaced one at a time.
- **Multiplayer.** Every course can be played by several players at once. Bodies bounce off each other like slime, with a strength that changes every time (`core_player_bump_component`), and a swing rope catches another player if one is in the way of the aim.

## Controls

- **The fire button does the item's action.** Items take effect when picked up, as always; the ones that are an action are done with
  Fire (`WeaponPrimary`): Swing -> hold to shoot the rope, release to let go; Boost -> dash. With both, the rope comes first while you are
  in the air with the reticle on something. The line at the bottom says what Fire does now.
  `flow_item_use_component` on PF_Character.
- **Crouch** (Fortnite's crouch button): the cube goes flat (60 cm instead of 110), moves at half speed and falls faster in the air.
  With the Slime effect, crouching on a wall climbs down and crouching on a ceiling drops off.
  `character_crouch_component` (CharacterSystem) + `avatar_crouch_look_component` on Char_Look.
- **The camera reacts to movement**: it trembles and falls back on a dash, sinks on a landing, tilts on a wall kick and falls back at high speed.
  `avatar_camera_feel_component` on Char_Fx (`Strength` 0 turns it off; the amounts are in `AvatarCameraFeelTheme.verse`).
- **Every run starts with a view down the course**, and leaving a gravity zone turns the view back to where it was (`core_view_turner`).
- **The camera keeps clear of walls** (`OrbitAvoidWalls` on the character's camera; done in Verse, zones without collision are ignored).
- **Blocks throw particles** at their moments: checkpoint reached, crumbling floor stepped on and breaking, bounce pad, switch, key, lock,
  hidden platform appearing. They are small boxes moved by Verse: the burst itself is `CoreSystem/CoreBoxFx.verse` (also used for the orb's breaking glass), and
  `GimmickSystem/GimmickBurst.verse` holds one look per moment.

## More rules

- **Missions open from the second play of a stage.** The first clear only says "MISSIONS UNLOCKED!"; from then on the stage list shows the
  stars and each run lists the missions (`course_record_component.AreMissionsOpen`: the player has a clear time for the stage).
- **Swing is aimed.** While the Swing effect lasts a reticle sits in the middle of the screen; it turns cyan when the rope would catch
  something. Hold Fire in the air and the rope goes to what the reticle covers (the first solid thing along the view, within range).
  Looking at nothing shoots nothing. Inside a gravity zone with its own camera the rope goes up and ahead as before.
  The `character_swing_component` of CharacterSystem (`AimWithView`), the Library's `reticle_hud_component`, `flow_swing_reticle_component`.
  The reticle lights up only in the air (the rope cannot be shot from the ground). Landing does not let go of the rope: it stays out until
  Fire is released, and on the ground it works as a leash. The swing also has rope length settings that are off by default:
  `AutoReel`, `ExtendAction`, `ReelAction`, `ReelCmPerSecond`.
- **Wind lifts a standing body** when it is stronger than gravity (before, you had to jump first).
- **Crouch in an updraft** holds you low: crouching makes you fall faster, so the wind only just carries you.
- **Time of day** is written from Verse to one Day Sequence Device (`lighting_component`; the looks are in `LightingLook.verse`).
- **The sky behind the result** is a second Day Sequence Device that only works in a box around the result stage, so nobody else's sky changes
  (`result_sky_component`; the space and sea looks are in the same file).
- **Spinning things run as `<predicts>`** (`core_spin_bob_component`): each player's machine turns them, so they stay smooth on a slow connection.
  The cube's own movement cannot: its collision sweeps (`FindSweepHits`) are not available to predicted code as of v44.10.
- Result screen: the backdrop is turned on while the cover closes and the camera cuts instead of blending, so the result opens on the
  finished picture; the screen is also covered before going back to the lobby.

## Tag NPCs and items

In the Tag mode the NPCs take orbs too: an orb an NPC reaches is gone for everyone until it comes back, and the NPC carries its own simple
version of the item (Speed: faster for 6 s; Dash: two dashes; Leap: two high jumps, also what the Swing orb gives it). How much an NPC
goes for items and when it uses the one it carries come from its traits (`flow_tag_trait` in `FlowTagBotComponent.verse`):

| Trait | Wants items | Uses its item |
|---|---|---|
| Tricky | first of all | keeps it for the moment that counts (cornered, or closing in as IT) |
| Challenger | often | almost at once, even with nothing going on |
| Pure | now and then | when it matters |
| Team | rarely leaves the group for one | when chased or closing in |
| Coward | only when IT is far | the moment it is scared |
| Sleepy | walks past them | mostly forgets |

A bot with two traits gets the average.

## Adding an item (orb)

An orb is a pickup placed in a map. What it does is decided by an **effect prefab** in `Content/VersePrefab/Effect/` (`PF_Effect_<Name>`). The orb only points at one, so adding an item means adding an effect prefab and placing an orb that uses it.

An effect prefab is one entity with these components:

| Component | What it decides |
|---|---|
| `pickup_effect_component` (PickupSystem) | How long it lasts and how it stacks: `DurationSeconds` (0 = until the run ends), `EffectId`, `StackMode` (`Extend` / `Refresh` / `Stack`), `Instant` |
| One or more effect parts (below) | What actually changes while the effect is active |
| `card_info_component` (WidgetSystem) | How it is shown: `Title`, `Description`, `Thumbnail`, `Badge`, `AccentColor` |

Effect parts you can combine:

| Part | Effect |
|---|---|
| `character_buff_component` | Multipliers: `SpeedMultiplier`, `JumpMultiplier`, `GravityMultiplier`; or a different sideways style (`OverrideSideStyle`, `SideStyle`) |
| `character_action_cell_grant_component` | Action cells: `Action` (`AirJump` / `Boost` / `WallKick`), `Cells`, `RefillOnLanding` |
| `character_move_grant_component` | Extra moves: `ExtraAirJumps`, `GrantsDash`, `GrantsCling` |
| `pickup_stage_signal_component` | Sends a signal to the map, e.g. reveal hidden platforms of a `Group` |
| `orb_time_bonus_component`, `orb_checkpoint_here_component`, `orb_light_effect_component` | This game's own effects (in `Impl/OrbSystem`) |

Steps:

1. In UEFN, duplicate the closest existing prefab in `VersePrefab/Effect/` and rename it `PF_Effect_<Name>`.
2. Open it and change the values above. Give it a new `EffectId`, or leave it empty if picking it up again should always stack.
3. Icon: the orb shows the material `VerseAsset/Material/MI_ItemIcon_<Name>` (the name is taken from the prefab name; the rule is `item_icon_template` in `LevelEditor/push_config.json`). Duplicate an existing `MI_ItemIcon_*` and rename it to match.
4. In the level editor, place an **Orb** and set **Effect prefab** to the new prefab's path (`/<project mount>/VersePrefab/Effect/PF_Effect_<Name>`; copy the mount from an existing orb). **Respawn after** is how long until it comes back (0 = only once) and **Display name** is optional.
5. Validate and push the map.

To give players an effect from the start of a map without an orb, list effect prefab paths in the map JSON's `default_items`.

If none of the parts does what you need, write a new effect component in `Content/VerseCode/Impl/OrbSystem/` (the existing `orb_*_component` files are short examples: they react to the effect starting and ending) and add it to your effect prefab. See [`Content/VerseCode/SKILL.md`](Content/VerseCode/SKILL.md) for the design rules.

## Changing the abilities

**The character's base movement** is on the character prefab `PF_Character` (in `Content/VersePrefab/Game`). Open it in UEFN and edit the components on its root:

| Component | Settings |
|---|---|
| `character_motor_component` | Body size, gravity, fall speed, slopes and steps: `HeightCm`, `GravityCmPerSecondSquared`, `MaxFallSpeedCmPerSecond`, `FallGravityMultiplier`, `MaxSlopeDegrees`, `StepUpCm` |
| `character_walk_component` | Running: `MaxSpeedCmPerSecond`, `AccelerationCmPerSecondSquared`, `BrakingCmPerSecondSquared`, `AirControlRatio`, `SprintMultiplier` |
| `character_jump_component` | Jumping: `JumpSpeedCmPerSecond`, `AirJumps`, `CoyoteSeconds`, `BufferSeconds`, wall kick speeds |
| `character_dash_component` | Dash / boost: `DashSpeedCmPerSecond`, `DurationSeconds`, `CooldownSeconds`, `AirDashes`. `RequiresGrant` is on, so dashing only works while an item grants it |
| `character_cling_component` | Clinging to walls and ceilings (the Slime orb or a slime block allows it) |
| `character_wall_slide_component` (CharacterSystem) | Wall slide: while pushing into a wall in the air, the fall slows down as if holding on. `Condition` (`Always` / `WallKickAvailable` / `ClingGranted` / `WallKickOrCling`), `SlideGravityScale`, `MaxSlideSpeedCmPerSecond`, `ContactGraceSeconds` |
| `core_swing_component` (this game's) | Rope swing, usable while the Swing orb's effect lasts: `RangeCm`, `MinRopeCm`, `AimAhead`, `PumpCmPerSecondSquared`, `ReleaseBoostCmPerSecond`, `MaxSpeedCmPerSecond`, `PlayerAimDot`, `PlayerTugRatio` |
| `core_player_bump_component` (this game's) | Players bouncing off each other: `TouchDistanceCm`, `MinBounceCmPerSecond`, `MaxBounceCmPerSecond`, `LiftRatio`, `CooldownSeconds` |

Every setting has a tooltip in the editor.

**What an item gives** is on its effect prefab (previous section): change the multiplier, the number of cells or the duration there. For example, `PF_Effect_SpeedUp` is `SpeedMultiplier` 1.5 for 8 seconds, and `PF_Effect_DoubleJump` is 2 `AirJump` cells.

**Abilities a map starts with** are the map JSON's `default_items`.

After changing a prefab, save it and start a new session to try it.

## Opening the project

1. Clone or download this repository.
2. Open `SlimeCubeDemo.uefnproject` in UEFN.
3. Build the Verse code, then launch a session.

## License

[MIT](LICENSE) for this repository's own code and assets.
