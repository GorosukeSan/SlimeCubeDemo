using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { /Verse.org/Input }
using { /Verse.org/Input/UI }
using { /Fortnite.com/Input/Character }
using { /UnrealEngine.com/Temporary/UI }
using { Library.PlayerSystem }
using { Library.SceneGraphSystem }
using { Library.InputSystem }
using { Library.WidgetSystem }
using { Library.WidgetSystem.CardKit }
using { Library.WidgetSystem.PointerKit }
using { Library.WidgetSystem.MarkerKit }
using { Library.CharacterSystem.CameraExperimentalKit }
using { Library.CharacterSystem.SurfaceKit }
using { CoreSystem }
using { UiSystem }
using { CourseSystem }

# What it does: the 3D map (experimental). Opened with the "3D Map" button of map select; switches the player's view to a camera looking over the model made for the 3D map (map_diorama_component; tag map_diorama_tag)
#   For each pedestal of the model (map_diorama_node_component), a black callout is overlaid PinLiftCm above the pedestal top ("?" not cleared yet, "✓" cleared, a gray "?" for stages not selectable yet). They are repositioned every frame as the camera moves
#   With no model, it looks over the real stages (the map roots) (callouts go ThemeMap3DPinLiftCm above the boxes of the stage blocks). A map with no pedestal in the model gets no callout
#   Picking a callout shows a large detail panel in the center of the screen (image, name, difficulty, record, description) with "Back" and "Play". "Back" closes the panel; "Play" picks the map just like the map select list (closes once the game root has covered the screen and moved to the stage)
#   "List" at the bottom right closes the 3D map, restores the camera and shows the map select list
# Controls:
#   - Triggers the action of the callout / button near the point pressed with the Virtual Pointer (PointerSelect of TouchMapping) (widget_view.PerformAction; the same path as a real click). This screen is Mode = Hud (game input is not blocked, so PointerSelect and WeaponSecondary arrive)
#   - Dragging with the Virtual Pointer while holding WeaponSecondary (right click / gamepad LT) orbits the camera around its center (horizontal = yaw, vertical = pitch; pitch stays within the theme's range).
#     The scenery follows the drag (drag right -> the scenery turns right). A drag does not pick the pressed point
#   - Action names: callouts pin_<MapId>, panel play / back, bottom right list. While the panel is shown, only the panel buttons and list are accepted (RunChoices)
#   - A pointer fed from code (widget_view.SimulatePointer) presses at the down point. Rotating the camera is RotateMapViewFor
#   - Input mappings: only while this screen is shown, the player is lent TouchMapping ("touch") and RangedWeaponMapping ("ranged_weapon") through InputSystem's LeaseInputMapping, returned when it closes (however it closes). Leasing and returning happen in RunSession (outside the race)
# Camera: the Library's player_orbit_camera (CameraExperimentalKit of CharacterSystem). With a model, the direction is the model's ViewYawDegrees / ViewPitchDegrees, the center is the middle of the box around the pedestals and callouts, and the distance is ViewDistanceCm (0 fits everything)
# Callout positions: widget_screen_projection of WidgetSystem's PointerKit. If the theme's ThemeMap3DMeasuredProjection is true, derived back from the player's current camera (independent of field of view and aspect ratio; lags slightly while rotating);
#   if false or it cannot be derived, computed from the 3D map camera position, direction and field of view (assuming 16:9)
# Placement: Lobby_Map3D, a child of the lobby entity (Lobby) (two player_widget_components cannot share an entity, so it goes on a child). To press it from MCP, add mcp_widget_control_component (ScreenId = map3d) to the same child. Map select finds this component as a map_view_extension and shows the "3D Map" button
#   The model is a separate top-level entity (Map3D; prefab PF_Map3D; built by the prefab setup)
# When: from the "3D Map" button of map select (OpenMapViewFor). Closed by "List", "Play" (after moving to the stage), the end of the round, or MCP close
# Requires / notes: uses the @experimental camera API, so the island cannot be published (remove this whole folder to go back to a list-only map select)
# ⚠ Unverified: whether the Virtual Pointer dot appears and PointerSelect arrives on a Mode = Hud screen. Whether WeaponSecondary arrives while TouchMapping is leased.
#   How it looks when the camera moves every frame. Whether the font has the ✓ glyph (if not, change the theme's ThemeMap3DPinClearedText)
map_overview_component<public> := class<final_super>(player_widget_component, map_view_extension):

    Mode<override>:player_widget_mode = player_widget_mode.Hud
    Audience<override>:player_widget_audience = player_widget_audience.Chosen
    ZOrder<override>:int = 1000

    # The 3D map shown per player
    var<private> Sessions:[agent]map_view_session = map{}

    OpenMapViewFor<override>(Agent:agent):void =
        ShowFor(Agent)

    IsMapViewShownFor<override>(Agent:agent)<decides><transacts>:void =
        IsShownFor[Agent]

    RotateMapViewFor<override>(Agent:agent, DeltaYawDegrees:float, DeltaPitchDegrees:float):logic =
        if (Session := Sessions[Agent], Session.View.IsShown[]):
            Session.Camera.RotateBy(DeltaYawDegrees, DeltaPitchDegrees)
            true
        else:
            false

    GetMapViewInfoFor<override>(Agent:agent)<decides><transacts>:map_view_info =
        Session := Sessions[Agent]
        Session.View.IsShown[]
        Session.GetInfo()

    CreateWidget<override>(View:widget_view):widget =
        Root := canvas{}
        # Map select is on the parent entity (the lobby root). The same entity also works
        MaybeMapSelect:?map_select_component = if (Here := Entity.GetComponent[map_select_component]) then option{Here} else if (Parent := Entity.GetParent[], Above := Parent.GetComponent[map_select_component]) then option{Above} else false
        if (MapSelect := MaybeMapSelect?):
            Session := MakeSession(View, Root, MapSelect)
            if (set Sessions[View.Player] = Session) {}
            spawn{RunSession(Session)}
        else:
            Print("[map_overview_component] No map_select_component on the same entity or the parent entity")
        Root

    # Builds one player's screen (heading, hint, callouts, List button) and camera. The camera is not attached yet (RunSession attaches it)
    MakeSession<private>(View:widget_view, Root:canvas, MapSelect:map_select_component):map_view_session =
        Player := View.Player
        Root.AddWidget(MakeScreenSlot(MakePanel(MakeStyledText(StringToMessage(ThemeMap3DTitleText), ThemeHeadingText()), ThemePanelColor(), ThemePanelOpacity(), 16.0), 0.5, 0.07))
        Root.AddWidget(MakeScreenSlot(MakePanel(MakeStyledText(StringToMessage(ThemeMap3DHintText), ThemeHintText()), ThemePanelColor(), ThemePanelOpacity(), 16.0), 0.45, ThemeCornerButtonY()))
        MaybeDiorama:?map_diorama_component = if (Found := FindDiorama[]) then option{Found} else false
        # Callout tips (world) and the range to fit in the camera (low corner, high corner). Pedestals if there is a model, otherwise the real stages
        Spots := for (Map : MapSelect.GetMaps(), Spot := FindPinSpot[MaybeDiorama, Map]) { (Map, Spot) }
        if (MaybeDiorama?, Spots.Length < MapSelect.GetMaps().Length):
            Print("[map_overview_component] Some maps have no pedestal in the model (map_diorama_tag), so they get no callout. Rebuild the 3D map model with the prefab setup")
        Pins := for (Entry : Spots):
            MakePin(Root, MapSelect, Player, Entry(0), Entry(1))
        ListButton := MakeFlatButton(ThemeMap3DListButtonText, ThemeCornerButtonWidthPx(), ThemeCornerButtonHeightPx())
        Root.AddWidget(MakeScreenSlot(ListButton.Button, ThemeCornerButtonX(), ThemeCornerButtonY()))
        Camera := MakePlayerOrbitCamera(Player, ?FieldOfViewDegrees := ThemeMap3DFovDegrees(), ?Priority := ThemeMap3DCameraPriority(), ?MinPitchDegrees := ThemeMap3DMinPitchDegrees(), ?MaxPitchDegrees := ThemeMap3DMaxPitchDegrees())
        FrameCamera(Camera, Pins, MaybeDiorama)
        UsesDiorama := logic{MaybeDiorama?}
        map_view_session{View := View, Root := Root, MapSelect := MapSelect, Pins := Pins, Camera := Camera, ListButton := ListButton, UsesDiorama := UsesDiorama}

    # The 3D map model (the map_diorama_component of the map_diorama_tag entity). Fails if there is none
    FindDiorama<private>()<decides><transacts>:map_diorama_component =
        Found := for (Tagged : Entity.FindWorldTagged(map_diorama_tag), Diorama := Tagged.GetComponent[map_diorama_component]) { Diorama }
        Found[0]

    # Callout tip of Map and the range to fit in the camera. With a model, its pedestal (fails if there is no pedestal); with no model, the real stage
    FindPinSpot<private>(MaybeDiorama:?map_diorama_component, Map:course_map_component)<decides><transacts>:map_view_spot =
        Spot:?map_view_spot = if (Diorama := MaybeDiorama?) then (if (Found := DioramaSpot[Diorama, Map]) then option{Found} else false) else option{StageSpot(Map)}
        Spot?

    # Callout of Map (not shown yet; RunMarkers places it every frame)
    MakePin<private>(Root:canvas, MapSelect:map_select_component, Player:player, Map:course_map_component, Spot:map_view_spot):map_view_pin =
        Card := MapSelect.MakeMapCard(Player, Map)
        Locked := logic{not Card.Enabled?}
        Cleared := logic{MapSelect.IsCleared[Player, Map]}
        Text := if (Locked?) then ThemeMap3DPinLockedText else if (Cleared?) then ThemeMap3DPinClearedText else ThemeMap3DPinUnknownText
        Style := if (Locked?) then ThemeMap3DLockedPinStyle() else ThemeMap3DPinStyle()
        Bubble := MakeSpeechBubble(MakeStyledText(StringToMessage(Text), ThemeMap3DPinText()), Style)
        Marker := MakeScreenMarker(Root, Bubble.Button, ?ZOrder := 10)
        map_view_pin{Map := Map, Card := Card, Bubble := Bubble, Marker := Marker, Spot := Spot, Cleared := Cleared, Locked := Locked}

    # Attaches the camera and runs the callouts, pointer and buttons until closed. On close, detaches the camera and returns the input mappings. If closed by anything other than "List" / "Play" (such as MCP close), reopens the list while the player is still in the lobby
    RunSession<private>(Session:map_view_session)<suspends>:void =
        Player := Session.View.Player
        # Lease TouchMapping and RangedWeaponMapping only while this screen is shown
        #   They are returned by the defer when leaving the block below (the race ends and the block exits normally). A defer inside a losing race branch
        #   did not run when the branch was canceled (seen in game on v43.00: TouchMapping was not returned and the camera could not be rotated in the stage), so nothing is leased inside a branch
        TouchLease := Player.LeaseInputMapping(TouchMappingLeaseKey, TouchMapping)
        WeaponLease := Player.LeaseInputMapping(RangedWeaponMappingLeaseKey, RangedWeaponMapping)
        block:
            defer:
                if (Lease := TouchLease?):
                    Lease.Release()
                if (Lease := WeaponLease?):
                    Lease.Release()
                Session.Camera.Detach()
                ForgetSession(Player, Session)
            race:
                Session.View.HiddenEvent.Await()
                block:
                    Attached := Session.Camera.Attach(Entity)
                    if (Attached?):
                        set Session.Attached = true
                    else:
                        Print("[map_overview_component] Could not attach the 3D map camera (the view is unchanged)")
                    Sleep(Inf)
                RunMarkers(Session)
                RunPointer(Session)
                RunChoices(Session)
        if (not Session.Leaving?):
            MapSelect := Session.MapSelect
            Sleep(MapSelect.ReopenSeconds)
            if (Player.HasPlayerTag[core_in_lobby_tag], not IsShownFor[Player], not MapSelect.IsShownFor[Player], not MapSelect.IsOtherMenuShownFor[Player]):
                MapSelect.OpenFor(Player)

    # Removes Session from the per-player table if it is the current one (so a quick reopen does not remove the new one)
    ForgetSession<private>(Player:player, Session:map_view_session):void =
        if (Current := Sessions[Player], Current = Session):
            set Sessions = Sessions.RemoveKey(Player)

    # Every frame, places the callouts above the pedestals (stages) as seen from the current camera
    RunMarkers<private>(Session:map_view_session)<suspends>:void =
        loop:
            Projection := Session.GetDrawProjection()
            for (Pin : Session.Pins):
                Pin.Marker.FollowWorld(Projection, Pin.Spot.Anchor)
            Sleep(0.0)

    # Pointer: the one fed from code (widget_view.SimulatePointer) and the Virtual Pointer. Triggers the action of the button at the pressed point with PerformAction. Dragging while holding WeaponSecondary rotates the camera
    RunPointer<private>(Session:map_view_session)<suspends>:void =
        View := Session.View
        race:
            loop:
                Fed := View.SimulatedPointerEvent.Await()
                if (Fed(2)?):
                    Session.PressAt(Fed(0), Fed(1))
            RunVirtualPointer(Session)

    # Receives Virtual Pointer presses and WeaponSecondary drags (the mappings are leased by RunSession)
    RunVirtualPointer<private>(Session:map_view_session)<suspends>:void =
        Player := Session.View.Player
        if (PlayerInput := GetPlayerInput[Player]):
            Secondary := PlayerInput.GetInputEvents(WeaponSecondary)
            Pointer := PlayerInput.GetInputEvents(PointerSelect)
            var Held:logic = false
            race:
                loop:
                    Secondary.BeginDetectEvent.Await()
                    set Held = true
                loop:
                    Secondary.EndDetectEvent.Await()
                    set Held = false
                loop:
                    Began := Pointer.BeginDetectEvent.Await()
                    var PreviousPoint:?tuple(float, float) = Session.ToScreenRatio(Began(1))
                    # If WeaponSecondary is not held, press at the pressed point (moving while held does not press again)
                    if (not Held?, Point := PreviousPoint?):
                        Session.PressAt(Point(0), Point(1))
                    race:
                        Pointer.EndDetectEvent.Await()
                        loop:
                            Ongoing := Pointer.DetectionOngoingEvent.Await()
                            Now := Session.ToScreenRatio(Ongoing(1))
                            if (Held?, Current := Now?, Previous := PreviousPoint?):
                                Session.DragBy(Current(0) - Previous(0), Current(1) - Previous(1))
                            set PreviousPoint = Now
        else:
            Sleep(Inf)

    # Waits for actions: open / close the panel, go back to the list, pick
    #   Action names: bottom right button list, callouts pin_<MapId>, panel buttons play / back (the panel buttons are bound by OpenPanel and unbound by ClosePanel)
    RunChoices<private>(Session:map_view_session)<suspends>:void =
        View := Session.View
        Player := View.Player
        View.BindAction(MapViewListAction, Session.ListButton.Button, ?Label := ThemeMap3DListButtonText)
        spawn{Session.ListButton.TrackHighlight(View)}
        for (Pin : Session.Pins):
            View.BindAction(PinButtonId(Pin), Pin.Bubble.Button, ?Label := Pin.Card.Title)
        loop:
            Next := View.AwaitAction()
            if (Action := Next?):
                if (Action.Id = MapViewListAction):
                    set Session.Leaving = true
                    View.Close()
                    Session.MapSelect.OpenFor(Player)
                    break
                else if (Found := Session.Panel?):
                    # While the panel is shown, only the panel buttons are accepted (pressing a callout behind it does nothing)
                    if (Action.Id = MapViewBackAction):
                        Session.ClosePanel()
                    else if (Action.Id = MapViewPlayAction, Pin := Session.Pins[Found.PinIndex], Pin.Card.Enabled?):
                        Found.PlayButton.Button.SetEnabled(false)
                        set Session.Leaving = true
                        Sent := Session.MapSelect.ChooseMap(Player, Pin.Map)
                        if (Sent?):
                            # Close once the game flow has covered the screen and moved to the stage (the camera and input mappings are restored there too)
                            Session.MapSelect.AwaitLeftLobby(Player)
                            View.Close()
                            break
                        set Session.Leaving = false
                        Found.PlayButton.Button.SetEnabled(true)
                else:
                    Picked := for (Index -> Pin : Session.Pins, PinButtonId(Pin) = Action.Id) { Index }
                    if (Index := Picked[0]):
                        Session.OpenPanel(Index)
            else:
                # Closed
                break

    # Sets the camera direction and distance (Camera.SetOrbit). With a model, the model's direction and distance; otherwise from the lobby side, at a right angle to the direction the stages line up
    FrameCamera<private>(Camera:player_orbit_camera, Pins:[]map_view_pin, MaybeDiorama:?map_diorama_component):void =
        Lobby := Entity.GetGlobalTransform().Translation
        Origin := if (Diorama := MaybeDiorama?) then Diorama.Entity.GetGlobalTranslation() else Lobby
        var Low:vector3 = Origin
        var High:vector3 = Origin
        if (FirstPin := Pins[0]):
            set Low = FirstPin.Spot.Low
            set High = FirstPin.Spot.High
        for (Pin : Pins):
            set Low = LowerCorner(LowerCorner(Low, Pin.Spot.Low), Pin.Spot.Anchor)
            set High = UpperCorner(UpperCorner(High, Pin.Spot.High), Pin.Spot.Anchor)
        Pivot := (Low + High) * 0.5
        Corners := for (Pin : Pins, Corner : BoxCorners(Pin.Spot.Low, Pin.Spot.High)) { Corner }
        Anchors := for (Pin : Pins) { Pin.Spot.Anchor }
        if (Diorama := MaybeDiorama?):
            Camera.SetOrbit(Pivot, Diorama.GetViewYawDegrees(), Diorama.ViewPitchDegrees, 1000.0)
            ViewDistance := if (Diorama.ViewDistanceCm > 0.0) then Diorama.ViewDistanceCm else Camera.FitDistanceCm(Corners + Anchors, ?MarginRatio := ThemeMap3DFitMargin())
            Camera.SetDistance(ViewDistance)
        else:
            Toward := Lobby - Pivot
            # Look from the lobby side at a right angle to the direction the stages line up (the wider axis) (Yaw is counterclockwise seen from above; 90 faces Left)
            SpreadsForward := logic{High.Forward - Low.Forward >= High.Left - Low.Left}
            BaseYaw := if (SpreadsForward?) then (if (Toward.Left > 0.0) then -90.0 else 90.0) else (if (Toward.Forward > 0.0) then 180.0 else 0.0)
            Camera.SetOrbit(Pivot, BaseYaw + ThemeMap3DYawOffsetDegrees(), ThemeMap3DStartPitchDegrees(), 1000.0)
            Camera.SetDistance(Camera.FitDistanceCm(Corners + Anchors, ?MarginRatio := ThemeMap3DFitMargin()))

