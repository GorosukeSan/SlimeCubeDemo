using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { Library.PlayerSystem }
using { Library.SceneGraphSystem }
using { Package.PickupSystem.TooltipKit }

# One item being held: the effect (already made from its prefab but not started) and where it was picked up
pickup_held<public> := class<unique>:
    # The effect entity (not in the scene yet; read its card_info_component etc. to show what it is)
    Effect<public>:entity
    # Where and from what it was picked up
    Origin<public>:transform
    Source<public>:?entity

# Role: lets a player carry picked-up items and use them when they choose. With this on the player's character (anywhere under their
#   slot), a pickup_component the player touches does not start its effect: the effect is kept here, and UseNext starts the oldest one
#   (exactly as if it had just been picked up: HUD, stacking, duration). Without it, pickups start their effect at once
# Placement: the player's character (an entity under the player's slot, so the owner is known). One per player
# Settings: Capacity (how many are carried), ReplaceWhenFull (a new item pushes out the oldest; off = picked-up items start at once while full)
# Notifies: HeldChangedEvent (something was taken, used or dropped), UsedEvent (the effect entity that was just started)
# From outside: UseNext / GetHeld / FindNext / Clear. Who presses what to use it is up to you (call UseNext from your input handling)
pickup_hold_component<public> := class<final_super>(component):

    # How many items can be carried. Default 1
    @editable:
        ToolTip := PickupHoldCapacityToolTip
        Categories := array{PickupCategory}
    Capacity<public>:int = 1
    # When full, a new item replaces the oldest (the old one is lost). Off: a new item starts its effect at once instead. Default on
    @editable:
        ToolTip := PickupHoldReplaceToolTip
        Categories := array{PickupCategory}
    ReplaceWhenFull<public>:logic = true

    HeldChangedEventInternal<private><final>:event() = event(){}
    UsedEventInternal<private><final>:event(entity) = event(entity){}

    # Fires each time the held items change (Await / Subscribe; cannot be signaled from outside)
    HeldChangedEvent<public><final>:listenable(tuple()) = MakeProxyListenable(HeldChangedEventInternal)
    # Fires with the effect entity each time an item is used
    UsedEvent<public><final>:listenable(entity) = MakeProxyListenable(UsedEventInternal)

    var<private> Held:[]pickup_held = array{}

    # The items carried, oldest first
    GetHeld<public>()<transacts>:[]pickup_held =
        Held

    # The item UseNext would use. Fails when nothing is carried
    FindNext<public>()<decides><transacts>:pickup_held =
        Held[0]

    # Takes an item (called by pickup_component when the owner picks something up). false if it was not taken (full and ReplaceWhenFull off):
    #   the caller then starts the effect at once
    Hold<public>(Prefab:concrete_subtype(entity), Origin:transform, Source:?entity):logic =
        Room := Max(Capacity, 1)
        if (Held.Length >= Room, not ReplaceWhenFull?):
            return false
        PrefabType:concrete_subtype(entity) = Prefab
        Made := pickup_held{Effect := PrefabType{}, Origin := Origin, Source := Source}
        Kept := for (Index -> Each : Held, Index > Held.Length - Room):
            Each
        set Held = Kept + array{Made}
        HeldChangedEventInternal.Signal()
        true

    # Starts the oldest carried item's effect for the owner, at the character's current position. true if one was used
    UseNext<public>():logic =
        if (Next := Held[0], Owner := Entity.FindOwningPlayer[]):
            set Held = for (Index -> Each : Held, Index > 0):
                Each
            Here := Entity.GetGlobalTransform()
            Entity.GrantPickupEffectEntity(Owner, Next.Effect, transform{Translation := Here.Translation, Rotation := Next.Origin.Rotation, Scale := Next.Origin.Scale}, Next.Source)
            HeldChangedEventInternal.Signal()
            UsedEventInternal.Signal(Next.Effect)
            true
        else:
            false

    # Drops everything carried without using it (a new run, leaving the stage)
    Clear<public>():void =
        if (Held.Length > 0):
            set Held = array{}
            HeldChangedEventInternal.Signal()

# The pickup_hold_component of Agent's character (searched under the agent's slot). Fails if they have none
(InEntity:entity).FindPickupHoldFor<public>(Agent:agent)<decides><transacts>:pickup_hold_component =
    Manager := InEntity.FindScopedComponent[player_manager_component]
    Slot := Manager.FindSlot[player[Agent]]
    Found := for (Each : Slot.Entity.FindDescendantComponents(pickup_hold_component)):
        Each
    Found[0]
