using { /Verse.org/Simulation }
using { /Verse.org/Colors }
using { /UnrealEngine.com/Temporary/UI }
using { /UnrealEngine.com/Temporary/SpatialMath }
using { /Fortnite.com/UI }
using { Library.WidgetSystem }
using { Library.WidgetSystem.CardKit }
using { UiSystem }

# What it does: parts of the stage select screen (looks only; what happens after a press is up to the user of the part). Colors and sizes come from the theme (UiTheme)
#   map_select_stage_row: one row of the list (thumbnail on the left, name and description, difficulty badge and record on the right). Contents are a CardKit widget_card (used as data; the card's own look is not used)
#   map_select_flat_button: a flat text button (its size is fixed, so the Virtual Pointer hit area can be given as a screen ratio)
#   MakeStageOverviewPanel: the large stage detail panel shown in the center of the 3D map (image, name, badge, record, description)
# Placement: code only (used by map select and the 3D map)

# One row of the list (pressable). Made by MakeStageRow. Bind its Button to an action with View.BindAction
map_select_stage_row<public> := class<internal>:
    # Content data (Id is the MapId, Subtitle is the player's record or "Clear ... to unlock", Enabled = false means it cannot be pressed)
    Card<public>:widget_card
    # The pressable part
    Button<public>:button
    Frame<internal>:color_block
    Shade<internal>:color_block

    var<private> Highlighted:logic = false
    var<private> Chosen:logic = false

    # Turns the highlight (mouse hover / gamepad focus) on or off
    SetHighlighted<public>(Value:logic):void =
        set Highlighted = Value
        ApplyFrame()

    # Shows the row as picked (the frame becomes ThemeStageRowChosenColor)
    SetChosen<public>():void =
        set Chosen = true
        ApplyFrame()

    # Dims the row (when another row was picked. 0 restores it)
    SetDimmed<public>(Amount:float):void =
        Shade.SetOpacity(ToOpacity(Amount))

    # While shown on this player's screen, switches the highlight as the mouse hovers or focus arrives (ends when closed. Call with spawn)
    TrackHighlight<public>(View:widget_view)<suspends>:void =
        TrackButtonHighlight(View, Button, SetHighlighted)

    ApplyFrame<private>():void =
        if (Chosen?):
            Frame.SetColor(ThemeStageRowChosenColor())
            Frame.SetOpacity(ToOpacity(1.0))
        else if (Highlighted?):
            Frame.SetColor(ThemeStageRowHighlightColor())
            Frame.SetOpacity(ToOpacity(1.0))
        else:
            Frame.SetOpacity(ToOpacity(0.0))

# While View is shown, tells Apply true / false as Button gets / loses the highlight (mouse hover / gamepad focus). Ends when the screen
#   closes. Shared by the rows and the flat buttons (their TrackHighlight)
TrackButtonHighlight<internal>(View:widget_view, Button:button, Apply:type{_(:logic):void})<suspends>:void =
    race:
        View.HiddenEvent.Await()
        loop:
            Button.HighlightEvent().Await()
            Apply(true)
        loop:
            Button.UnhighlightEvent().Await()
            Apply(false)

