using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { Library.SceneGraphSystem }
using { Package.CharacterSystem }
using { Package.PickupSystem }

# Role: lets a custom character pick up the pickup_component on the same entity by touching its character_surface_component. The surface is touchable only while the pickup can be picked up
# Placement: attach in the editor to the pickup entity
# Same entity: pickup_component, character_surface_component
pickup_on_surface_component<public> := class<final_super>(component):

    var<private> Subscriptions:[]cancelable = array{}

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        if (Pickup := Entity.GetComponent[pickup_component], Surface := Entity.GetComponent[character_surface_component]):
            set Subscriptions = array:
                Surface.ContactEvent.Subscribe(OnContact)
                Pickup.AvailableChangedEvent.Subscribe(OnAvailableChanged)
            OnAvailableChanged(logic{Pickup.IsAvailable[]})
        else:
            Print("[pickup_on_surface_component] pickup_component and character_surface_component are needed on the same entity")

    OnEndSimulation<override>():void =
        for (Subscription : Subscriptions):
            Subscription.Cancel()
        set Subscriptions = array{}
        (super:)OnEndSimulation()

    OnContact<private>(Payload:tuple(character_motor_component, character_surface_contact)):void =
        if (Payload(1) = character_surface_contact.Touched, Agent := Payload(0).FindOwner[], Pickup := Entity.GetComponent[pickup_component]):
            Pickup.TryPickup(Agent)

    OnAvailableChanged<private>(Available:logic):void =
        if (Surface := Entity.GetComponent[character_surface_component]):
            Surface.SetActive(Available)
