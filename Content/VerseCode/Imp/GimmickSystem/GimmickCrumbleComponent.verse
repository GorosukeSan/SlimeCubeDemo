using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { Library.SceneGraphSystem }
using { Library.CharacterSystem }
using { Library.CharacterSystem.SurfaceKit }
using { CoreSystem }
using { GimmickSystem.TooltipKit }

# What it does: a crumbling floor (brown) that vanishes shortly after being stepped on and comes back after a while. When the custom character steps on it, it vanishes after DelaySeconds (the mesh on the same entity becomes invisible and non-colliding, and the touch box is turned off) and returns after RespawnSeconds
#   A map reset (course_map_component.ResetGimmicks; core_resettable) brings it back at once, even mid-vanish
# Placement: the block's entity (same entity as gimmick_block_component, the mesh and character_surface_component)
# When: from start until it stops. On each step-on (not counted while vanishing or gone)
# Events: CrumbledEvent (vanished), RestoredEvent (returned)
# Tags: adds the role tag gimmick_crumble_tag to this entity
# ⚠ Unverified: hiding relies on Disable + Collidable = false stopping the custom character's sweep; see the note on SetBlockPresence in GimmickShared.verse
gimmick_crumble_component<public> := class<final_super>(component, core_resettable):

    # Seconds from step-on until it vanishes. Default 0.6
    @editable_number(float):
        ToolTip := CrumbleDelayToolTip
        Categories := array{GimmickCategory}
        MinValue := option{0.0}
        MaxValue := option{60.0}
    DelaySeconds<public>:float = 0.6
    # Seconds from vanishing until it returns. Default 3
    @editable_number(float):
        ToolTip := CrumbleRespawnToolTip
        Categories := array{GimmickCategory}
        MinValue := option{0.1}
        MaxValue := option{600.0}
    RespawnSeconds<public>:float = 3.0

    CrumbledEventInternal<private><final>:event(tuple()) = event(tuple()){}
    RestoredEventInternal<private><final>:event(tuple()) = event(tuple()){}

    # Fires when it vanishes (Await / Subscribe; cannot be signaled from outside)
    CrumbledEvent<public><final>:listenable(tuple()) = MakeProxyListenable(CrumbledEventInternal)

    # Fires when it returns (by time or by a reset)
    RestoredEvent<public><final>:listenable(tuple()) = MakeProxyListenable(RestoredEventInternal)

    var<private> Subscription:?cancelable = false
    # true while about to vanish or gone
    var<private> Busy:logic = false
    # Counter that invalidates old waits after a reset
    var<private> Generation:int = 0

    RoleTags<private>:core_entity_tags = core_entity_tags{}

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        RoleTags.Add(Entity, gimmick_crumble_tag{})
        MaybeSurface := Entity.FindOwnSurface("gimmick_crumble_component")
        if (Surface := MaybeSurface?):
            set Subscription = option{Surface.ContactEvent.Subscribe(OnContact)}

    OnEndSimulation<override>():void =
        RoleTags.RemoveAll()
        Subscription.CancelIfSet()
        set Subscription = false
        set Generation += 1
        set Busy = false
        (super:)OnEndSimulation()

    # Succeeds while about to vanish or gone
    IsCrumbling<public>()<decides><transacts>:void =
        Busy?

    # Starts vanishing now (same as being stepped on). Does nothing if already vanishing or gone
    Trigger<public>():void =
        if (not Busy?):
            set Busy = true
            set Generation += 1
            spawn{Entity.PlayBlockBurst(GimmickBurstCrack())}
            spawn{Run(Generation)}

    # Brings it back at once, even mid-vanish (core_resettable)
    Reset<override>():void =
        set Generation += 1
        if (Busy?):
            set Busy = false
            Show(true)
            RestoredEventInternal.Signal(())

    OnContact<private>(Payload:tuple(character_motor_component, character_surface_contact)):void =
        if (Payload(1) = character_surface_contact.SteppedOn):
            Trigger()

    Run<private>(MyGeneration:int)<suspends>:void =
        Sleep(DelaySeconds)
        if (MyGeneration <> Generation):
            return
        Show(false)
        spawn{Entity.PlayBlockBurst(GimmickBurstBreak())}
        CrumbledEventInternal.Signal(())
        Sleep(RespawnSeconds)
        if (MyGeneration <> Generation):
            return
        Show(true)
        set Busy = false
        RestoredEventInternal.Signal(())

    # Shows or hides the mesh and touch box on the same entity
    Show<private>(Visible:logic):void =
        Entity.SetBlockPresence(Visible, Visible)