# Makes the row for Card (size is the theme's ThemeStageRowWidthPx x ThemeStageRowHeightPx)
MakeStageRow<public>(Card:widget_card):map_select_stage_row =
    Width := ThemeStageRowWidthPx()
    Height := ThemeStageRowHeightPx()
    Border := ThemeStageRowBorderPx()
    Pad := ThemeStageRowPaddingPx()
    Frame := color_block{DefaultColor := ThemeStageRowHighlightColor(), DefaultOpacity := ToOpacity(0.0), DefaultDesiredSize := vector2{X := Width, Y := Height}}
    BackOpacity := if (Card.Enabled?) then ThemeStageRowOpacity() else ThemeStageRowOpacity() * ThemeStageRowLockedOpacity()
    Back := color_block{DefaultColor := ThemeStageRowColor(), DefaultOpacity := ToOpacity(BackOpacity)}
    Shade := color_block{DefaultColor := NamedColors.Black, DefaultOpacity := ToOpacity(0.0)}
    # Left: thumbnail (a colored panel if there is none)
    Thumb := MakeStageImage(Card, ThemeStageThumbWidthPx(), ThemeStageThumbHeightPx())
    # Center: name and description (wrapped, leaving about 300px for the badge / record column on the right)
    TextWidth := Width - ThemeStageThumbWidthPx() - 300.0 - Pad * 4.0 - Border * 2.0
    Texts := stack_box{Orientation := orientation.Vertical}
    Texts.AddWidget(stack_box_slot{Widget := MakeStyledText(StringToMessage(Card.Title), ThemeStageNameText()), HorizontalAlignment := horizontal_alignment.Left})
    if (Card.Description <> ""):
        Normal := ThemeStageDescriptionText()
        # Two lines fit at the normal size; a longer text is set smaller so that it stays inside the row
        Style := if (Card.Description.Length > 105) then widget_text_style{Color := Normal.Color, Size := Normal.Size - 3.5, Justification := text_justification.Left} else Normal
        Texts.AddWidget(stack_box_slot{Widget := MakeWrappedText(Card.Description, Style, TextWidth), HorizontalAlignment := horizontal_alignment.Left, Padding := margin{Top := 4.0}})
    # Right: difficulty badge and record ("Clear ... to unlock" if not selectable yet)
    Side := stack_box{Orientation := orientation.Vertical}
    if (Card.Badge <> ""):
        Side.AddWidget(stack_box_slot{Widget := MakeStageBadge(Card), HorizontalAlignment := horizontal_alignment.Right})
    if (Card.Subtitle <> ""):
        RecordStyle := if (Card.Enabled?) then ThemeStageRecordText() else ThemeStageLockedTextStyle()
        Side.AddWidget(stack_box_slot{Widget := MakeStyledText(StringToMessage(Card.Subtitle), RecordStyle), HorizontalAlignment := horizontal_alignment.Right, Padding := margin{Top := 8.0}})
    Line := stack_box{Orientation := orientation.Horizontal}
    Line.AddWidget(stack_box_slot{Widget := Thumb, VerticalAlignment := vertical_alignment.Center})
    # Name and description are left-aligned (pushed to the left of a frame filling the remaining width; without this they sit in the middle of the frame)
    Line.AddWidget(stack_box_slot{Widget := Texts, VerticalAlignment := vertical_alignment.Center, HorizontalAlignment := horizontal_alignment.Left, Distribution := option{1.0}, Padding := margin{Left := Pad * 1.5, Right := Pad}})
    Line.AddWidget(stack_box_slot{Widget := Side, VerticalAlignment := vertical_alignment.Center, HorizontalAlignment := horizontal_alignment.Right})
    Layers := overlay{}
    Layers.AddWidget(overlay_slot{Widget := Frame, HorizontalAlignment := horizontal_alignment.Fill, VerticalAlignment := vertical_alignment.Fill})
    Layers.AddWidget(overlay_slot{Widget := Back, HorizontalAlignment := horizontal_alignment.Fill, VerticalAlignment := vertical_alignment.Fill, Padding := margin{Left := Border, Top := Border, Right := Border, Bottom := Border}})
    Layers.AddWidget(overlay_slot{Widget := Line, HorizontalAlignment := horizontal_alignment.Fill, VerticalAlignment := vertical_alignment.Center, Padding := margin{Left := Border + Pad, Top := Border, Right := Border + Pad * 1.5, Bottom := Border}})
    Layers.AddWidget(overlay_slot{Widget := Shade, HorizontalAlignment := horizontal_alignment.Fill, VerticalAlignment := vertical_alignment.Fill})
    Made := button{Slot := button_slot{Widget := Layers, HorizontalAlignment := horizontal_alignment.Fill, VerticalAlignment := vertical_alignment.Fill}}
    if (not Card.Enabled?):
        Made.SetEnabled(false)
    map_select_stage_row{Card := Card, Button := Made, Frame := Frame, Shade := Shade}

