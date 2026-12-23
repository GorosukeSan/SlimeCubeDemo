using { /Verse.org/Colors }
using { /UnrealEngine.com/Temporary/UI }
using { Library.WidgetSystem }
using { Library.WidgetSystem.MarkerKit }
using { Library.PickupSystem.HudKit }
using { UiSystem }

# Timer shown during a run
ThemeTimerText<public>()<transacts>:widget_text_style = widget_text_style{Color := ThemeWhite(), Size := 40.0}

# ---- Pickup effect HUD (HudKit of the Library's PickupSystem; flow_runner_component creates it on the body) ----
# The pickup toast (above the slots; line 1 "Got (name)!", line 2 the description) and the slots of ongoing effects (squares in a row at the bottom center)
#   Each effect's name, description, color and image live in the card_info_component on the effect prefab's root (not here)
ThemePickupHudStyle<public>()<transacts>:pickup_effect_hud_style =
    pickup_effect_hud_style:
        # Toast (above the slots, centered). The name uses the effect's AccentColor, the rest is white
        ToastXRatio := 0.5
        ToastYRatio := 0.72
        ToastFormat := "Got \{0\}!"
        ToastTitleSize := 46.0
        ToastTitleColor := ThemeWhite()
        ToastDescriptionColor := ThemeWhite()
        ToastDescriptionSize := 26.0
        ToastDescriptionWrapPx := 900.0
        ToastLineGapPx := 4.0
        # No backing panel (the text shadow keeps it readable)
        ToastBackColor := ThemeInk()
        ToastBackOpacity := 0.0
        ToastInSeconds := 0.2
        ToastHoldSeconds := 1.1
        ToastOutSeconds := 0.3
        ToastStartScale := 0.6
        ToastOvershoot := 1.7
        ToastOutSlidePx := 24.0
        # Text shadow
        TextShadowColor := ThemeInk()
        TextShadowOpacity := 0.8
        TextShadowOffsetPx := 2.0
        # Slots of ongoing effects (bottom center)
        SlotXRatio := 0.5
        SlotYRatio := 0.88
        SlotSizePx := 84.0
        SlotGapPx := 12.0
        SlotBorderPx := 3.0
        SlotFlashColor := ThemeWhite()
        SlotBackColor := color{R := 0.0, G := 0.0, B := 0.0}
        SlotBackOpacity := 0.55
        SlotIconScale := 0.72
        # The image stays white (its own colors). When on, it is tinted with the effect's AccentColor
        SlotIconTintAccent := false
        SlotLetterColor := ThemeWhite()
        SlotLetterSize := 36.0
        StackPrefix := "×"
        SlotStackColor := ThemeYellow()
        SlotStackSize := 20.0
        SlotWarnSeconds := 2.0
        # Effects lasting only 1.5 s (time, checkpoint; both Instant) get the toast only
        MinSlotSeconds := 2.0
        # Effects without card_info_component (the name is the EffectId)
        FallbackAccentColor := ThemeCrystal()

# ---- Clear transition (flow_game_component's ShowClearAndResult) ----
# Cover pattern: a burst spreads from the crystal's screen position and covers the screen
ClearCoverPattern<public>()<computes>:int = TransitionPatternBurst()

# Reveal pattern: opens in a circle from the screen position of the player standing on the result stage
ClearRevealPattern<public>()<computes>:int = TransitionPatternIris()

# Height (cm) of the cover's starting point above the crystal entity's position. Around the crystal's middle
ClearCrystalFocusUpCm<public>()<computes>:float = 100.0

# ---- Wording: leaving a stage (flow_retire_component)
ThemeRetireTitleText<public>:string = "Leave this stage and return to the lobby?"
ThemeRetireLeaveText<public>:string = "Leave"
ThemeRetireStayText<public>:string = "Stay"
ThemeRetireNpcsText<public>:string = "NPCs on / off"
ThemeRetireHoldText<public>:string = "Hold to leave..."

# ---- The mission line (flow_mission_component) ----
# Vertical screen ratio (0 top .. 1 bottom) and text size of the line
ThemeMissionNoticeYRatio<public>()<computes>:float = 0.9

ThemeMissionNoticeTextSize<public>()<computes>:float = 24.0

# ---- Wording: the mission line (flow_mission_component)
# Wording of the mission line
MissionListHead<public>:string = "MISSIONS   "
MissionClearHead<public>:string = "MISSION CLEAR!   "
MissionNewWord<public>:string = "NEW"
MissionsOpenedText<public>:string = "MISSIONS UNLOCKED!   Play this stage again to take them on"

# ---- The line that says what the item button does now (flow_item_use_component) ----
# Vertical screen ratio (0 top .. 1 bottom) and text size of the line
ThemeItemNoticeYRatio<public>()<computes>:float = 0.955

ThemeItemNoticeTextSize<public>()<computes>:float = 22.0

# Seconds between two looks at what the button would do (the line follows within this time)
ThemeItemNoticeRefreshSeconds<public>()<computes>:float = 0.1

# Seconds between two looks at whether the owner is in a run (the button starts / stops working within this time)
ThemeItemStatePollSeconds<public>()<computes>:float = 0.2

# ---- Wording: what the item button does now (flow_item_use_component)
ItemRopeMessage<public><localizes>:message = "[Fire]  Rope   (hold to swing, release to let go)"
ItemDashMessage<public><localizes>:message = "[Fire]  Dash"

# How far the view looks up (positive) or down (negative) when a run starts (degrees)
RunStartViewPitchDegrees<public>()<computes>:float = -12.0