# One player's 3D map (made each time map_overview_component shows it)
map_view_session<internal> := class<unique><internal>:
    View<internal>:widget_view
    Root<internal>:canvas
    MapSelect<internal>:map_select_component
    Pins<internal>:[]map_view_pin
    Camera<internal>:player_orbit_camera
    ListButton<internal>:map_select_flat_button
    # Whether the view looks over the model (map_diorama_tag) (false = the real stages)
    UsesDiorama<internal>:logic
    # The detail panel being shown
    var Panel:?map_view_panel = false
    # Closing by "List" / "Play" (the list is not reopened after closing)
    var Leaving:logic = false
    # The camera was attached to the player's director
    var Attached:logic = false

    # Projection made from the 3D map camera position, direction and field of view (up to date even right after the camera moves)
    GetCameraProjection<internal>()<transacts>:widget_screen_projection =
        MakeScreenProjectionInView(Camera.GetTransform(), Camera.FieldOfViewDegrees)

    # Projection used to draw the callouts: derived back from the player's current camera if the theme's ThemeMap3DMeasuredProjection is true and the camera is attached. Otherwise (also when it cannot be derived) GetCameraProjection
    GetDrawProjection<internal>()<transacts>:widget_screen_projection =
        if (UsesMeasured[], Measured := View.Player.GetScreenProjection[]) then Measured else GetCameraProjection()

    # Succeeds if drawing uses the derived projection
    UsesMeasured<internal>()<decides><transacts>:void =
        ThemeMap3DMeasuredProjection()?
        Attached?

    # Converts Virtual Pointer viewport coordinates to a screen ratio (from the ray of the player's current camera; if that fails, reprojected with the 3D map camera). false if it cannot be converted
    ToScreenRatio<internal>(ViewportPosition:vector3)<transacts>:?tuple(float, float) =
        if (Point := View.Player.ViewportToScreenRatio[ViewportPosition]):
            option{(Point.X, Point.Y)}
        else if (Point := GetCameraProjection().ProjectDirectionToScreenRatio[View.Player.DeprojectViewportToWorld(ViewportPosition).Direction]):
            option{(Point.X, Point.Y)}
        else:
            false

    # Rotates the camera by the dragged amount (screen ratio). Dragging right turns the scenery right (the camera turns left); dragging down looks down from higher up
    DragBy<internal>(DX:float, DY:float):void =
        Camera.RotateBy(-DX * ThemeMap3DDragYawDegrees(), -DY * ThemeMap3DDragPitchDegrees())

    # Triggers the action of the button hit at screen ratio point (X, Y) (PerformAction; the same path as a real press)
    PressAt<internal>(X:float, Y:float):void =
        Id := HitTest(X, Y)
        if (Id <> ""):
            View.PerformAction(Id)

    # Id of the button hit at screen ratio point (X, Y): bottom right list; play / back if the panel is shown; otherwise the nearest callout (pin_<MapId>). Empty if nothing
    HitTest<internal>(X:float, Y:float)<transacts>:string =
        if (CornerRect().LocalOf[X, Y]):
            return "list"
        if (Panel?):
            if (PanelButtonRect(1).LocalOf[X, Y]):
                return "play"
            if (PanelButtonRect(0).LocalOf[X, Y]):
                return "back"
            return ""
        Radius := ThemeMap3DPinPickRadiusPx()
        var Best:string = ""
        var BestDistance:float = Radius + 1.0
        for:
            Pin : Pins
            Away := Pin.Marker.DistancePxTo[X, Y, Radius, ?OffsetYPx := -(Pin.Bubble.GetTailHeightPx() + Pin.Bubble.BodyHeightPx * 0.5)]
            Away < BestDistance
        do:
            set Best = PinButtonId(Pin)
            set BestDistance = Away
        Best

    # Shows the detail panel of Pins[PinIndex] (closes any panel already shown)
    OpenPanel<internal>(PinIndex:int):void =
        ClosePanel()
        if (Pin := Pins[PinIndex]):
            Rect := PanelRect()
            Content := MakeStageOverviewPanel(Pin.Card)
            Root.AddWidget(MakeRatioRectSlot(Content, Rect.MinX, Rect.MinY, Rect.MaxX, Rect.MaxY, ?ZOrder := 100))
            ButtonW := ThemeMap3DPanelButtonWidthPx()
            ButtonH := ThemeMap3DPanelButtonHeightPx()
            # Made, bound (back / play) and followed for the highlight the same way as the menu's other flat buttons
            Buttons := map_select_page_builder{View := View}
            BackButton := Buttons.MakeButton(MapViewBackAction, ThemeBackText, ButtonW, ButtonH, false)
            PlayButton := Buttons.MakeButton(MapViewPlayAction, ThemePlayText, ButtonW, ButtonH, false)
            if (not Pin.Card.Enabled?):
                PlayButton.Button.SetEnabled(false)
            BackRect := PanelButtonRect(0)
            PlayRect := PanelButtonRect(1)
            Root.AddWidget(MakeRatioRectSlot(BackButton.Button, BackRect.MinX, BackRect.MinY, BackRect.MaxX, BackRect.MaxY, ?ZOrder := 101))
            Root.AddWidget(MakeRatioRectSlot(PlayButton.Button, PlayRect.MinX, PlayRect.MinY, PlayRect.MaxX, PlayRect.MaxY, ?ZOrder := 101))
            Buttons.StartHighlights()
            Pin.Bubble.SetHighlighted(true)
            set Panel = option{map_view_panel{PinIndex := PinIndex, Content := Content, BackButton := BackButton, PlayButton := PlayButton}}

    # Closes the detail panel. Does nothing if none is shown
    ClosePanel<internal>():void =
        if (Found := Panel?):
            View.UnbindAction(MapViewBackAction)
            View.UnbindAction(MapViewPlayAction)
            Root.RemoveWidget(Found.Content)
            Root.RemoveWidget(Found.BackButton.Button)
            Root.RemoveWidget(Found.PlayButton.Button)
            if (Pin := Pins[Found.PinIndex]):
                Pin.Bubble.SetHighlighted(false)
            set Panel = false

    # Current state for MCP / tests. X / Y are positions computed from the current camera (even right after rotating); DrawnX / DrawnY are the positions currently drawn
    GetInfo<internal>()<transacts>:map_view_info =
        Projection := GetCameraProjection()
        PinInfos := for (Pin : Pins):
            Drawn := Pin.Marker.GetPoint()
            Point := if (Ratio := Projection.ProjectToScreenRatio[Pin.Spot.Anchor]) then (Ratio.X, Ratio.Y) else (-1.0, -1.0)
            map_view_pin_info:
                MapId := Pin.Map.MapId
                X := Point(0)
                Y := Point(1)
                DrawnX := Drawn(0)
                DrawnY := Drawn(1)
                Shown := logic{Pin.Marker.IsShown[]}
                Cleared := Pin.Cleared
                Locked := Pin.Locked
        PanelMapId := if (Found := Panel?, Pin := Pins[Found.PinIndex]) then Pin.Map.MapId else ""
        Measured := logic{UsesMeasured[]}
        map_view_info{YawDegrees := Camera.GetYawDegrees(), PitchDegrees := Camera.GetPitchDegrees(), DistanceCm := Camera.GetDistanceCm(), PanelMapId := PanelMapId, Measured := Measured, Diorama := UsesDiorama, Pins := PinInfos}