# Stacks Rows vertically, ThemeStageRowGapPx apart
MakeStageRowList<public>(Rows:[]map_select_stage_row):widget =
    Column := stack_box{Orientation := orientation.Vertical}
    Gap := ThemeStageRowGapPx()
    for (Row : Rows):
        Column.AddWidget(stack_box_slot{Widget := Row.Button, HorizontalAlignment := horizontal_alignment.Center, Padding := margin{Top := Gap * 0.5, Bottom := Gap * 0.5}})
    Column

# Top and bottom edges (vertical screen ratio, 1080p based) of Count rows laid out by MakeStageRowList with their center at vertical screen ratio CenterY
StageRowListEdges<public>(Count:int, CenterY:float)<transacts>:tuple(float, float) =
    Total := (ThemeStageRowHeightPx() + ThemeStageRowGapPx()) * (Max(Count, 1) * 1.0)
    (CenterY - Total * 0.5 / 1080.0, CenterY + Total * 0.5 / 1080.0)

# A flat text button (fixed size). Made by MakeFlatButton
map_select_flat_button<public> := class<internal>:
    # The pressable part
    Button<public>:button
    # Text shown (also the Label in the action list widget_view.GetActions)
    Label<public>:string
    Back<internal>:color_block

    # Turns the highlight (mouse hover / gamepad focus / pressed with the Virtual Pointer) on or off
    SetHighlighted<public>(Value:logic):void =
        Back.SetColor(if (Value?) then ThemeFlatButtonHighlightColor() else ThemeFlatButtonColor())

    # While shown on screen, switches the look as the mouse hovers or focus arrives (ends when closed. Call with spawn)
    TrackHighlight<public>(View:widget_view)<suspends>:void =
        TrackButtonHighlight(View, Button, SetHighlighted)

# A flat button with Text (WidthPx x HeightPx)
MakeFlatButton<public>(Text:string, WidthPx:float, HeightPx:float):map_select_flat_button =
    Border := ThemeFlatButtonBorderPx()
    Frame := color_block{DefaultColor := ThemeWhite(), DefaultOpacity := ToOpacity(0.85), DefaultDesiredSize := vector2{X := WidthPx, Y := HeightPx}}
    Back := color_block{DefaultColor := ThemeFlatButtonColor(), DefaultOpacity := ToOpacity(ThemeFlatButtonOpacity())}
    Layers := overlay{}
    Layers.AddWidget(overlay_slot{Widget := Frame, HorizontalAlignment := horizontal_alignment.Fill, VerticalAlignment := vertical_alignment.Fill})
    Layers.AddWidget(overlay_slot{Widget := Back, HorizontalAlignment := horizontal_alignment.Fill, VerticalAlignment := vertical_alignment.Fill, Padding := margin{Left := Border, Top := Border, Right := Border, Bottom := Border}})
    Layers.AddWidget(overlay_slot{Widget := MakeStyledText(StringToMessage(Text), ThemeFlatButtonText()), HorizontalAlignment := horizontal_alignment.Center, VerticalAlignment := vertical_alignment.Center})
    Made := button{Slot := button_slot{Widget := Layers, HorizontalAlignment := horizontal_alignment.Fill, VerticalAlignment := vertical_alignment.Fill}}
    map_select_flat_button{Button := Made, Label := Text, Back := Back}

