using { /Verse.org/SceneGraph }

# Does nothing. The camera is left to the engine's modifiers (character_camera_component)
#   It stays only because PF_Character still has it on Char_Fx: take it off there first, then delete this file
avatar_camera_feel_component<public> := class<final_super>(component) {}
