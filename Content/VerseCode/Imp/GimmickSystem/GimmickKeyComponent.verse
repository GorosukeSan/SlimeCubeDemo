using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { Library.SceneGraphSystem }
using { Library.CharacterSystem }
using { Library.CharacterSystem.SurfaceKit }
using { CoreSystem }

# ---- Keys and locked cubes. Their role tags derive from core_block_tag (so a map reset finds them) and are in GimmickTags.verse ----

# What it does: the number of keys a runner holds (one holder per player; only for the current run). Keys (gimmick_key_component) add to it and a locked cube (gimmick_lock_component) uses one
#   This is the only owner of the count. The component that runs the body's flow sets it to 0 (Clear) at run start, at run end, when leaving the map and when the stage is reset
#   Showing it on screen is not this component's job either (gimmick_key_hud_component subscribes to CountChangedEvent)
# Placement: the body entity of the loadout prefab (PF_Character), the same entity as character_motor_component. If missing, the component that runs the body's flow creates it at start
#   Works even when added at runtime (receives no scene events; keys, locked cubes and the runner find it with GetComponent on the body's entity and call its methods directly)
# When: from start until it stops
# Events: CountChangedEvent (the new count)
# From outside: GetCount / HasKey / AddKeys / UseKey / Clear
gimmick_key_holder_component<public> := class<final_super>(component):

    CountChangedEventInternal<private><final>:event(int) = event(int){}

    # Fires with the new count whenever the key count changes (Await / Subscribe; cannot be signaled from outside)
    CountChangedEvent<public><final>:listenable(int) = MakeProxyListenable(CountChangedEventInternal)

    var<private> Count:int = 0

    OnEndSimulation<override>():void =
        set Count = 0
        (super:)OnEndSimulation()

    # Number of keys held
    GetCount<public>()<transacts>:int =
        Count

    # Succeeds if at least one key is held
    HasKey<public>()<decides><transacts>:void =
        Count > 0

    # Adds Amount keys (does nothing for 0 or less)
    AddKeys<public>(Amount:int):void =
        if (Amount > 0):
            set Count += Amount
            CountChangedEventInternal.Signal(Count)

    # Uses one key. If one is held, removes it and returns true; otherwise does nothing and returns false
    UseKey<public>():logic =
        if (Count > 0):
            set Count -= 1
            CountChangedEventInternal.Signal(Count)
            true
        else:
            false

    # Sets the keys to 0 (does nothing if already 0)
    Clear<public>():void =
        if (Count <> 0):
            set Count = 0
            CountChangedEventInternal.Signal(Count)

# The key count owner of the (Motor) body (gimmick_key_holder_component on the same entity). Fails if missing
(Motor:character_motor_component).FindKeyHolder<public>()<decides><transacts>:gimmick_key_holder_component =
    Motor.Entity.GetComponent[gimmick_key_holder_component]

# What it does: a key to pick up in a map (Kind = key in the level editor; a small yellow cube without collision). When the custom character of a core_playing_tag player touches it, adds one key to that player (gimmick_key_holder_component on the body) and vanishes (invisible, untouchable)
#   It stays gone and does not return with time. A map reset (course_map_component.ResetGimmicks; core_resettable) brings it back. The visual spins in place (core_spin_bob_component on the same entity; created at start with KeySpinDegreesPerSecond if missing)
# Placement: a key entity that is a child of the map root, named Course_<MapId>_<block id>. On the same entity: a mesh (no collision) and character_surface_component. No gimmick_block_component (same as orbs and crystals)
# When: from start until it stops. Only when a touch begins
# Events: TakenEvent (the player who picked it up)
# Tags: gimmick_key_tag on this entity (derived from core_block_tag). Checks core_playing_tag on the toucher
# Requires: gimmick_key_holder_component on the picker's body. Without it the key cannot be picked up (it does not vanish)
gimmick_key_component<public> := class<final_super>(component, core_resettable):

    TakenEventInternal<private><final>:event(agent) = event(agent){}

    # Fires with the player each time a core_playing_tag player picks it up (Await / Subscribe; cannot be signaled from outside)
    TakenEvent<public><final>:listenable(agent) = MakeProxyListenable(TakenEventInternal)

    RoleTags<private>:core_entity_tags = core_entity_tags{}
    var<private> Subscriptions:[]cancelable = array{}
    var<private> Look:?core_spin_bob_component = false
    var<private> Taken:logic = false

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        RoleTags.Add(Entity, gimmick_key_tag{})
        MaybeSurface := Entity.FindOwnSurface("gimmick_key_component")
        if (Surface := MaybeSurface?):
            set Subscriptions += array{Surface.ContactEvent.Subscribe(OnContact)}
        # Spin visual (CoreSystem's core_spin_bob_component). If the same entity has none, one is created with the key's spin (GimmickTheme.verse). Stopped while picked up
        Spin := Entity.FindOrAddSpinBob(KeySpinDegreesPerSecond())
        set Look = option{Spin}

    OnEndSimulation<override>():void =
        for (Each : Subscriptions):
            Each.Cancel()
        set Subscriptions = array{}
        RoleTags.RemoveAll()
        set Look = false
        (super:)OnEndSimulation()

    # Succeeds if it was picked up and is gone
    IsTaken<public>()<decides><transacts>:void =
        Taken?

    # Returns to the initial state (can be picked up) (core_resettable)
    Reset<override>():void =
        set Taken = false
        Entity.SetTouchableVisible(true)
        if (Found := Look?):
            Found.SetActive(true)

    OnContact<private>(Payload:tuple(character_motor_component, character_surface_contact)):void =
        Motor := Payload(0)
        if (not Taken?, Payload(1) = character_surface_contact.Touched, Player := Motor.FindPlayingAgent[]):
            if (Holder := Motor.FindKeyHolder[]):
                set Taken = true
                Entity.SetTouchableVisible(false)
                if (Found := Look?):
                    Found.SetActive(false)
                Holder.AddKeys(1)
                TakenEventInternal.Signal(Player)
                spawn{Entity.PlayBlockBurst(GimmickBurstKey())}
            else:
                Print("[gimmick_key_component] No gimmick_key_holder_component on the body (the key cannot be picked up)")
