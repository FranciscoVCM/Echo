# Clearing tutorial

- `scripts/Tutorial/clearing_layout.gd` and its UID define five compact tutorial rooms and one curved dark passage to the Spring's south mouth at (0, 1150). The rounded floor contours overlap at the join and the darkness ends at the mouth.
- `scripts/Tutorial/clearing_tutorial.gd` and its UID spawn the melody, timed linked trio, nervous blob, charged-dash current and island long ping. The encounters retain their save IDs and campaign note transposition. A raised shoreline follows the island pool's collision edge, and the dash room has a footpath around the current.
- `scripts/Demo/demo_layout.gd` delegates `campaign_clearing()` to the new layout.
- Removed `scripts/Layout/campaign_dark_passage.gd` and its UID, including the old tunnel, guide blob anchors and membrane placement.
- `tests/tutorial_tests.gd`, its UID and `tests/tutorial_tests.tscn` check layout, encounter balance, the five solutions, playtest events, Spring access without helping any blobs, save restoration and the debug skip.
- `tests/world_tests.gd` updates the Clearing portions of `_test_campaign()` and `_test_dark_passage()` for the campaign roster and open passage.

## game_world.gd changes

- Replaced the Clearing content field type and removed the membrane field.
- `_ready()` delegates the campaign opening to `ClearingTutorial` and drops the gate and guide-blob checks.
- `_finish_campaign_intro()` delegates recording the awakening.
- `_spawn_clearing()` delegates campaign encounter setup and registers the resulting blobs.
- Removed `_spawn_gates()`, `_dark_zone_cleared()` and `_finish_clearing()` because the guide blob no longer governs access to the Spring.
- `_process()` treats the overlap south of the mouth as Clearing so the passage stays dark and Spring entry occurs at the shared boundary.
- `_enter_region()` delegates recording completion on Spring arrival.
- `_on_blob_freed()` drops the guide-blob completion hook.
- `debug_finish_clearing()` delegates helping the tutorial blobs, skipping awakening and recording completion before teleporting to the Spring.
