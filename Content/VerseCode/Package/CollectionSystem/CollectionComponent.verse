using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { Library.SceneGraphSystem }
using { Library.PlayerSystem }
using { Library.ActivationSystem }
using { Library.WidgetSystem }
using { Package.CollectionSystem.TooltipKit }

# Sent upward from the collection_component's entity when an entry is unlocked for a player for the first time
collection_unlocked_event<public> := class(scene_event):
    # The collection that unlocked it
    Collection<public>:collection_component
    # The player
    Agent<public>:agent
    # The entry that was unlocked
    Entry<public>:collection_entry_component

# Role: one thing that can be collected (an item, a stage, a character, a medal, ...). What it shows (name, description, picture, badge, color, order)
#   comes from the card_info_component on the same entity, so a collection screen can draw it with the usual card parts
# Placement: a child entity of the collection_component's entity (one entity per entry), together with card_info_component
# Requirements / Notes: Id must be unique inside its collection and must never change once players may have unlocked it (it is what gets saved)
collection_entry_component<public> := class<final_super>(component):

    # Name this entry is saved under. Unique in the collection; never change it after release
    @editable:
        ToolTip := CollectionEntryIdToolTip
        Categories := array{CollectionCategory}
    Id<public>:string = ""
    # Group shown together on a screen (e.g. "item"). Entries of every category share one collection
    @editable:
        ToolTip := CollectionEntryCategoryToolTip
        Categories := array{CollectionCategory}
    Category<public>:string = ""
    # Extra line shown only once unlocked (e.g. what it does, how long it lasts). Optional
    @editable:
        ToolTip := CollectionEntryDetailToolTip
        Categories := array{CollectionCategory}
    Detail<public>:string = ""
    # When on, name and picture are shown even while locked (only the description and Detail stay hidden). Default off
    @editable:
        ToolTip := CollectionEntryShownLockedToolTip
        Categories := array{CollectionCategory}
    ShownWhileLocked<public>:logic = false

    # The card_info_component on the same entity. Fails if there is none
    FindCardInfo<public>()<decides><transacts>:card_info_component =
        Entity.GetComponent[card_info_component]

    # Display order (the card's Order; 0 without a card)
    GetOrder<public>()<transacts>:int =
        if (Info := FindCardInfo[]) then Info.Order else 0

# Role: where a collection is remembered. The library does not save anything itself: derive from this in your own code and keep the
#   unlocked ids wherever you like (save data, a per-session table, a server). Without one, collection_component remembers for the session only
# Placement: the same entity as collection_component (a subclass of this, attached in the editor)
collection_store_component<public> := class<abstract><final_super>(component):

    # Succeeds if Id is unlocked for Agent
    IsUnlocked<public>(Agent:agent, Id:string)<decides><transacts>:void

    # Remembers Id as unlocked for Agent. true if it was newly unlocked (false if it already was, or it could not be stored)
    Unlock<public>(Agent:agent, Id:string):logic

