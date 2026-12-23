# @editable tooltips for gravity zones (gimmick_gravity_zone_component) and wind zones (gimmick_wind_zone_component)
# (in their own file because each System's main TooltipKit file is shared)

ZoneDirectionToolTip<public><localizes>:message = "Which way the zone works (world axes). A wind zone blows that way; in a gravity zone down points that way. Default Up"
GravityZoneScaleToolTip<public><localizes>:message = "Strength of gravity inside the zone as a multiple of the character's own. 1 is the same, 0.25 is floaty, 2 is heavy. Default 1"
GravityZoneAffectsCameraToolTip<public><localizes>:message = "When on, the view of a player inside the zone is turned so that the pull points to the bottom of the screen (uses the experimental camera component on the same entity). Default off"

WindZoneAccelerationToolTip<public><localizes>:message = "Strength of the push (cm/s^2). The character's normal gravity is 1960. Default 1960"
WindZoneNormalScaleToolTip<public><localizes>:message = "How much of the normal gravity stays inside the zone. 1 leaves it unchanged, 0 switches it off. Default 1"

# The gravity zone's camera (gimmick_gravity_camera_component in CameraExperimentalKit)
GravityCameraCategory<public><localizes>:message = "SlimeCube Gravity Camera (Experimental)"
GravityCameraPriorityToolTip<public><localizes>:message = "Priority over other cameras (higher wins). Keep it above the custom character's camera (10) and below the result camera (100). Default 20"
GravityCameraDistanceToolTip<public><localizes>:message = "Distance from the body to the camera (cm). Default 750"
GravityCameraFovToolTip<public><localizes>:message = "Field of view of the camera (degrees). Default 90"
