using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }

# What paints the sky behind the result stage. The result system only knows this interface, so the stage also works without a sky
#   (it then stands under whatever sky the level has). Put the component that implements it on the stage entity
result_sky_extension<public> := interface:
    # Paints the sky that belongs to the backdrop called Name (result_show_component calls this when it picks a set)
    ShowSky<public>(Name:string):void
    # The stage has moved: its root now stands at Spot (world, cm)
    MoveSky<public>(Spot:vector3):void

# The sky of the stage InEntity. Fails if it has none
(InEntity:entity).FindResultSky<public>()<decides><transacts>:result_sky_extension =
    Found := for (Component : InEntity.GetComponents(), Sky := result_sky_extension[Component]):
        Sky
    Found[0]
