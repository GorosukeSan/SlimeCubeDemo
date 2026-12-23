# @editable tooltips for ghosts (gimmick_ghost_component)
# (in their own file because each System's main TooltipKit file is shared)

GhostModeToolTip<public><localizes>:message = "How the ghost behaves. Fixed: stays in place (bobs gently). Chase: flies toward a playing runner that comes within RangeCm of its home position and returns home when nobody is in range. Path: does nothing here; the mover parts on the same entity move it along the path points. Default Fixed"

GhostSpeedToolTip<public><localizes>:message = "Flying speed while chasing and while returning home (cm/s). Used by Chase. Default 250"

GhostRangeToolTip<public><localizes>:message = "A playing runner within this distance (cm) of the ghost's home position is chased. Used by Chase. Default 1200"
