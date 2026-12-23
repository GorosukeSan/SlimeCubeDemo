using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/Colors }
using { /UnrealEngine.com/Temporary/UI }
using { /UnrealEngine.com/Temporary/SpatialMath }
using { /Fortnite.com/UI }
using { Library.SceneGraphSystem }
using { Library.PlayerSystem }
using { Library.WidgetSystem }
using { Library.WidgetSystem.CardKit }

# The backdrop of the lobby menu: a vertical color gradient with a scattering of stars (drawn with color blocks; no texture)

# Map select background (a space-like gradient; placeholder). Returns a canvas to place full screen. Colors, band count and stars come from the theme's Space... values
#   Verse UI has no gradient widget, so wide color_blocks (bands) are stacked vertically with gradually changing colors, and small color_blocks (stars) are scattered on top
#   Star positions, sizes and opacity are derived from ThemeSpaceStarSeed (no randomness; the same layout every time)
MakeSpaceBackground<internal>():canvas =
    Back := canvas{}
    Opacity := ThemeSpaceOpacity()
    BandCount := Max(ThemeSpaceBandCount(), 1)
    Step := 1.0 / (1.0 * BandCount)
    for (Index := 0..BandCount - 1):
        MinY := Step * Index
        MaxY := if (Index = BandCount - 1) then 1.0 else Step * (Index + 1)
        Band := color_block{DefaultColor := SpaceGradientColor(MinY + Step * 0.5), DefaultOpacity := ToOpacity(Opacity)}
        # Overlap 1px downward so no gap shows between bands
        BandSlot := canvas_slot:
            Anchors := anchors{Minimum := vector2{X := 0.0, Y := MinY}, Maximum := vector2{X := 1.0, Y := MaxY}}
            Offsets := margin{Left := 0.0, Top := 0.0, Right := 0.0, Bottom := -1.0}
            Widget := Band
        Back.AddWidget(BandSlot)
    var Seed:int = ThemeSpaceStarSeed()
    for (Index := 0..ThemeSpaceStarCount() - 1):
        set Seed = NextSpaceHash(Seed)
        X := 0.01 + 0.98 * SpaceHashRatio(Seed)
        set Seed = NextSpaceHash(Seed)
        Y := 0.01 + 0.98 * SpaceHashRatio(Seed)
        set Seed = NextSpaceHash(Seed)
        Size := Lerp(ThemeSpaceStarMinPx(), ThemeSpaceStarMaxPx(), SpaceHashRatio(Seed))
        set Seed = NextSpaceHash(Seed)
        StarOpacity := Lerp(ThemeSpaceStarMinOpacity(), ThemeSpaceStarMaxOpacity(), SpaceHashRatio(Seed)) * Opacity
        Star := color_block{DefaultColor := ThemeSpaceStarColor(), DefaultOpacity := ToOpacity(StarOpacity), DefaultDesiredSize := vector2{X := Size, Y := Size}}
        Back.AddWidget(MakeScreenSlot(Star, X, Y))
    Back

# Color of the background gradient at vertical screen ratio Ratio (0 at the top) (top -> middle -> bottom)
SpaceGradientColor<internal>(Ratio:float)<computes>:color =
    Middle := Clamp(ThemeSpaceMiddleRatio(), 0.001, 0.999)
    if (Ratio <= Middle):
        MixColor(ThemeSpaceTopColor(), ThemeSpaceMiddleColor(), Ratio / Middle)
    else:
        MixColor(ThemeSpaceMiddleColor(), ThemeSpaceBottomColor(), (Ratio - Middle) / (1.0 - Middle))

# Deterministic number sequence for laying out the stars (0 to 2147483647; the same Seed gives the same number)
NextSpaceHash<internal>(Seed:int)<computes>:int =
    if (Next := Mod[Seed * 1103515245 + 12345, 2147483648]) then Next else 0

# Converts a NextSpaceHash number to a ratio from 0.0 to 1.0
SpaceHashRatio<internal>(Value:int)<computes>:float =
    (1.0 * Value) / 2147483648.0