# Callout tip (world) and the range to fit in the camera (low and high corners of a world-axis box)
map_view_spot<internal> := struct:
    Anchor:vector3 = vector3{}
    Low:vector3 = vector3{}
    High:vector3 = vector3{}

# One callout of the 3D map (one stage)
map_view_pin<internal> := class<internal>:
    Map<internal>:course_map_component
    # Contents shown to the player (MakeMapCard of map select)
    Card<internal>:widget_card
    Bubble<internal>:widget_bubble_button
    Marker<internal>:widget_screen_marker
    Spot<internal>:map_view_spot
    Cleared<internal>:logic
    Locked<internal>:logic

# The center detail panel of the 3D map
map_view_panel<internal> := class<internal>:
    PinIndex<internal>:int
    Content<internal>:widget
    BackButton<internal>:map_select_flat_button
    PlayButton<internal>:map_select_flat_button

# Action name of a callout
PinButtonId<internal>(Pin:map_view_pin)<transacts>:string =
    "pin_{Pin.Map.MapId}"

# 3D map action names (callouts use PinButtonId: pin_<MapId>)
MapViewListAction<internal>:string = "list"
MapViewPlayAction<internal>:string = "play"
MapViewBackAction<internal>:string = "back"

# Range of the bottom right button (List) (screen ratio; based on 1080p, 16:9)
CornerRect<internal>()<transacts>:widget_screen_rect =
    HalfW := ThemeCornerButtonWidthPx() * 0.5 / 1920.0
    HalfH := ThemeCornerButtonHeightPx() * 0.5 / 1080.0
    widget_screen_rect{MinX := ThemeCornerButtonX() - HalfW, MinY := ThemeCornerButtonY() - HalfH, MaxX := ThemeCornerButtonX() + HalfW, MaxY := ThemeCornerButtonY() + HalfH}

