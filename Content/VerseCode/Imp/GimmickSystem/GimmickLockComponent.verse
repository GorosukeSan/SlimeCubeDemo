using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { Library.SceneGraphSystem }
using { Library.CharacterSystem }
using { Library.CharacterSystem.SurfaceKit }
using { CoreSystem }
using { GimmickSystem.TooltipKit }

# What it does: a locked cube (Kind = lock in the level editor; black). Normally impassable like any platform or wall. When the custom character of a core_playing_tag player touches it while holding a key, it uses one key and opens
#   Opening: collision and touch turn off at once (passable), then it shrinks over OpenSeconds and vanishes. Touching without a key does nothing (just a wall)
#   A map reset (course_map_component.ResetGimmicks; core_resettable) returns it to closed, whether open or mid-shrink
# Placement: the block's entity (same entity as gimmick_block_component, the mesh and character_surface_component)
# When: from start until it stops. Each time a touch begins (if you keep touching without a key and get one later it does not open; step away and touch again)
# Events: OpenedEvent (the player who opened it)
# Tags: adds the role tag gimmick_lock_tag to this entity. Checks core_playing_tag on the toucher
# Requires: gimmick_key_holder_component on the toucher's body. Without it the cube does not open
# ⚠ Unverified: hiding relies on Disable + Collidable = false stopping the custom character's sweep; see the note on SetBlockPresence in GimmickShared.verse
gimmick_lock_component<public> := class<final_super>(component, core_resettable):

    # Seconds to shrink and vanish after opening. 0 vanishes at once. Default 0.3
    @editable_number(float):
        ToolTip := LockOpenSecondsToolTip
        Categories := array{GimmickCategory}
        MinValue := option{0.0}
        MaxValue := option{10.0}
    OpenSeconds<public>:float = 0.3

    OpenedEventInternal<private><final>:event(agent) = event(agent){}

    # Fires with the opener each time it opens (Await / Subscribe; cannot be signaled from outside)
    OpenedEvent<public><final>:listenable(agent) = MakeProxyListenable(OpenedEventInternal)

    var<private> Subscription:?cancelable = false
    var<private> Home:transform = transform{}
    var<private> Opened:logic = false
    # Counter that invalidates an old animation after a reset
    var<private> Generation:int = 0

    RoleTags<private>:core_entity_tags = core_entity_tags{}

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        RoleTags.Add(Entity, gimmick_lock_tag{})
        set Home = Entity.GetGlobalTransform()
        MaybeSurface := Entity.FindOwnSurface("gimmick_lock_component")
        if (Surface := MaybeSurface?):
            set Subscription = option{Surface.ContactEvent.Subscribe(OnContact)}

    OnEndSimulation<override>():void =
        RoleTags.RemoveAll()
        Subscription.CancelIfSet()
        set Subscription = false
        set Generation += 1
        (super:)OnEndSimulation()

    # Succeeds if open
    IsOpened<public>()<decides><transacts>:void =
        Opened?

    # Returns to closed (core_resettable). If mid-shrink, stops and restores the original size
    Reset<override>():void =
        set Generation += 1
        if (Opened?):
            set Opened = false
            Entity.SetGlobalTransform(Home)
            Show(true)

    OnContact<private>(Payload:tuple(character_motor_component, character_surface_contact)):void =
        Motor := Payload(0)
        if (not Opened?, Payload(1) = character_surface_contact.Touched, Player := Motor.FindPlayingAgent[], Holder := Motor.FindKeyHolder[]):
            Used := Holder.UseKey()
            if (Used?):
                Open(Player)

    Open<private>(Player:agent):void =
        set Opened = true
        set Generation += 1
        # Make it passable first (the visual shrinks, then vanishes)
        SetSolid(false)
        OpenedEventInternal.Signal(Player)
        spawn{Entity.PlayBlockBurst(GimmickBurstLock())}
        spawn{OpenSequence(Generation)}

    # Shrink animation: shrinks toward the bottom center (the origin) and vanishes. The size is restored afterwards (for showing it again on reset)
    OpenSequence<private>(MyGeneration:int)<suspends>:void =
        Steps := 8
        StepSeconds := OpenSeconds / (Steps * 1.0)
        var Step:int = 0
        var Ratio:float = 1.0
        if (OpenSeconds > 0.0):
            loop:
                if (Step >= Steps or MyGeneration <> Generation):
                    break
                Sleep(StepSeconds)
                set Step += 1
                set Ratio -= 0.9 / (Steps * 1.0)
                if (MyGeneration = Generation):
                    Entity.SetGlobalTransform(transform{Translation := Home.Translation, Rotation := Home.Rotation, Scale := vector3{Forward := Home.Scale.Forward * Ratio, Left := Home.Scale.Left * Ratio, Up := Home.Scale.Up * Ratio}})
        if (MyGeneration = Generation):
            ShowMesh(false)
            Entity.SetGlobalTransform(Home)

    # Shows or hides the mesh and touch box on the same entity
    Show<private>(Visible:logic):void =
        Entity.SetBlockPresence(Visible, Visible)

    ShowMesh<private>(Visible:logic):void =
        Entity.SetBlockVisible(Visible)

    # Toggles collision and touch (the visual is unchanged)
    SetSolid<private>(Solid:logic):void =
        Entity.SetBlockPresence(true, Solid)
