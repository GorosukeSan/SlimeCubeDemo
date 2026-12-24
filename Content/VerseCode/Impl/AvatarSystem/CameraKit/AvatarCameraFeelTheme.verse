# The amounts of the camera's reactions to movement (avatar_camera_feel_component). Change them only here

# ---- Shake: a trembling whose strength runs from 0 to 1 and fades out ----
# Strength a dash / a wall kick / the hardest landing adds
CameraShakeDash<public>()<computes>:float = 0.75
CameraShakeWallKick<public>()<computes>:float = 0.35
CameraShakeHardLanding<public>()<computes>:float = 0.5
# Strength lost per second
CameraShakeFadePerSecond<public>()<computes>:float = 2.2
# Movement at full strength: sideways and up / down (cm), and tilt (degrees)
CameraShakeMoveCm<public>()<computes>:float = 14.0
CameraShakeRollDegrees<public>()<computes>:float = 1.6
# Trembles per second
CameraShakeHz<public>()<computes>:float = 9.0

# ---- Pull: the camera falls back and catches up ----
# Fallen back by a dash (cm)
CameraPullDashCm<public>()<computes>:float = 90.0
# Fallen back while moving very fast (a swing, a wind), at CameraPullFullSpeed and above (cm). Nothing up to CameraPullMinSpeed (cm/s)
CameraPullFastCm<public>()<computes>:float = 120.0
CameraPullMinSpeed<public>()<computes>:float = 1100.0
CameraPullFullSpeed<public>()<computes>:float = 2600.0
# How fast it catches up (larger is faster)
CameraPullEase<public>()<computes>:float = 6.0

# ---- Dip: the camera sinks on a landing and comes back ----
# Landing speed at which it starts, and at which it is deepest (cm/s)
CameraDipMinSpeed<public>()<computes>:float = 700.0
CameraDipFullSpeed<public>()<computes>:float = 2200.0
CameraDipCm<public>()<computes>:float = 38.0
CameraDipEase<public>()<computes>:float = 9.0

# ---- Turning the view (TurnViewTo) ----
# Frames the new direction is shown for before the orbit takes it over
CameraTurnFrames<public>()<computes>:int = 8