# Range of the center detail panel (screen ratio)
PanelRect<internal>()<transacts>:widget_screen_rect =
    HalfW := ThemeMap3DPanelWidthPx() * 0.5 / 1920.0
    HalfH := ThemeMap3DPanelHeightPx() * 0.5 / 1080.0
    widget_screen_rect{MinX := 0.5 - HalfW, MinY := 0.5 - HalfH, MaxX := 0.5 + HalfW, MaxY := 0.5 + HalfH}

# Range of a panel button (Index 0 = Back (left), 1 = Play (right); ThemeMap3DPanelButtonLiftPx above the bottom edge of the panel)
PanelButtonRect<internal>(Index:int)<transacts>:widget_screen_rect =
    ButtonW := ThemeMap3DPanelButtonWidthPx()
    ButtonH := ThemeMap3DPanelButtonHeightPx()
    Side := if (Index = 0) then -1.0 else 1.0
    CenterX := 960.0 + Side * (ThemeMap3DPanelButtonGapPx() * 0.5 + ButtonW * 0.5)
    BottomY := 540.0 + ThemeMap3DPanelHeightPx() * 0.5 - ThemeMap3DPanelButtonLiftPx()
    widget_screen_rect{MinX := (CenterX - ButtonW * 0.5) / 1920.0, MinY := (BottomY - ButtonH) / 1080.0, MaxX := (CenterX + ButtonW * 0.5) / 1920.0, MaxY := BottomY / 1080.0}

