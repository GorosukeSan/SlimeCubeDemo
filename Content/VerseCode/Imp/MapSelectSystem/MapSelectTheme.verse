using { /Verse.org/Colors }
using { /UnrealEngine.com/Temporary/UI }
using { Library.WidgetSystem }
using { Library.WidgetSystem.MarkerKit }
using { Library.PickupSystem.HudKit }
using { UiSystem }

# ---- Text ----
# Screen heading ("Select a Map")
ThemeHeadingText<public>()<transacts>:widget_text_style = widget_text_style{Color := ThemeWhite(), Size := 52.0}

# Hint at the bottom of the screen
ThemeHintText<public>()<transacts>:widget_text_style = widget_text_style{Color := ThemeWhite(), Size := 20.0}

# ---- Map select background (a space-like gradient; placeholder) ----
# The color changes gradually from top -> middle -> bottom. Built from wide bands stacked vertically (Verse UI has no gradient widget)
# Top color (deep navy)
ThemeSpaceTopColor<public>()<computes>:color = color{R := 0.02, G := 0.03, B := 0.13}

# Middle color (purple)
ThemeSpaceMiddleColor<public>()<computes>:color = color{R := 0.17, G := 0.06, B := 0.30}

# Bottom color (almost black)
ThemeSpaceBottomColor<public>()<computes>:color = color{R := 0.01, G := 0.01, B := 0.03}

# Height where the middle color is strongest (vertical screen ratio, 0.0 to 1.0; 0 at the top)
ThemeSpaceMiddleRatio<public>()<computes>:float = 0.55

# Number of bands (more is smoother, but adds widgets)
ThemeSpaceBandCount<public>()<computes>:int = 48

# Opacity of the whole background (applied to bands and stars; 0.0 to 1.0)
ThemeSpaceOpacity<public>()<computes>:float = 1.0

# Number of stars
ThemeSpaceStarCount<public>()<computes>:int = 40

# Star color
ThemeSpaceStarColor<public>()<computes>:color = ThemeWhite()

# Smallest star size (px)
ThemeSpaceStarMinPx<public>()<computes>:float = 2.0

# Largest star size (px)
ThemeSpaceStarMaxPx<public>()<computes>:float = 4.0

# Lowest star opacity
ThemeSpaceStarMinOpacity<public>()<computes>:float = 0.25

# Highest star opacity
ThemeSpaceStarMaxOpacity<public>()<computes>:float = 0.9

# Seed of the star layout (changing it changes star positions, sizes and opacity; the same seed always gives the same layout)
ThemeSpaceStarSeed<public>()<computes>:int = 20261109

# ---- Stage select (the list; map_select_component) ----
# Number of stages per page. Beyond that, Prev / Next turn the page
ThemeStageRowsPerPage<public>()<computes>:int = 5

# Size of one row (pixels at 1080p) and the gap between rows
ThemeStageRowWidthPx<public>()<computes>:float = 1040.0

ThemeStageRowHeightPx<public>()<computes>:float = 112.0

ThemeStageRowGapPx<public>()<computes>:float = 10.0

# Padding inside a row and the frame thickness
ThemeStageRowPaddingPx<public>()<computes>:float = 12.0

ThemeStageRowBorderPx<public>()<computes>:float = 4.0

# Thumbnail on the left of a row (16:9; a panel in the map's AccentColor if there is none)
ThemeStageThumbWidthPx<public>()<computes>:float = 156.0

ThemeStageThumbHeightPx<public>()<computes>:float = 88.0

# Row background color and opacity (rows that cannot be pressed are multiplied by ThemeStageRowLockedOpacity)
ThemeStageRowColor<public>()<computes>:color = ThemeInk()

ThemeStageRowOpacity<public>()<computes>:float = 0.88

ThemeStageRowLockedOpacity<public>()<computes>:float = 0.5

# Frame color of the highlighted row (mouse hover / gamepad focus)
ThemeStageRowHighlightColor<public>()<computes>:color = ThemeYellow()

# Frame color of the picked row, and how much the other rows are dimmed
ThemeStageRowChosenColor<public>()<computes>:color = ThemeCrystal()

ThemeStageRowDimOpacity<public>()<computes>:float = 0.55

# Row text: name, description, record (best / no record), not selectable yet
ThemeStageNameText<public>()<transacts>:widget_text_style = widget_text_style{Color := ThemeWhite(), Size := 30.0, Justification := text_justification.Left}

ThemeStageDescriptionText<public>()<transacts>:widget_text_style = widget_text_style{Color := ThemeLight(), Size := 18.0, Justification := text_justification.Left}

ThemeStageRecordText<public>()<transacts>:widget_text_style = widget_text_style{Color := ThemeYellow(), Size := 22.0, Justification := text_justification.Right}

