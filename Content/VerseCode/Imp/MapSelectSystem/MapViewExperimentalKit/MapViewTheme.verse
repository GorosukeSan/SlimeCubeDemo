using { /Verse.org/Colors }
using { /UnrealEngine.com/Temporary/UI }
using { Library.WidgetSystem }
using { Library.WidgetSystem.MarkerKit }
using { Library.PickupSystem.HudKit }
using { UiSystem }

# Light gray (description text)
ThemeMuted<public>()<computes>:color = color{R := 0.36, G := 0.39, B := 0.5}

# ---- 3D map (stage overview; map_overview_component in MapViewExperimentalKit) ----
# Camera (the Library's player_orbit_camera): horizontal field of view at 16:9 (degrees) and priority (above the custom character camera 10 and the result camera 100)
ThemeMap3DFovDegrees<public>()<computes>:float = 60.0

ThemeMap3DCameraPriority<public>()<computes>:int = 150

# Pitch when opened (degrees, negative looks down) and the range the pitch can be rotated in
ThemeMap3DStartPitchDegrees<public>()<computes>:float = -40.0

ThemeMap3DMinPitchDegrees<public>()<computes>:float = -85.0

ThemeMap3DMaxPitchDegrees<public>()<computes>:float = -10.0

# Yaw when opened: look at a right angle to the direction the stages line up, then rotate this much more (degrees, counterclockwise seen from above)
ThemeMap3DYawOffsetDegrees<public>()<computes>:float = 20.0

# Margin when framing all stages (1 fits exactly; larger pulls the camera back)
ThemeMap3DFitMargin<public>()<computes>:float = 1.2

# Drag rotation: degrees rotated when dragging across the full screen width / full screen height
ThemeMap3DDragYawDegrees<public>()<computes>:float = 180.0

ThemeMap3DDragPitchDegrees<public>()<computes>:float = 90.0

# Light strength of the pedestal tops of the model (map_diorama_component) (Intensity of M_Core; the color is the AccentColor of the map's card)
ThemeMap3DNodeIntensity<public>()<computes>:float = 4.0

# Whether callout positions are derived back from the player's current camera (true) or computed from the 3D map camera position, direction and field of view (false). Deriving does not depend on the field of view or aspect ratio, but lags slightly while the camera rotates
ThemeMap3DMeasuredProjection<public>()<computes>:logic = true

# When there is no model and the real stages are viewed: how far above the top of the stage (top of the block boxes) the callout tip is placed (cm)
ThemeMap3DPinLiftCm<public>()<computes>:float = 300.0

# A press within this distance (px at 1080p) of the center of a callout body picks that callout
ThemeMap3DPinPickRadiusPx<public>()<computes>:float = 60.0

# Callouts (playable stage: black; stage not selectable yet: gray)
ThemeMap3DPinStyle<public>()<transacts>:widget_bubble_style =
    widget_bubble_style:
        BackColor := color{R := 0.0, G := 0.0, B := 0.0}
        BackOpacity := 0.9
        BorderPx := 3.0
        BorderColor := ThemeWhite()
        BorderOpacity := 0.9
        HighlightColor := ThemeYellow()
        PaddingPx := 6.0
        MinWidthPx := 64.0
        MinHeightPx := 64.0
        TailWidthPx := 26.0
        TailHeightPx := 18.0
        TailSteps := 6

ThemeMap3DLockedPinStyle<public>()<transacts>:widget_bubble_style =
    widget_bubble_style:
        BackColor := color{R := 0.25, G := 0.26, B := 0.3}
        BackOpacity := 0.85
        BorderPx := 3.0
        BorderColor := ThemeMuted()
        BorderOpacity := 0.9
        HighlightColor := ThemeYellow()
        PaddingPx := 6.0
        MinWidthPx := 64.0
        MinHeightPx := 64.0
        TailWidthPx := 26.0
        TailHeightPx := 18.0
        TailSteps := 6

# Text inside a callout
ThemeMap3DPinText<public>()<transacts>:widget_text_style = widget_text_style{Color := ThemeWhite(), Size := 38.0}

ThemeMap3DPanelButtonWidthPx<public>()<computes>:float = 300.0

ThemeMap3DPanelButtonHeightPx<public>()<computes>:float = 72.0

ThemeMap3DPanelButtonGapPx<public>()<computes>:float = 40.0

ThemeMap3DPanelButtonLiftPx<public>()<computes>:float = 36.0

ThemeMap3DListButtonText<public>:string = "List"

ThemeMap3DTitleText<public>:string = "3D Map"

ThemeMap3DHintText<public>:string = "Press a callout for stage details  /  Hold right click (WeaponSecondary) and drag the pointer to rotate the camera"

# Text of the 3D map callouts: not cleared yet, cleared, not selectable yet (if the font lacks the glyph, change it to "OK", "★" or similar)
ThemeMap3DPinUnknownText<public>:string = "?"

ThemeMap3DPinClearedText<public>:string = "✓"

ThemeMap3DPinLockedText<public>:string = "?"

# Buttons of the 3D map detail panel
ThemePlayText<public>:string = "Play"

ThemeBackText<public>:string = "Back"
