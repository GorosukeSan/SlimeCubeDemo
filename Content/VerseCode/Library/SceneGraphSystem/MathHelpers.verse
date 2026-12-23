using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { /Verse.org/Colors }

# Small math helpers for angles, directions, rotations, easing and colors (functions only; nothing is placed).

# Wraps an angle (radians) into (-Pi, Pi]: the shortest way to turn by that angle. 0 for a non-number
#   Use it on an angle difference before blending toward a goal angle (Current + WrapRadians(Goal - Current) * Blend)
WrapRadians<public>(Radians:float)<reads>:float =
    if (Turns := Ceil[(Radians - PiFloat) / (2.0 * PiFloat)]) then Radians - 2.0 * PiFloat * Turns else 0.0

# The horizontal direction of V (Up removed, length 1). Fallback when V is shorter than MinLength horizontally
#   (default: a zero vector stays zero). For a velocity, pass a MinLength in cm/s to ignore a body that barely moves
FlatDirection<public>(V:vector3, ?Fallback:vector3 = vector3{}, ?MinLength:float = 0.001)<reads>:vector3 =
    Size := Sqrt(V.Forward * V.Forward + V.Left * V.Left)
    if (Size > MinLength) then vector3{Forward := V.Forward / Size, Left := V.Left / Size} else Fallback

# A rotation whose forward axis is Front and whose up axis is as close to Up as it can be (both world unit vectors, not parallel).
#   For cameras and other things that look along a direction with a chosen "top"
MakeLookRotation<public>(Front:vector3, Up:vector3)<transacts>:rotation =
    Aim := if (Front.Forward < -0.9999) then MakeRotationFromYawPitchRollDegrees(180.0, 0.0, 0.0) else MakeShortestRotationBetween(vector3{Forward := 1.0}, Front)
    AimedUp := vector3{Up := 1.0} * Aim
    Degrees := ArcTan(DotProduct(CrossProduct(AimedUp, Up), Front), DotProduct(AimedUp, Up)) * 180.0 / PiFloat
    # The turning direction of MakeRotationDegrees is checked by trying it (take the one that brings the up axis onto Up)
    Turned := Aim * MakeRotationDegrees(Front, Degrees)
    if (DotProduct(vector3{Up := 1.0} * Turned, Up) > 0.99) then Turned else Aim * MakeRotationDegrees(Front, -Degrees)

# Smooth ramp from 0 to 1 (smoothstep: slow start, slow end). Ratio is clamped to 0..1
SmoothStep<public>(Ratio:float)<computes>:float =
    C := Clamp(Ratio, 0.0, 1.0)
    C * C * (3.0 - 2.0 * C)

# The color between A and B at T (0 = A, 1 = B; T is not clamped)
MixColor<public>(A:color, B:color, T:float)<computes>:color =
    color{R := A.R + (B.R - A.R) * T, G := A.G + (B.G - A.G) * T, B := A.B + (B.B - A.B) * T}
