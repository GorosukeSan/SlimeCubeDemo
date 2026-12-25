using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { Package.PickupSystem }
using { Package.VolumeSystem }

# Role: lets a Fortnite character pick up the pickup_component on the same entity by entering its player_volume_component
# Placement: attach in the editor to the pickup entity
# Same entity: pickup_component, player_volume_component
pickup_on_volume_component<public> := class<final_super>(component):

    var<private> Subscription:?cancelable = false

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        if (Entity.GetComponent[pickup_component], Volume := Entity.GetComponent[player_volume_component]):
            set Subscription = option{Volume.PlayerEnteredEvent.Subscribe(OnEntered)}
        else:
            Print("[pickup_on_volume_component] pickup_component and player_volume_component are needed on the same entity")

    OnEndSimulation<override>():void =
        if (Current := Subscription?):
            Current.Cancel()
        set Subscription = false
        (super:)OnEndSimulation()

    OnEntered<private>(Agent:agent):void =
        if (Pickup := Entity.GetComponent[pickup_component]):
            Pickup.TryPickup(Agent)
