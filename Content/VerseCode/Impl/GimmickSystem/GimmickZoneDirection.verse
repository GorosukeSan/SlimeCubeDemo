using { /Verse.org/SpatialMath }

# A world direction for zones (wind zones push this way, gravity zones pull this way). World axes: Forward = +X of the level editor, Right = +Y
gimmick_zone_direction<public> := enum:
    Up
    Down
    Forward
    Back
    Left
    Right

# The direction as a world unit vector
(Direction:gimmick_zone_direction).ToVector<public>()<transacts>:vector3 =
    case (Direction):
        gimmick_zone_direction.Up => vector3{Up := 1.0}
        gimmick_zone_direction.Down => vector3{Up := -1.0}
        gimmick_zone_direction.Forward => vector3{Forward := 1.0}
        gimmick_zone_direction.Back => vector3{Forward := -1.0}
        gimmick_zone_direction.Left => vector3{Left := 1.0}
        gimmick_zone_direction.Right => vector3{Left := -1.0}
