using { Library.WidgetSystem }
using { /Verse.org/Simulation }
using { /Verse.org/Colors }

# Theme of GimmickSystem: the tunable numbers of the gimmicks (intervals, bob, pressed height, key spin) and the wording, colors and
#   position of the key counter. The looks of the box bursts are in GimmickBurst.verse. Change them only here

# ---- Lit-only platform (gimmick_light_reveal_component) ----
# A visible platform stays until it is beyond the lit radius + this (cm), to avoid flicker at the edge
LightRevealHysteresisCm<public>()<computes>:float = 80.0

# Check interval while any light is lit (seconds)
LightRevealCheckSeconds<public>()<computes>:float = 0.05

# Check interval while no light is lit (seconds)
LightRevealIdleSeconds<public>()<computes>:float = 0.2

# ---- Ghost (gimmick_ghost_component) ----
# Interval for looking up the custom characters a chasing ghost may follow (seconds)
GhostSearchSeconds<public>()<computes>:float = 0.5

# Bob distance of a ghost that stays in place (cm, each way)
GhostBobHeightCm<public>()<computes>:float = 12.0

# Seconds for one up-and-down cycle of a ghost that stays in place
GhostBobSeconds<public>()<computes>:float = 2.4

# ---- Switch (gimmick_switch_component) ----
# Height of a pressed switch as a ratio of its normal height
SwitchPressedHeightRatio<public>()<computes>:float = 0.3

# ---- Key (gimmick_key_component) ----
# Degrees per second a key spins (when its entity has no core_spin_bob_component of its own)
KeySpinDegreesPerSecond<public>()<computes>:float = 120.0

# ---- The key counter (gimmick_key_hud_component): wording, colors and position

# Key count text (e.g. "KEY × 2"). Not shown at 0
KeyCountMessage<public><localizes>(Count:string):message = "KEY × {Count}"

# Key gold (text)
KeyGold<public>()<computes>:color = color{R := 1.0, G := 0.82, B := 0.25}
# Key count text style
KeyText<public>()<transacts>:widget_text_style = widget_text_style{Color := KeyGold(), Size := 32.0}
# Color and opacity of the panel behind the text (the same dark navy as the timer panel)
KeyPanelColor<public>()<computes>:color = color{R := 0.11, G := 0.13, B := 0.26}
KeyPanelOpacity<public>()<computes>:float = 0.55
# Position (horizontal / vertical screen ratio, 0.0 to 1.0). Right below the timer (vertical 0.08)
KeyHudXRatio<public>()<computes>:float = 0.5
KeyHudYRatio<public>()<computes>:float = 0.15