# The stage detail panel shown in the center of the 3D map (not pressable; the user of the panel places buttons above its bottom edge). Size is the theme's ThemeMap3DPanelWidthPx x ThemeMap3DPanelHeightPx
#   Image at the top left (an AccentColor panel if there is none); name, difficulty badge and record ("Clear ... to unlock" if not selectable yet) on the right; description below
MakeStageOverviewPanel<public>(Card:widget_card, ?SquareImage:logic = false):widget =
    Width := ThemeMap3DPanelWidthPx()
    Height := ThemeMap3DPanelHeightPx()
    Border := ThemeMap3DPanelBorderPx()
    Pad := ThemeMap3DPanelPaddingPx()
    Frame := color_block{DefaultColor := Card.AccentColor, DefaultOpacity := ToOpacity(1.0), DefaultDesiredSize := vector2{X := Width, Y := Height}}
    Back := color_block{DefaultColor := ThemeInk(), DefaultOpacity := ToOpacity(ThemeMap3DPanelOpacity())}
    # A square picture (an icon) keeps its shape: the wide frame is for stage thumbnails
    ImageW := if (SquareImage?) then ThemeMap3DPanelImageHeightPx() else ThemeMap3DPanelImageWidthPx()
    Image := MakeStageImage(Card, ImageW, ThemeMap3DPanelImageHeightPx())
    SideWidth := Width - ImageW - Pad * 3.0 - Border * 2.0
    Side := stack_box{Orientation := orientation.Vertical}
    Side.AddWidget(stack_box_slot{Widget := MakeWrappedText(Card.Title, ThemeMap3DPanelNameText(), SideWidth), HorizontalAlignment := horizontal_alignment.Left})
    if (Card.Badge <> ""):
        Side.AddWidget(stack_box_slot{Widget := MakeStageBadge(Card), HorizontalAlignment := horizontal_alignment.Left, Padding := margin{Top := 12.0}})
    if (Card.Subtitle <> ""):
        RecordStyle := if (Card.Enabled?) then ThemeStageRecordText() else ThemeStageLockedTextStyle()
        Record := widget_text_style{Color := RecordStyle.Color, Size := RecordStyle.Size + 4.0, Justification := text_justification.Left}
        Side.AddWidget(stack_box_slot{Widget := MakeWrappedText(Card.Subtitle, Record, SideWidth), HorizontalAlignment := horizontal_alignment.Left, Padding := margin{Top := 12.0}})
    Header := stack_box{Orientation := orientation.Horizontal}
    Header.AddWidget(stack_box_slot{Widget := Image, VerticalAlignment := vertical_alignment.Top})
    Header.AddWidget(stack_box_slot{Widget := Side, VerticalAlignment := vertical_alignment.Top, Padding := margin{Left := Pad}})
    Column := stack_box{Orientation := orientation.Vertical}
    Column.AddWidget(stack_box_slot{Widget := Header, HorizontalAlignment := horizontal_alignment.Left})
    if (Card.Description <> ""):
        Column.AddWidget(stack_box_slot{Widget := MakeWrappedText(Card.Description, ThemeMap3DPanelDescriptionText(), Width - Pad * 2.0 - Border * 2.0), HorizontalAlignment := horizontal_alignment.Left, Padding := margin{Top := Pad * 0.75}})
    Layers := overlay{}
    Layers.AddWidget(overlay_slot{Widget := Frame, HorizontalAlignment := horizontal_alignment.Fill, VerticalAlignment := vertical_alignment.Fill})
    Layers.AddWidget(overlay_slot{Widget := Back, HorizontalAlignment := horizontal_alignment.Fill, VerticalAlignment := vertical_alignment.Fill, Padding := margin{Left := Border, Top := Border, Right := Border, Bottom := Border}})
    Layers.AddWidget(overlay_slot{Widget := Column, HorizontalAlignment := horizontal_alignment.Fill, VerticalAlignment := vertical_alignment.Top, Padding := margin{Left := Border + Pad, Top := Border + Pad, Right := Border + Pad, Bottom := Border + Pad}})
    Layers

