using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { Library.SceneGraphSystem.TooltipKit }

# Role: puts the direct children of this entity back to the parent-relative positions they had at start, for a short while after start.
#   Why: when an entity made from a prefab is moved in the frame it was added to the scene, only the entity itself moves and the children
#     that are not in the scene yet are left behind, so their parent-relative positions stay off by the distance moved (UEFN v43.00;
#     seen on a character's look floating above its body after the body was moved to its owner)
#   How: at start it remembers the parent-relative position of each direct child; then every frame for SettleSeconds, a child that is off
#     by 1 cm or more gets its position restored (rotation and scale are left alone). Prints once when it fixes something
# Placement: the entity whose children must stay in place (a prefab root that is moved right after it is spawned)
# Requirements / notes: a direct child whose position is written from code after start is put back during SettleSeconds; keep such a
#   child one level further down, or set SettleSeconds to 0
entity_keep_children_component<public> := class<final_super>(component):

    # How many seconds from start to watch the children's positions and put them back. Default 2
    @editable:
        ToolTip := KeepChildrenSettleSecondsToolTip
    SettleSeconds<public>:float = 2.0

    var<private> Homes:[]entity_child_home = array{}

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        set Homes = for (Child : Entity.GetEntities()):
            entity_child_home{Child := Child, Local := Child.GetLocalTransform().Translation}

    OnSimulate<override>()<suspends>:void =
        Start := GetSimulationElapsedTime()
        var Reported:logic = false
        loop:
            if (GetSimulationElapsedTime() - Start >= SettleSeconds):
                break
            Sleep(0.0)
            var Fixed:[]float = array{}
            for (Home : Homes):
                Result := Home.Restore()
                if (Moved := Result?):
                    set Fixed += array{Moved}
            if (Fixed.Length > 0, not Reported?):
                set Reported = true
                var Text:string = ""
                for (Off : Fixed):
                    set Text += " {Off}"
                Print("[entity_keep_children_component] put {Fixed.Length} children back (cm off:{Text})")

# One direct child and its parent-relative position at start
entity_child_home<internal> := class:
    Child<internal>:entity
    Local<internal>:vector3

    # If it is off by 1 cm or more, restores the position only and returns the offset (cm). Returns false if it is not off
    Restore<internal>():?float =
        Current := Child.GetLocalTransform()
        Off := Distance(Current.Translation, Local)
        if (Off < 1.0):
            return false
        Child.SetLocalTransform(transform{Translation := Local, Rotation := Current.Rotation, Scale := Current.Scale})
        option{Off}
