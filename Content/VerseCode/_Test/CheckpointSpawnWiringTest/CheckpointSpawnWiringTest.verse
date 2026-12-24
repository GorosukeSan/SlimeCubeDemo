using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { Library.GridSystem }
using { Package.CheckpointSystem }
using { Package.SpawnSystem }
using { Impl.CheckpointSpawnWiring }
using { _Test }

# Role: verification of the wiring CheckpointSystem + SpawnSystem. Checks the level selection of the spawner and the size of the checkpoint that checkpoint_factory_component makes
# Test level: just one entity with this component. No player needed
# Result: [TEST] CheckpointSpawnWiring in the output log
checkpoint_spawn_wiring_test_component<public> := class<final_super>(component):

    OnSimulate<override>()<suspends>:void =
        Results := test_log{Name := "CheckpointSpawnWiring"}
        TestFactory(Results)
        if (Results.Finish[]) {}

    TestFactory<private>(Results:test_log):void =
        SpawnerEntity := entity{}
        Spawner := spawner_component{Entity := SpawnerEntity, FootprintX := 3, FootprintY := 2, FootprintZ := 1, LevelIntervalCells := 10}
        Factory := checkpoint_factory_component{Entity := SpawnerEntity}
        Footprint := Spawner.GetFootprint()
        Results.Check("spawner footprint is FootprintX/Y/Z", if (Footprint.X = 3, Footprint.Y = 2, Footprint.Z = 1) then true else false)
        Band := spawn_band{CenterX := 0, CenterY := 0, HalfX := 2, HalfY := 2, Bottom := 0, SpawnBottom := 5, Top := 25}
        if (Start := Spawner.PickStartCell[Band, 5, 25]):
            Results.CheckInt("first level is the lowest multiple of LevelIntervalCells in the band", Start.Z, 10)
            Grid := grid_component{Entity := entity{}, CellSizeCm := 100.0}
            Inner := MakeGridBox(Start, Footprint)
            if (Reservation := Grid.TryReserve(Inner)?):
                Spawned := Factory.CreateSpawned(spawn_area{Grid := Grid, Inner := Inner, Reservation := Reservation})
                if (Checkpoint := Spawned.GetComponent[checkpoint_component]):
                    Results.CheckFloat("checkpoint width = cells x cell size", Checkpoint.WidthCm, 300.0, 0.5)
                    Results.CheckFloat("checkpoint depth = cells x cell size", Checkpoint.DepthCm, 200.0, 0.5)
                    Results.CheckFloat("checkpoint thickness = cells x cell size", Checkpoint.ThicknessCm, 100.0, 0.5)
                else:
                    Results.Fail("factory adds checkpoint_component", "not found")
                Reservation.Release()
            else:
                Results.Fail("factory test reservation", "TryReserve failed")
        else:
            Results.Fail("first level is the lowest multiple of LevelIntervalCells in the band", "PickStartCell failed")
