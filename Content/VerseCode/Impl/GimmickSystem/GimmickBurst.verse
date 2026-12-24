using { /Verse.org/Colors }
using { CoreSystem }

# What it does: the looks of the small box particles blocks throw out at their moments (a checkpoint reached, a floor breaking, a bounce,
#   a switch going down, a key taken, a lock opening, a platform appearing). The burst itself is CoreSystem's PlayBlockBurst (CoreBoxFx.verse)
# How to use: spawn{Entity.PlayBlockBurst(GimmickBurstCheckpoint())} from a block component; change the numbers here
# Cost: Count entities for Seconds. Keep Count small for blocks that appear many at a time (GimmickBurstAppear)

# ---- The look of each moment

# Checkpoint reached: green sparks rise from the rim
GimmickBurstCheckpoint<public>()<computes>:core_box_burst_look =
    core_box_burst_look{From := core_box_burst_from.Rim, Count := 14, Seconds := 0.8, Color := color{R := 0.35, G := 1.0, B := 0.55}, Intensity := 4.0, OutMinCm := 20.0, OutMaxCm := 90.0, UpMinCm := 260.0, UpMaxCm := 520.0, GravityCm := 500.0, SizeMinCm := 6.0, SizeMaxCm := 12.0}

# Crumbling floor stepped on: a little dust drops from it
GimmickBurstCrack<public>()<computes>:core_box_burst_look =
    core_box_burst_look{From := core_box_burst_from.Volume, Count := 6, Seconds := 0.5, Color := color{R := 1.0, G := 0.62, B := 0.3}, Intensity := 1.5, Opacity := 0.8, OutMinCm := 10.0, OutMaxCm := 60.0, UpMinCm := -40.0, UpMaxCm := 60.0, GravityCm := 700.0, SizeMinCm := 5.0, SizeMaxCm := 9.0}

# Crumbling floor breaks: the block falls apart into chunks
GimmickBurstBreak<public>()<computes>:core_box_burst_look =
    core_box_burst_look{From := core_box_burst_from.Volume, Count := 18, Seconds := 0.9, Color := color{R := 1.0, G := 0.55, B := 0.25}, Intensity := 1.5, Opacity := 0.95, OutMinCm := 40.0, OutMaxCm := 200.0, UpMinCm := 0.0, UpMaxCm := 260.0, GravityCm := 1400.0, SizeMinCm := 14.0, SizeMaxCm := 30.0}

# Bounce pad: a ring kicks out sideways
GimmickBurstBounce<public>()<computes>:core_box_burst_look =
    core_box_burst_look{From := core_box_burst_from.Rim, Count := 12, Seconds := 0.45, Color := color{R := 1.0, G := 0.45, B := 0.8}, Intensity := 3.0, OutMinCm := 220.0, OutMaxCm := 360.0, UpMinCm := 60.0, UpMaxCm := 180.0, GravityCm := 400.0, SizeMinCm := 7.0, SizeMaxCm := 13.0}

# Switch pressed: a short yellow puff
GimmickBurstSwitch<public>()<computes>:core_box_burst_look =
    core_box_burst_look{From := core_box_burst_from.Rim, Count := 8, Seconds := 0.4, Color := color{R := 1.0, G := 0.9, B := 0.3}, Intensity := 3.0, OutMinCm := 120.0, OutMaxCm := 240.0, UpMinCm := 80.0, UpMaxCm := 200.0, SizeMinCm := 6.0, SizeMaxCm := 10.0}

# Key taken: gold sparks
GimmickBurstKey<public>()<computes>:core_box_burst_look =
    core_box_burst_look{From := core_box_burst_from.Volume, Count := 12, Seconds := 0.6, Color := color{R := 1.0, G := 0.85, B := 0.2}, Intensity := 5.0, OutMinCm := 100.0, OutMaxCm := 260.0, UpMinCm := 120.0, UpMaxCm := 360.0, GravityCm := 700.0, SizeMinCm := 5.0, SizeMaxCm := 10.0}

# Lock opened: the block bursts
GimmickBurstLock<public>()<computes>:core_box_burst_look =
    core_box_burst_look{From := core_box_burst_from.Volume, Count := 16, Seconds := 0.8, Color := color{R := 1.0, G := 0.8, B := 0.35}, Intensity := 3.0, OutMinCm := 120.0, OutMaxCm := 320.0, UpMinCm := 80.0, UpMaxCm := 360.0, SizeMinCm := 10.0, SizeMaxCm := 22.0}

# A hidden platform appears: a few pale sparks (kept small: many platforms may appear at once)
GimmickBurstAppear<public>()<computes>:core_box_burst_look =
    core_box_burst_look{From := core_box_burst_from.Top, Count := 5, Seconds := 0.5, Color := color{R := 0.6, G := 0.9, B := 1.0}, Intensity := 3.0, Opacity := 0.8, OutMinCm := 20.0, OutMaxCm := 80.0, UpMinCm := 120.0, UpMaxCm := 260.0, GravityCm := 300.0, SizeMinCm := 5.0, SizeMaxCm := 9.0}