# Box around the blocks of Map (the character_surface_component boxes of core_block_tag entities) (world axes; low corner, high corner). Around the start if there are no blocks
StageBox<internal>(Map:course_map_component)<transacts>:tuple(vector3, vector3) =
    Spawn := Map.GetSpawnPosition()
    var Low:vector3 = Spawn
    var High:vector3 = Spawn
    var HasBox:logic = false
    for (Tagged : Map.Entity.FindDescendantEntitiesWithTag(core_block_tag), Surface := Tagged.GetComponent[character_surface_component]):
        Box := Surface.GetBox()
        if (HasBox?):
            set Low = LowerCorner(Low, Box.MinCm)
            set High = UpperCorner(High, Box.MaxCm)
        else:
            set Low = Box.MinCm
            set High = Box.MaxCm
            set HasBox = true
    if (not HasBox?):
        set Low = Spawn - vector3{Forward := 500.0, Left := 500.0, Up := 0.0}
        set High = Spawn + vector3{Forward := 500.0, Left := 500.0, Up := 500.0}
    (Low, High)

# Callout tip for a pedestal of the model (PinLiftCm above the pedestal top) and its range. Fails if Map has no pedestal
DioramaSpot<internal>(Diorama:map_diorama_component, Map:course_map_component)<decides><transacts>:map_view_spot =
    Node := Diorama.FindNode[Map.MapId]
    Top := Node.GetTopPosition()
    Half := vector3{Forward := 150.0, Left := 150.0, Up := 0.0}
    map_view_spot{Anchor := Top + vector3{Up := Diorama.PinLiftCm}, Low := Node.Entity.GetGlobalTranslation() - Half, High := Top + Half}

