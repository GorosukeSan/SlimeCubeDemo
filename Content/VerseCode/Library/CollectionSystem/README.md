# CollectionSystem

Things a player unlocks one by one and can look at later: items, stages, characters, medals.

| component | Where | What it does |
|---|---|---|
| `collection_component` | One per scope | The collection: knows its entries, unlocks them, notifies on a first unlock |
| `collection_entry_component` | Child entities of the collection, each with a `card_info_component` | One entry: `Id` (saved name), `Category`, `Detail`, `ShownWhileLocked`. Name, description, picture and order come from the card |
| `collection_store_component` (abstract) | Same entity as the collection | Where unlocks are remembered. **The library saves nothing**: derive from it in your own code (save data, session table). Without one, unlocks last for the session |
| `collection_grant_component` | Anywhere an activation signal with an agent arrives | Unlocks `Id` for that agent (e.g. on an item's effect prefab) |

Save data is deliberately not part of the library: persistable data cannot be changed once an island is published, so each game owns its own.
The screen is also yours: read `GetEntries(Category)`, `IsUnlocked[Agent, Id]` and each entry's card to draw it.

## Public API

```
collection_component
    GetEntries<public>(Category:string)<transacts>:[]collection_entry_component      # display order; every entry when ""
    FindEntry<public>(Id:string)<decides><transacts>:collection_entry_component
    GetCategories<public>()<transacts>:[]string
    GetCount<public>(Category:string)<transacts>:int
    IsUnlocked<public>(Agent:agent, Id:string)<decides><transacts>:void
    Unlock<public>(Agent:agent, Id:string):logic                                     # true if new (then the events fire)
    GetUnlockedEntries<public>(Agent:agent, Category:string)<transacts>:[]collection_entry_component
    GetUnlockedCount<public>(Agent:agent, Category:string)<transacts>:int
    IsComplete<public>(Agent:agent, Category:string)<decides><transacts>:void
    UnlockedEvent<public>:listenable(tuple(agent, collection_entry_component))       # first unlock
collection_unlocked_event (scene_event, sent upward from the collection's entity): Collection, Agent, Entry
```

At start the collection prints once if an entry has no `Id` or two entries share one.

## A store that saves (in your own code)

```
my_collection_store_component := class<final_super>(collection_store_component):
    IsUnlocked<override>(Agent:agent, Id:string)<decides><transacts>:void =
        Player := player[Agent]
        Player.IsActive[]
        MySaveTable[Player].Unlocked.Find[Id]          # your persistable data
    Unlock<override>(Agent:agent, Id:string):logic =
        ...                                             # write a new copy of your persistable data; return true if it was added
```
