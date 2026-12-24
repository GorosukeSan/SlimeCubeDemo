using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { Library.SceneGraphSystem }
using { CoreSystem }
using { FlowSystem.TooltipKit }

# What it does: lobby standing spots. Lines up the custom characters of players choosing a map (core_in_lobby_tag) around this entity, Columns per row and SpacingCm apart, and holds them there
# Placement: a top-level entity (no parent, named Lobby). Put it on the floor (feet height). Add map select (map_select_component) to the same entity
# When: from start until stopped. flow_game_component asks for positions with GetSpotPosition
# Tags: flow_lobby_tag on this entity (flow_game_component finds it by this tag)
flow_lobby_component<public> := class<final_super>(component):

    # Spacing between spots (cm). Default 250
    @editable_number(float):
        ToolTip := LobbySpacingToolTip
        Categories := array{FlowCategory}
        MinValue := option{50.0}
        MaxValue := option{10000.0}
    SpacingCm<public>:float = 250.0
    # Number per row (beyond that, the next row back). Default 4
    @editable_number(int):
        ToolTip := LobbyColumnsToolTip
        Categories := array{FlowCategory}
        MinValue := option{1}
        MaxValue := option{100}
    Columns<public>:int = 4
    # Horizontal facing of standing players (degrees; added to this entity's rotation). Default 0
    @editable_number(float):
        ToolTip := LobbyYawToolTip
        Categories := array{FlowCategory}
        MinValue := option{-360.0}
        MaxValue := option{360.0}
    YawDegrees<public>:float = 0.0

    RoleTags<private>:core_entity_tags = core_entity_tags{}

    var<private> NextSpot:int = 0
    SpotCount<private>:int = 16

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        RoleTags.Add(Entity, flow_lobby_tag{})

    OnEndSimulation<override>():void =
        RoleTags.RemoveAll()
        (super:)OnEndSimulation()

    # The next player's spot index (cycles; wraps to the first after SpotCount players)
    TakeNextSpot<public>():int =
        Spot := NextSpot
        if (Next := Mod[NextSpot + 1, SpotCount]):
            set NextSpot = Next
        Spot

    # Spot number Index (from 0) (feet; world, cm). In this entity's orientation: Columns across, left and right, then rows behind
    GetSpotPosition<public>(Index:int)<transacts>:vector3 =
        Count := Max(Columns, 1)
        Safe := Max(Index, 0)
        if (Column := Mod[Safe, Count], Row := Quotient[Safe, Count]):
            Transform := Entity.GetGlobalTransform()
            Centered := (Column * 1.0) - (Count - 1) * 0.5
            Local := vector3{Forward := -SpacingCm * (Row * 1.0), Left := SpacingCm * Centered, Up := 0.0}
            Transform.Translation + Local * Transform.Rotation
        else:
            Entity.GetGlobalTranslation()

    # Horizontal facing of standing players (degrees)
    GetSpotYawDegrees<public>()<transacts>:float =
        Entity.GetGlobalTransform().Rotation.GetYawPitchRollDegrees()(0) + YawDegrees
