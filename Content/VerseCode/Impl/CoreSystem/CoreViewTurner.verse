using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }

# Something on a body that can turn its owner's camera. Code that wants the view to face somewhere only knows this interface;
#   on a body without one the view stays as it is
core_view_turner<public> := interface:
    # Turns the owner's view so that it looks along Direction (world), around the body. From then on the owner turns it as usual
    TurnViewTo<public>(Direction:vector3):void

# The view turner on Body or below it. Fails if there is none
(Body:entity).FindViewTurner<public>()<decides><transacts>:core_view_turner =
    Found := for (Component : Body.FindDescendantComponents(component), Turner := core_view_turner[Component]):
        Turner
    Found[0]