# Callout tip for a real stage (ThemeMap3DPinLiftCm above the block boxes) and its range
StageSpot<internal>(Map:course_map_component)<transacts>:map_view_spot =
    Box := StageBox(Map)
    Low := Box(0)
    High := Box(1)
    map_view_spot{Anchor := vector3{Forward := (Low.Forward + High.Forward) * 0.5, Left := (Low.Left + High.Left) * 0.5, Up := High.Up + ThemeMap3DPinLiftCm()}, Low := Low, High := High}

# The 8 corners of a box
BoxCorners<internal>(Low:vector3, High:vector3)<computes>:[]vector3 =
    array:
        vector3{Forward := Low.Forward, Left := Low.Left, Up := Low.Up}
        vector3{Forward := High.Forward, Left := Low.Left, Up := Low.Up}
        vector3{Forward := Low.Forward, Left := High.Left, Up := Low.Up}
        vector3{Forward := High.Forward, Left := High.Left, Up := Low.Up}
        vector3{Forward := Low.Forward, Left := Low.Left, Up := High.Up}
        vector3{Forward := High.Forward, Left := Low.Left, Up := High.Up}
        vector3{Forward := Low.Forward, Left := High.Left, Up := High.Up}
        vector3{Forward := High.Forward, Left := High.Left, Up := High.Up}

# Per-axis smaller / larger values
LowerCorner<internal>(A:vector3, B:vector3)<computes>:vector3 =
    vector3{Forward := Min(A.Forward, B.Forward), Left := Min(A.Left, B.Left), Up := Min(A.Up, B.Up)}
UpperCorner<internal>(A:vector3, B:vector3)<computes>:vector3 =
    vector3{Forward := Max(A.Forward, B.Forward), Left := Max(A.Left, B.Left), Up := Max(A.Up, B.Up)}
