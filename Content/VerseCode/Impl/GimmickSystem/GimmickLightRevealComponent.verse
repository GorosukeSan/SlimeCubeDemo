using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { Package.CharacterSystem }
using { Library.SceneGraphSystem }
using { CoreSystem }
using { GimmickSystem.TooltipKit }
using { GimmickSystem.TagKit }

# What it does: a lit-only platform (Kind = shadow in the level editor). Visible only while lit by a light source (CoreSystem's core_light_source, such as the light a body carries)
#   Lit means: for some lit light (GetLitLightSources; reads the table only, no world search), the nearest distance from its center to this block's box (the box of the character_surface_component on the same entity;
#     the entity position if missing) is within that light's current radius (GetRadiusCm; small while fading). While visible it stays until radius + LightRevealHysteresisCm (no flicker at the edge)
#   Check interval: LightRevealCheckSeconds (0.05 s) while any light is lit, LightRevealIdleSeconds (0.2 s) when none is (hides at once if visible)
#   Collision while unseen: with SolidUnseen off (default) it neither collides nor can be touched while unseen (mesh Disable, Collidable off, touch box off; you can only stand on platforms you light).
#     With it on, you can always stand on it even unseen (only the mesh's Visible is toggled; invisible floors and walls in the dark)
#   Another player's light reveals it too (everyone sees the same thing, because mesh visibility cannot differ per player)
#   A map reset (core_resettable) hides it at once (it reappears on the next check if lit). When a light goes out (effect ends, leaving the map) its range shrinks and platforms vanish from the outside in
# Placement: the block's entity (same entity as gimmick_block_component, the mesh and character_surface_component)
# When: hidden at start, then until it stops
# Tags: gimmick_light_reveal_tag on this entity (derived from core_block_tag; gimmick_block_component's core_block_tag is also attached)
# From outside: IsShown
# ⚠ Unverified: hiding relies on Disable + Collidable = false stopping the custom character's sweep; see the note on SetBlockPresence in GimmickShared.verse
#   Also unverified, only here: whether the sweep hits a mesh with Visible = false (SolidUnseen)
gimmick_light_reveal_component<public> := class<final_super>(component, core_resettable):

    # On: collides even while unseen (can be stood on and bumped into). Off: collides only while lit. Default off
    @editable:
        ToolTip := LightRevealSolidUnseenToolTip
        Categories := array{GimmickCategory}
    SolidUnseen<public>:logic = false

    RoleTags<private>:core_entity_tags = core_entity_tags{}
    var<private> Shown:logic = false

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        RoleTags.Add(Entity, gimmick_light_reveal_tag{})
        Apply(false)

    OnEndSimulation<override>():void =
        RoleTags.RemoveAll()
        set Shown = false
        (super:)OnEndSimulation()

    OnSimulate<override>()<suspends>:void =
        loop:
            Lit := GetLitLightSources()
            if (Lit.Length = 0):
                if (Shown?):
                    Apply(false)
                Sleep(LightRevealIdleSeconds())
            else:
                ShouldShow := IsLitBy(Lit)
                if (ShouldShow?):
                    if (not Shown?):
                        Apply(true)
                else if (Shown?):
                    Apply(false)
                Sleep(LightRevealCheckSeconds())

    # Hides at once (core_resettable; reappears on the next check if lit)
    Reset<override>():void =
        Apply(false)

    # Succeeds if visible now
    IsShown<public>()<decides><transacts>:void =
        Shown?

    # Whether any of Sources lights it (adds a margin while visible)
    IsLitBy<private>(Sources:[]core_light_source)<transacts>:logic =
        Box := GetBoxCm()
        Margin := if (Shown?) then LightRevealHysteresisCm() else 0.0
        var Result:logic = false
        for (Source : Sources, not Result?):
            Radius := Source.GetRadiusCm()
            if (Radius > 0.0, LightDistanceToBoxCm(Source.GetLightPosition(), Box(0), Box(1)) <= Radius + Margin):
                set Result = true
        Result

    # This block's box (world, cm; min corner, max corner). The entity position if there is no touch box
    GetBoxCm<private>()<transacts>:tuple(vector3, vector3) =
        if (Surface := Entity.GetComponent[character_surface_component]):
            Box := Surface.GetBox()
            (Box.MinCm, Box.MaxCm)
        else:
            Center := Entity.GetGlobalTranslation()
            (Center, Center)

    # Show or hide. Collision is always on with SolidUnseen, otherwise only while visible
    Apply<private>(Show:logic):void =
        set Shown = Show
        # With SolidUnseen you can stand on it even unseen (the mesh stays enabled; only its visibility is toggled)
        Entity.SetBlockPresence(Show, if (SolidUnseen?) then true else Show)

# Nearest distance from Point to the box (Low to High) (cm; 0 if inside)
LightDistanceToBoxCm<internal>(Point:vector3, Low:vector3, High:vector3)<transacts>:float =
    DF := Max(Max(Low.Forward - Point.Forward, 0.0), Point.Forward - High.Forward)
    DL := Max(Max(Low.Left - Point.Left, 0.0), Point.Left - High.Left)
    DU := Max(Max(Low.Up - Point.Up, 0.0), Point.Up - High.Up)
    Sqrt(DF * DF + DL * DL + DU * DU)