# Role: a collection (a set of entries a player unlocks one by one). Knows the entries (its child entities with collection_entry_component),
#   unlocks them through the collection_store_component on the same entity, and tells the world when something is new
# Placement: one per scope (under a game_scope_component; the world if there is none). Entries are its descendants
# Notifies: collection_unlocked_event upward from this entity, and UnlockedEvent, on a first unlock
# From outside: Entity.FindScopedComponent[collection_component], then Unlock / IsUnlocked / GetEntries / GetCategories / GetCount /
#   GetUnlockedEntries / GetUnlockedCount / IsComplete
collection_component<public> := class<final_super>(component):

    UnlockedEventInternal<private><final>:event(tuple(agent, collection_entry_component)) = event(tuple(agent, collection_entry_component)){}

    # Fires with (player, entry) on a first unlock (Await / Subscribe; cannot be signaled from outside)
    UnlockedEvent<public><final>:listenable(tuple(agent, collection_entry_component)) = MakeProxyListenable(UnlockedEventInternal)

    # Used only when there is no collection_store_component: ids unlocked this session, per player
    var<private> SessionUnlocked:[agent][]string = map{}

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        # Two entries with one Id would share an unlock, and an entry without an Id can never be unlocked: say so once
        var Seen:[]string = array{}
        for (Entry : Entity.FindDescendantComponents(collection_entry_component)):
            if (Entry.Id = ""):
                Print("[collection_component] An entry has no Id (it can never be unlocked)")
            else if (Seen.Find[Entry.Id]):
                Print("[collection_component] Two entries share the Id {Entry.Id}")
            else:
                set Seen += array{Entry.Id}

    # Entries of Category in display order (every entry when Category is "")
    GetEntries<public>(Category:string)<transacts>:[]collection_entry_component =
        Found := for (Entry : Entity.FindDescendantComponents(collection_entry_component), Category = "" or Entry.Category = Category):
            Entry
        SortEntries(Found)

    # The entry with this Id. Fails if there is none
    FindEntry<public>(Id:string)<decides><transacts>:collection_entry_component =
        Found := for (Entry : Entity.FindDescendantComponents(collection_entry_component), Entry.Id = Id):
            Entry
        Found[0]

    # Succeeds if Id is unlocked for Agent
    IsUnlocked<public>(Agent:agent, Id:string)<decides><transacts>:void =
        if (Store := Entity.GetComponent[collection_store_component]):
            Store.IsUnlocked[Agent, Id]
        else:
            SessionUnlocked[Agent].Find[Id]

    # Unlocks Id for Agent. true if it is new (then the events fire). Ids without an entry are ignored (false)
    Unlock<public>(Agent:agent, Id:string):logic =
        if (Entry := FindEntry[Id], not IsUnlocked[Agent, Id]):
            Stored := if (Store := Entity.GetComponent[collection_store_component]) then Store.Unlock(Agent, Id) else UnlockForSession(Agent, Id)
            if (Stored?):
                UnlockedEventInternal.Signal((Agent, Entry))
                Entity.SendUp(collection_unlocked_event{Collection := Self, Agent := Agent, Entry := Entry})
            Stored
        else:
            false

    # How many entries of Category Agent has unlocked (every category when "")
    GetUnlockedCount<public>(Agent:agent, Category:string)<transacts>:int =
        GetUnlockedEntries(Agent, Category).Length

    # The categories that have at least one entry, in the order their first entries are displayed
    GetCategories<public>()<transacts>:[]string =
        var Found:[]string = array{}
        for (Entry : GetEntries(""), not Found.Find[Entry.Category]):
            set Found += array{Entry.Category}
        Found

    # How many entries Category has (every category when "")
    GetCount<public>(Category:string)<transacts>:int =
        GetEntries(Category).Length

    # The entries of Category Agent has unlocked, in display order (every category when "")
    GetUnlockedEntries<public>(Agent:agent, Category:string)<transacts>:[]collection_entry_component =
        for (Entry : GetEntries(Category), IsUnlocked[Agent, Entry.Id]):
            Entry

    # Succeeds if Agent has unlocked every entry of Category (every category when ""); fails for a category without entries
    IsComplete<public>(Agent:agent, Category:string)<decides><transacts>:void =
        Total := GetCount(Category)
        Total > 0
        GetUnlockedCount(Agent, Category) = Total

    UnlockForSession<private>(Agent:agent, Id:string):logic =
        Known := if (Found := SessionUnlocked[Agent]) then Found else array{}
        if (set SessionUnlocked[Agent] = Known + array{Id}) then true else false

# Role: unlocks one entry for whoever caused an activation signal (picking an item up, clearing something, entering a place)
# Placement: anywhere an activated_event with an agent arrives (e.g. on an item's effect prefab: unlocked when the effect starts)
# Requirements: a collection_component in the scope
collection_grant_component<public> := class<final_super>(component):

    # Id of the entry to unlock
    @editable:
        ToolTip := CollectionGrantIdToolTip
        Categories := array{CollectionCategory}
    Id<public>:string = ""

    OnReceive<override>(SceneEvent:scene_event):logic =
        if (activated_event[SceneEvent], Agent := FindAgent[SceneEvent], Collection := Entity.FindScopedComponent[collection_component]):
            Collection.Unlock(Agent, Id)
        false

    FindAgent<private>(SceneEvent:scene_event)<decides><transacts>:agent =
        if (Agent := SceneEvent.FindActivatingAgent[]) then Agent else agent[Entity.FindOwningPlayer[]]

# Entries by ascending display order (insertion sort; equal orders keep the order found)
SortEntries<internal>(Entries:[]collection_entry_component)<transacts>:[]collection_entry_component =
    var Sorted:[]collection_entry_component = array{}
    for (Entry : Entries):
        var Inserted:[]collection_entry_component = array{}
        var Placed:logic = false
        for (Other : Sorted):
            if (not Placed?, Entry.GetOrder() < Other.GetOrder()):
                set Inserted += array{Entry}
                set Placed = true
            set Inserted += array{Other}
        if (not Placed?):
            set Inserted += array{Entry}
        set Sorted = Inserted
    Sorted
