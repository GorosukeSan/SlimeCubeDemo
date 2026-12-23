using { /Verse.org/SceneGraph }

# Shows (Enable) or hides (Disable) every mesh_component on InEntity, and with IncludeDescendants on every entity below it.
#   For looks made of several meshes that appear and disappear together (a marker, a rope, a picked-up item)
(InEntity:entity).SetMeshesEnabled<public>(Value:logic, ?IncludeDescendants:logic = false):void =
    for (Each : InEntity.GetComponents(), Mesh := mesh_component[Each]):
        if (Value?) then Mesh.Enable() else Mesh.Disable()
    if (IncludeDescendants?):
        for (Mesh : InEntity.FindDescendantComponents(mesh_component)):
            if (Value?) then Mesh.Enable() else Mesh.Disable()