ThemeStageLockedTextStyle<public>()<transacts>:widget_text_style = widget_text_style{Color := ThemeLight(), Size := 20.0, Justification := text_justification.Right}

# Difficulty badge (background is the map's AccentColor)
ThemeStageBadgeText<public>()<transacts>:widget_text_style = widget_text_style{Color := ThemeWhite(), Size := 16.0}

# ---- Stage list: what sits around the rows (vertical screen ratios, 0 top .. 1 bottom, unless px) ----
# Heading: this far above the top edge of the rows, but never higher than the limit
ThemeListTitleGapY<public>()<computes>:float = 0.07

ThemeListTitleMinY<public>()<computes>:float = 0.05

# Paging row (Prev, page number, Next): this far below the bottom edge of the rows, but never lower than the limit
ThemePageNavGapY<public>()<computes>:float = 0.045

ThemePageNavMaxY<public>()<computes>:float = 0.86

# Paging row: space between its parts (px) and the fixed box of the page number (px)
ThemePageNavSpacingPx<public>()<computes>:float = 24.0

ThemePageLabelWidthPx<public>()<computes>:float = 110.0

ThemePageLabelHeightPx<public>()<computes>:float = 40.0

# Hint: this far below the paging row (several pages) or below the rows (one page), but never lower than the limit
ThemeListHintAfterNavGapY<public>()<computes>:float = 0.07

ThemeListHintGapY<public>()<computes>:float = 0.05

ThemeListHintMaxY<public>()<computes>:float = 0.96

# Inner padding of the panel behind the hint, the "no maps" text and a mode tab's description (px)
ThemeHintPanelPaddingPx<public>()<computes>:float = 16.0

# Flat buttons ("3D Map", "List", "Play", "Back"): background, highlighted background, frame, text
ThemeFlatButtonColor<public>()<computes>:color = ThemeInk()

ThemeFlatButtonOpacity<public>()<computes>:float = 0.9

ThemeFlatButtonHighlightColor<public>()<computes>:color = color{R := 0.22, G := 0.27, B := 0.52}

ThemeFlatButtonBorderPx<public>()<computes>:float = 3.0

ThemeFlatButtonText<public>()<transacts>:widget_text_style = widget_text_style{Color := ThemeWhite(), Size := 24.0}

# The "3D Map" button (bottom right of the list) and "List" (bottom right of the 3D map): center (screen ratio) and size (px)
ThemeCornerButtonX<public>()<computes>:float = 0.885

ThemeCornerButtonY<public>()<computes>:float = 0.92

ThemeCornerButtonWidthPx<public>()<computes>:float = 260.0

ThemeCornerButtonHeightPx<public>()<computes>:float = 64.0

# Center detail panel (px). The buttons (Back, Play) sit side by side, ThemeMap3DPanelButtonLiftPx above the bottom edge of the panel
ThemeMap3DPanelWidthPx<public>()<computes>:float = 1000.0

ThemeMap3DPanelHeightPx<public>()<computes>:float = 600.0

ThemeMap3DPanelOpacity<public>()<computes>:float = 0.95

ThemeMap3DPanelBorderPx<public>()<computes>:float = 5.0

ThemeMap3DPanelPaddingPx<public>()<computes>:float = 28.0

ThemeMap3DPanelImageWidthPx<public>()<computes>:float = 448.0

ThemeMap3DPanelImageHeightPx<public>()<computes>:float = 252.0

ThemeMap3DPanelNameText<public>()<transacts>:widget_text_style = widget_text_style{Color := ThemeWhite(), Size := 46.0, Justification := text_justification.Left}

ThemeMap3DPanelDescriptionText<public>()<transacts>:widget_text_style = widget_text_style{Color := ThemeLight(), Size := 22.0, Justification := text_justification.Left}

# Card of a map not cleared yet
ThemeNoRecordText<public>:string = "No Record"

# Hint at the bottom of map select
ThemeMapSelectHintText<public>:string = "Pick a stage to start"

# Map select paging buttons, and the current page (from 1)
ThemePagePrevText<public>:string = "< Prev"

ThemePageNextText<public>:string = "Next >"

ThemePageText<public>(Page:int, Count:int)<transacts>:string = "{Page} / {Count}"

# Card of a map not unlocked yet (Name = name of the map to clear first)
ThemeLockedText<public>(Name:string)<transacts>:string = "Clear {Name} to unlock"

# 3D map: the button at the bottom right of the list (the 3D map's own texts are in MapViewTheme.verse)
ThemeMap3DButtonText<public>:string = "3D Map"

