using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { Library.SceneGraphSystem }
using { Package.CharacterSystem }
using { CoreSystem }
using { GimmickSystem.TooltipKit }
using { GimmickSystem.TagKit }

# What it does: a sticky block. While a custom character touches it (stands on it, presses against its side or hangs under it), the body is
#   given the cling ability (the same one the Slime orb gives), so it can climb this block's walls and crawl under it without holding the orb.
#   The ability stays for GraceSeconds after the touch ends, so moving between neighbouring slime blocks does not drop the body.
# Placement: the block's entity (same entity as gimmick_block_component, the mesh and character_surface_component). Written by the level editor's push (kind slime)
# When: from start until it stops; per body, from the touch until GraceSeconds after it ends
# Tags: adds the role tag gimmick_slime_block_tag to this entity
# Requires: character_cling_component on the character (it does the clinging; this block only allows it)
gimmick_slime_block_component<public> := class<final_super>(component):

    # Seconds the body keeps the cling ability after it stops touching the block. Default 0.4
    @editable_number(float):
        ToolTip := SlimeBlockGraceToolTip
        Categories := array{GimmickCategory}
        MinValue := option{0.0}
        MaxValue := option{10.0}
    GraceSeconds<public>:float = 0.4

    var<private> Subscription:?cancelable = false
    var<private> Holds:[]gimmick_slime_hold = array{}

    RoleTags<private>:core_entity_tags = core_entity_tags{}

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        RoleTags.Add(Entity, gimmick_slime_block_tag{})
        MaybeSurface := Entity.FindOwnSurface("gimmick_slime_block_component")
        if (Surface := MaybeSurface?):
            set Subscription = option{Surface.ContactEvent.Subscribe(OnContact)}

    OnEndSimulation<override>():void =
        RoleTags.RemoveAll()
        Subscription.CancelIfSet()
        set Subscription = false
        for (Each : Holds):
            Each.Release()
        set Holds = array{}
        (super:)OnEndSimulation()

    OnContact<private>(Payload:tuple(character_motor_component, character_surface_contact)):void =
        Motor := Payload(0)
        if (Payload(1) = character_surface_contact.Touched):
            if (Hold := FindHold[Motor]):
                Hold.Touch()
            else:
                Made := gimmick_slime_hold{Motor := Motor}
                Made.Touch()
                set Holds += array{Made}
        else if (Payload(1) = character_surface_contact.Untouched):
            if (Hold := FindHold[Motor]):
                spawn{ReleaseLater(Hold)}

    FindHold<private>(Motor:character_motor_component)<decides><transacts>:gimmick_slime_hold =
        Found := for (Each : Holds, Each.Motor = Motor):
            Each
        Found[0]

    # Drops the ability after GraceSeconds unless the body touched the block again in the meantime
    ReleaseLater<private>(Hold:gimmick_slime_hold)<suspends>:void =
        Stamp := Hold.Untouch()
        Sleep(GraceSeconds)
        if (Hold.IsStale[Stamp]):
            Hold.Release()
            set Holds = for (Each : Holds, Each <> Hold):
                Each

# One body's hold on the cling ability from one slime block
gimmick_slime_hold<internal> := class<unique>:
    Motor:character_motor_component
    var Grant:?cancelable = false
    # Goes up on every touch and untouch, so a waiting release can tell whether something happened since
    var Stamp:int = 0
    var Touching:logic = false

    Touch():void =
        set Stamp += 1
        set Touching = true
        if (not Grant?):
            set Grant = option{Motor.AddModifier(character_modifier{GrantsCling := true})}

    Untouch():int =
        set Stamp += 1
        set Touching = false
        Stamp

    # Succeeds if nothing touched or untouched since Seen and the body is not touching now
    IsStale(Seen:int)<decides><transacts>:void =
        Stamp = Seen
        not Touching?

    Release():void =
        Grant.CancelIfSet()
        set Grant = false