# A compact card for one thing in a list (a collection entry): square picture on the left; name, badge, the line under the name (Subtitle) and the
#   description on the right. WidthPx x HeightPx, framed in the card's AccentColor
MakeEntryCardPanel<public>(Card:widget_card, WidthPx:float, HeightPx:float):widget =
    Border := ThemeMap3DPanelBorderPx()
    Pad := 22.0
    ImagePx := HeightPx - Pad * 2.0 - Border * 2.0
    SideWidth := WidthPx - ImagePx - Pad * 3.0 - Border * 2.0
    Frame := color_block{DefaultColor := Card.AccentColor, DefaultOpacity := ToOpacity(1.0), DefaultDesiredSize := vector2{X := WidthPx, Y := HeightPx}}
    Back := color_block{DefaultColor := ThemeInk(), DefaultOpacity := ToOpacity(ThemeMap3DPanelOpacity())}
    Side := stack_box{Orientation := orientation.Vertical}
    Head := stack_box{Orientation := orientation.Horizontal}
    Head.AddWidget(stack_box_slot{Widget := MakeStyledText(StringToMessage(Card.Title), widget_text_style{Color := ThemeWhite(), Size := 36.0, Justification := text_justification.Left}), VerticalAlignment := vertical_alignment.Center})
    if (Card.Badge <> ""):
        Head.AddWidget(stack_box_slot{Widget := MakeStageBadge(Card), VerticalAlignment := vertical_alignment.Center, Padding := margin{Left := 16.0}})
    Side.AddWidget(stack_box_slot{Widget := Head, HorizontalAlignment := horizontal_alignment.Left})
    if (Card.Subtitle <> ""):
        Record := ThemeStageRecordText()
        Side.AddWidget(stack_box_slot{Widget := MakeWrappedText(Card.Subtitle, widget_text_style{Color := Record.Color, Size := Record.Size, Justification := text_justification.Left}, SideWidth), HorizontalAlignment := horizontal_alignment.Left, Padding := margin{Top := 10.0}})
    if (Card.Description <> ""):
        Side.AddWidget(stack_box_slot{Widget := MakeWrappedText(Card.Description, ThemeStageDescriptionText(), SideWidth), HorizontalAlignment := horizontal_alignment.Left, Padding := margin{Top := 10.0}})
    Line := stack_box{Orientation := orientation.Horizontal}
    Line.AddWidget(stack_box_slot{Widget := MakeStageImage(Card, ImagePx, ImagePx), VerticalAlignment := vertical_alignment.Center})
    Line.AddWidget(stack_box_slot{Widget := Side, VerticalAlignment := vertical_alignment.Center, Padding := margin{Left := Pad}})
    Layers := overlay{}
    Layers.AddWidget(overlay_slot{Widget := Frame, HorizontalAlignment := horizontal_alignment.Fill, VerticalAlignment := vertical_alignment.Fill})
    Layers.AddWidget(overlay_slot{Widget := Back, HorizontalAlignment := horizontal_alignment.Fill, VerticalAlignment := vertical_alignment.Fill, Padding := margin{Left := Border, Top := Border, Right := Border, Bottom := Border}})
    Layers.AddWidget(overlay_slot{Widget := Line, HorizontalAlignment := horizontal_alignment.Left, VerticalAlignment := vertical_alignment.Center, Padding := margin{Left := Border + Pad, Right := Border + Pad}})
    Layers

# Image (an AccentColor panel if there is none)
MakeStageImage<internal>(Card:widget_card, WidthPx:float, HeightPx:float):widget =
    Size := vector2{X := WidthPx, Y := HeightPx}
    if (Image := Card.Image?):
        texture_block{DefaultImage := Image, DefaultDesiredSize := Size}
    else:
        color_block{DefaultColor := Card.AccentColor, DefaultDesiredSize := Size}

# Difficulty badge (background is AccentColor)
MakeStageBadge<internal>(Card:widget_card):widget =
    Back := color_block{DefaultColor := Card.AccentColor, DefaultOpacity := ToOpacity(0.95)}
    Badge := overlay{}
    Badge.AddWidget(overlay_slot{Widget := Back, HorizontalAlignment := horizontal_alignment.Fill, VerticalAlignment := vertical_alignment.Fill})
    Badge.AddWidget(overlay_slot{Widget := MakeStyledText(StringToMessage(Card.Badge), ThemeStageBadgeText()), HorizontalAlignment := horizontal_alignment.Center, VerticalAlignment := vertical_alignment.Center, Padding := margin{Left := 10.0, Top := 3.0, Right := 10.0, Bottom := 3.0}})
    Badge
