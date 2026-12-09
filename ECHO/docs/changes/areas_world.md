# Campaign areas

- `scripts/Layout/world_layout.gd` assembles the separate layouts and still delegates the Clearing to `DemoLayout.campaign_clearing()`. Layout version 3 regenerates area encounters saved against the former geometry.
- `scripts/Layout/Areas/hub_layout.gd` widens the Spring and its approaches around K. It removes the ring ridge and the unused gate and exit markers, and places the south mouth at (0, 1150).
- `scripts/Layout/Areas/vista_layout.gd` expands Caves of Sight to 2.08× its former walkable area. It adds content on both sides, a larger Y chamber with relocated anchors and sparks, and a guidance route from the dark approach into the Spring.
- `scripts/Layout/Areas/som_layout.gd` expands Echo Valley to 2.01×. It balances the two sides, extends C's chamber, and reserves sites for the same-wave trio and the gentle and long Ping neighbours. The rock between the neighbours blocks the long Ping's demonstration from startling the gentle blob.
- `scripts/Layout/Areas/tato_layout.gd` expands Forest of Touch to 1.62× using the already-enlarged M chamber as the baseline. It extends M's chamber, spaces its anchors, adds content to both wings, and keeps the flower invitation route clear of tree trunks.
- `scripts/EncounterGenerators/encounter_generator.gd` builds reserved encounters when the player first enters their area. It assigns notes and the same area/site/index IDs used by the rest of the generated specs.
- `scripts/EncounterGenerators/set_pieces.gd` supplies the authored challenge geometry and routes. Positions remain plain numeric pairs in save data.
- `scripts/EncounterGenerators/encounter_spawner.gd` restores saved interaction coordinates, places the invitation flower, and keeps restored interactions completed.
- `tests/areas_tests.gd` and `tests/areas_tests.tscn` check connectivity, area growth, markers, room coverage, balance, first-visit generation, real Ping interactions, and reloading.
- `tests/world_tests.gd` checks that PCG fills every sense-area site and that the areas provide enough creatures of each note without the Clearing. The geometry check accepts regions without PCG sites.
- Godot generated sidecars for the four new layout scripts and the new areas test script.

## game_world.gd changes

None. The existing generation and spawning methods cover the new encounters. The ring and the unused exit markers were defined in the hub layout.
