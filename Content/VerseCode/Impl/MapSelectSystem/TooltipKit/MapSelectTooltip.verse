

MapSelectCategory<public><localizes>:message = "SlimeCube Map Select"
MapSelectTitleToolTip<public><localizes>:message = "Heading of the map select menu. Hidden if empty."

MapSelectEmptyTextToolTip<public><localizes>:message = "Text shown when there are no maps at all."

MapSelectReopenToolTip<public><localizes>:message = "Seconds until the menu reopens after being closed without picking (only for players still in the lobby). Default 0.5"

MapSelectPositionXToolTip<public><localizes>:message = "Position of the menu (horizontal screen ratio, 0.0 to 1.0). Default 0.5"

MapSelectPositionYToolTip<public><localizes>:message = "Position of the menu (vertical screen ratio, 0.0 to 1.0). Default 0.5"

MapSelectChosenToolTip<public><localizes>:message = "Seconds from lighting up the picked row (and dimming the others) until the pick is notified. Default 0.25"

MapSelectCloseTimeoutToolTip<public><localizes>:message = "Longest time in seconds to wait, after the pick is notified, for the game root to cover the screen and move the player to the stage (the lobby state is removed). After that the menu closes even if not covered. Default 3"

DioramaViewYawToolTip<public><localizes>:message = "Yaw of the 3D map camera (degrees, counterclockwise seen from above). Added to the forward direction of the model root as 0. Default 110"

DioramaViewPitchToolTip<public><localizes>:message = "Pitch of the 3D map camera (degrees, negative looks down). Default -35"

DioramaViewDistanceToolTip<public><localizes>:message = "Distance of the 3D map camera from the center of the model (cm). 0 picks a distance that fits every pedestal and callout on screen. Default 0"

DioramaPinLiftToolTip<public><localizes>:message = "How far above the top of a pedestal the tip of a 3D map callout is placed (cm). Default 120"

DioramaNodeMapIdToolTip<public><localizes>:message = "MapId of the stage for this pedestal (same as the MapId of its course_map_component)."

DioramaNodeTopToolTip<public><localizes>:message = "Height from this entity's position (center of the box bottom) to the top of the pedestal (cm). The callout appears above it. Default 80"

# Mode tab
ModeTabModeToolTip<public><localizes>:message = "The game mode whose maps this tab offers (the Mode of their course_map_component). Default tag"

ModeTabTitleToolTip<public><localizes>:message = "Text on the tab. Default Tag"

ModeTabDescriptionToolTip<public><localizes>:message = "What the mode is, shown at the top of the tab's page."

ModeTabOrderToolTip<public><localizes>:message = "Position in the tab bar (ascending; the stage list is always first). Default 20"

ModeTabOptionGroupsToolTip<public><localizes>:message = "Names of the choice groups (such as the rule and the difficulty), in the order shown. One option per group is selected."

ModeTabOptionNamesToolTip<public><localizes>:message = "Every option of every group. The mode's rules read the selected names, so change them together with the rules."

ModeTabOptionGroupOfToolTip<public><localizes>:message = "For each option (same order as OptionNames), the group it belongs to: its position in OptionGroups, from 0."

ModeTabOptionDefaultsToolTip<public><localizes>:message = "For each group, the option selected at first: its position within the group, from 0."

ModeTabOptionHintsToolTip<public><localizes>:message = "One line per option explaining it (same order as OptionNames; may be shorter). The lines of the selected options are shown under the groups."

# Collection tab
CollectionTabCategoryToolTip<public><localizes>:message = "Category of the collection entries this tab shows (the Category of collection_entry_component). Default item"

CollectionTabTitleToolTip<public><localizes>:message = "Text on the tab. If empty, the theme's default (Collection)."

CollectionTabOrderToolTip<public><localizes>:message = "Position in the tab bar (ascending; the stage list is always first). Default 10"
