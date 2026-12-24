using { /Verse.org/Simulation }

# Theme of CourseSystem: the wording players read (missions) and the look numbers of the goal crystal. Change them only here

# What a mission asks (course_mission.GetText)
ThemeMissionTimeText<public>(Seconds:int)<transacts>:string = "Clear within {Seconds} seconds"
ThemeMissionNoRespawnText<public>:string = "Clear without falling"
ThemeMissionNoItemsText<public>:string = "Clear without any item"
ThemeMissionItemsText<public>(Count:int)<transacts>:string = "Pick up {Count} items"

# ---- Goal crystal (course_crystal_component): the spin / bob given to a crystal that has no core_spin_bob_component of its own
# Degrees turned per second
CrystalSpinDegreesPerSecond<public>()<computes>:float = 90.0
# Bob distance (cm, each way) and seconds for one up-and-down cycle
CrystalBobHeightCm<public>()<computes>:float = 25.0
CrystalBobSeconds<public>()<computes>:float = 2.0
