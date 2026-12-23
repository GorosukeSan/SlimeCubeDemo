using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { Library.PlayerSystem }
using { Library.CharacterSystem }
using { Library.CharacterSystem.SurfaceKit }

# Helpers shared by the gimmick components (no components here)

# The character_surface_component (touch box) on the same entity. If missing, Prints and returns false
# (The caller passes its own method to Surface.ContactEvent.Subscribe. Passing a function received as a parameter to Subscribe fails the UEFN build with V3502, so nothing subscribes here)
(InEntity:entity).FindOwnSurface<public>(Owner:string):?character_surface_component =
    if (Surface := InEntity.GetComponent[character_surface_component]):
        option{Surface}
    else:
        Print("[{Owner}] No character_surface_component on the same entity (touching will do nothing)")
        false

# Sets how the mesh and touch box of InEntity (a block's entity) are presented. The single place where gimmicks show and hide platforms
#   Visible: can be seen. Solid: collides and can be touched (the mesh's Collidable and the custom character's touch box, character_surface_component)
#   Invisible and non-solid: the mesh is disabled (Disable). Invisible but solid (SolidUnseen on a lit-only platform): the mesh stays enabled and only its visibility is turned off
#   ⚠ Unverified (the one note for every gimmick that hides a platform this way: crumbling floor, locked cube, hidden platform, lit-only platform):
#     whether mesh_component Disable + Collidable = false stops the custom character's sweep (FindSweepHits) from hitting this mesh.
#     If it still hits, fixing it here fixes every gimmick
(InEntity:entity).SetBlockPresence<public>(Visible:logic, Solid:logic):void =
    for (Each : InEntity.GetComponents(), Mesh := mesh_component[Each]):
        if (Visible? or Solid?):
            if (not Mesh.IsEnabled[]):
                Mesh.Enable()
            set Mesh.Visible = Visible
        else:
            Mesh.Disable()
        set Mesh.Collidable = Solid
    if (Surface := InEntity.GetComponent[character_surface_component]):
        Surface.SetActive(Solid)

# Only shows or hides InEntity's mesh (collision unchanged). For non-colliding meshes such as keys, and for the look while opening
(InEntity:entity).SetBlockVisible<public>(Visible:logic):void =
    for (Each : InEntity.GetComponents(), Mesh := mesh_component[Each]):
        if (Visible?):
            Mesh.Enable()
        else:
            Mesh.Disable()

# Shows or hides InEntity's mesh and turns its touch box (character_surface_component) on or off with it (collision unchanged).
#   For things that are touched but never collide: keys, ghosts
(InEntity:entity).SetTouchableVisible<public>(Visible:logic):void =
    InEntity.SetBlockVisible(Visible)
    if (Surface := InEntity.GetComponent[character_surface_component]):
        Surface.SetActive(Visible)
