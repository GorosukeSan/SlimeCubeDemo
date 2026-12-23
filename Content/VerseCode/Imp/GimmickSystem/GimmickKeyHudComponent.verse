using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/Colors }
using { Library.WidgetSystem }
using { Library.WidgetSystem.HudKit }
using { Library.SceneGraphSystem }

# Role: shows the number of keys held on screen ("KEY × 2"; hidden at 0). Visual only. The count belongs to gimmick_key_holder_component on the same entity
# Placement: the custom character's body entity (same entity as gimmick_key_holder_component). May be created at runtime (receives no scene events; it subscribes to CountChangedEvent for changes)
#   If PF_Character has none, the body's flow component creates it at start
# Children: at start, creates one child entity with a text_hud_component for the text (the body entity already has the timer's text_hud_component, and an entity can hold only one component of a type; the owner is resolved from the ancestor slot)
# Same entity: gimmick_key_holder_component (if missing, Prints and shows nothing)
gimmick_key_hud_component<public> := class<final_super>(component):

    var<private> Subscription:?cancelable = false
    var<private> Hud:?text_hud_component = false
    var<private> HudEntity:?entity = false

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        if (Holder := Entity.GetComponent[gimmick_key_holder_component]):
            Made := entity{}
            Entity.AddEntities(array{Made})
            Style := KeyText()
            MadeHud := text_hud_component{Entity := Made, PositionXRatio := KeyHudXRatio(), PositionYRatio := KeyHudYRatio(), TextColor := Style.Color, TextSize := Style.Size, BackgroundColor := KeyPanelColor(), BackgroundOpacity := KeyPanelOpacity()}
            Made.AddComponents(array{MadeHud})
            set HudEntity = option{Made}
            set Hud = option{MadeHud}
            set Subscription = option{Holder.CountChangedEvent.Subscribe(OnCountChanged)}
            OnCountChanged(Holder.GetCount())
        else:
            Print("[gimmick_key_hud_component] No gimmick_key_holder_component on the same entity (the key count will not be shown)")

    OnEndSimulation<override>():void =
        Subscription.CancelIfSet()
        set Subscription = false
        set Hud = false
        if (Found := HudEntity?):
            Found.RemoveFromParent()
        set HudEntity = false
        (super:)OnEndSimulation()

    # The key count changed: show "KEY × N" for 1 or more, hide at 0
    OnCountChanged<private>(Count:int):void =
        if (Found := Hud?):
            if (Count > 0):
                Found.SetText(KeyCountMessage("{Count}"))
                Found.Activate()
            else:
                Found.Deactivate()
