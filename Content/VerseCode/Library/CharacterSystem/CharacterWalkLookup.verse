using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { CharacterSystem.MoveKit }

# Role: remembers the walk a body uses, for components that need it every frame (BodyKit's character_face_movement_component, ClingKit's character_cling_component).
#   The motor's FindCharacterWalk searches the body's descendants on every call; this keeps the walk once found (while it stays in the scene)
#   and, while there is none, searches again only every SearchIntervalSeconds (so a walk added later is noticed within that time)
character_walk_lookup<internal> := class<internal>:
    # Interval (seconds) between retries when walk is not found
    SearchIntervalSeconds<internal>:float = 1.0

    var<private> Known:?character_walk_component = false
    var<private> NextSearchAt:float = -1000.0

    # The walk of Motor's body (FindCharacterWalk), or false when there is none (or the next retry is not due yet)
    Find<internal>(Motor:character_motor_component)<transacts>:?character_walk_component =
        if (Remembered := Known?, Remembered.IsInScene[]):
            return option{Remembered}
        set Known = false
        Now := GetSimulationElapsedTime()
        if (Now < NextSearchAt):
            return false
        set NextSearchAt = Now + SearchIntervalSeconds
        if (Walk := Motor.FindCharacterWalk[]):
            set Known = option{Walk}
        Known
