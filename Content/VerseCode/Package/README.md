# Package

Features you pick one by one. Each needs only `Library`; none refers to another package.

| Package | What it does |
|---|---|
| [CharacterSystem](CharacterSystem/README.md) | Custom characters: own physics, walk, jump, dash, crouch, cling, swing, buffs, surfaces to touch and ride |
| [CheckpointSystem](CheckpointSystem/README.md) | Platforms that remember who stands on them and who reached them last |
| [CollectionSystem](CollectionSystem/README.md) | Things a player unlocks one by one and looks at later |
| [CountdownSystem](CountdownSystem/README.md) | Countdowns with notifications |
| [DaySkySystem](DaySkySystem/README.md) | The look of a sky as values, written to a Day Sequence Device |
| [FNDeviceSystem](FNDeviceSystem/README.md) | Bridges to Creative devices (triggers, score, classes, end game, audio, cinematics) |
| [GameSequenceSystem](GameSequenceSystem/README.md) | The flow of a game as nodes and transitions |
| [GimmickSystem](GimmickSystem/README.md) | Crumbling platforms, switches, keys and locks, spinning decorations |
| [GravitySystem](GravitySystem/README.md) | Gravity wells, and an ability that places one |
| [HoverSystem](HoverSystem/README.md) | Hover ability |
| [InteractSystem](InteractSystem/README.md) | Things you press to use |
| [JetpackSystem](JetpackSystem/README.md) | Jetpack ability |
| [LoadoutSystem](LoadoutSystem/README.md) | One player's set of parts, created per player from a prefab |
| [MCPSystem](MCPSystem/README.md) | Commands from MCP (outside the editor) to the running session |
| [ModeSystem](ModeSystem/README.md) | Choosing a mode, by condition or by vote |
| [MoverSystem](MoverSystem/README.md) | Moving things along routes and curves |
| [PickupSystem](PickupSystem/README.md) | Pickups and the effects they give |
| [ProjectileSystem](ProjectileSystem/README.md) | Things that fly and hit: falling, drag, curve, homing, damage |
| [ScheduleSystem](ScheduleSystem/README.md) | Things that happen at real-world times |
| [SightSystem](SightSystem/README.md) | Who is being aimed at |
| [SpawnSystem](SpawnSystem/README.md) | Spawning prefabs, at places or continuously in a band |
| [SpectateSystem](SpectateSystem/README.md) | Watching through placed cameras without being eliminated |
| [SwingSystem](SwingSystem/README.md) | Rope swing ability for Fortnite characters |
| [VolumeSystem](VolumeSystem/README.md) | Players entering and leaving a volume |

To remove a package, delete its folder and the wiring folders in `Impl/` that use it. The lines in `PackageModules.verse` can stay.