# Tab bar (shown when the menu has extra tabs): height on the screen (ratio), button size, the stage list's name
ThemeTabBarY<public>()<computes>:float = 0.075
ThemeTabWidthPx<public>()<computes>:float = 260.0
ThemeTabHeightPx<public>()<computes>:float = 56.0
# Space between two tab buttons (px)
ThemeTabGapPx<public>()<computes>:float = 12.0
ThemeTabStagesText<public>:string = "Stages"
# Horizontal center of what a tab puts on its page (screen ratio)
ThemeTabPageX<public>()<computes>:float = 0.5

# Collection tab
ThemeCollectionTabText<public>:string = "Collection"
ThemeCollectionLockedName<public>:string = "???"
ThemeCollectionLockedDescription<public>:string = "Not found yet. Pick it up in a stage to unlock it."
ThemeCollectionColumns<public>()<computes>:int = 6
ThemeCollectionTileWidthPx<public>()<computes>:float = 176.0
ThemeCollectionTileHeightPx<public>()<computes>:float = 52.0
ThemeCollectionCountText<public>(Have:int, Total:int)<transacts>:string = "Items  {Have} / {Total}"
ThemeCollectionLockedColor<public>()<computes>:color = color{R := 0.16, G := 0.18, B := 0.30}
# Layout, top to bottom (vertical screen ratios): the count, the grid of tiles (space between tiles in px), the card of the entry looked at (px)
ThemeCollectionCountY<public>()<computes>:float = 0.145
ThemeCollectionGridY<public>()<computes>:float = 0.275
ThemeCollectionTileGapPx<public>()<computes>:float = 8.0
ThemeCollectionCardY<public>()<computes>:float = 0.56
ThemeCollectionCardWidthPx<public>()<computes>:float = 1000.0
ThemeCollectionCardHeightPx<public>()<computes>:float = 230.0
# Shown instead when the world has no collection (a setup mistake), and where
ThemeCollectionMissingText<public>:string = "No collection_component found"
ThemeCollectionMissingY<public>()<computes>:float = 0.5

# ---- Wording: the stage list
ThemeMapSelectTitleText<public>:string = "Select a Map"
ThemeMapSelectEmptyText<public>:string = "No maps available"

# ---- Wording: a mode tab (map_select_mode_tab_component). The defaults describe the Tag mode; the option names are the ones the mode's
#   own rules read (they keep the same names in their own theme file: change both together)
ThemeModeTabTitleText<public>:string = "Tag"
ThemeModeTabDescriptionText<public>:string = "Touch to tag. Pick a rule and how tough the NPCs are, then play."
ThemeModeOptionGroups<public>:[]string = array{"Rule", "Level", "Size", "Start"}
ThemeModeOptionNames<public>:[]string = array{"Classic", "Spread", "Knockout", "Easy", "Normal", "Hard", "Group", "1 on 1", "Random", "Chase", "Run"}
ThemeModeOptionHints<public>:[]string = array{
    "Classic: one IT. A touch passes it on. Whoever is IT at the end loses.",
    "Spread: everyone IT touches becomes IT too. Stay free until the time runs out.",
    "Knockout: whoever IT touches is out. IT wins by catching everyone.",
    "Easy: two slow NPCs.", "Normal: three NPCs.", "Hard: five quick NPCs that cut you off.",
    "Group: you against the whole pack.", "1 on 1: just you and one NPC.",
    "Random: anyone may start as IT.", "Chase: you start as IT.", "Run: you start free; an NPC is IT."}
ThemeModePlayText<public>(MapName:string)<transacts>:string = "Play  {MapName}"
ThemeModeNoMapText<public>:string = "No map for this mode yet"

# ---- Layout: a mode tab, top to bottom (vertical screen ratios; sizes and gaps in px)
# The description panel
ThemeModeDescriptionY<public>()<computes>:float = 0.15
# The choice groups: one row per group (its name in a box of a fixed width, then one button per option)
ThemeModeOptionsY<public>()<computes>:float = 0.34
ThemeModeGroupLabelWidthPx<public>()<computes>:float = 90.0
ThemeModeOptionWidthPx<public>()<computes>:float = 230.0
ThemeModeOptionHeightPx<public>()<computes>:float = 50.0
# Space between the options of a row, and between two rows
ThemeModeOptionGapPx<public>()<computes>:float = 12.0
ThemeModeGroupGapPx<public>()<computes>:float = 10.0
# The lines explaining the selected options: space between lines and the inner padding of their panel
ThemeModeHintsY<public>()<computes>:float = 0.60
ThemeModeHintGapPx<public>()<computes>:float = 6.0
ThemeModeHintPanelPaddingPx<public>()<computes>:float = 14.0
# The Play buttons (one per map, stacked), or the "no map" text in their place
ThemeModePlayY<public>()<computes>:float = 0.80
ThemeModePlayWidthPx<public>()<computes>:float = 520.0
ThemeModePlayHeightPx<public>()<computes>:float = 72.0
ThemeModePlayGapPx<public>()<computes>:float = 12.0
