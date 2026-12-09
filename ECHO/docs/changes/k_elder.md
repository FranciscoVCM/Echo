# K at the Spring

- `scripts/Guide/k_elder.gd` owns K's 230-unit body, edge-range dialogue, one-time Spring reveal, and the transition from the final speech to the colour burst and ending card. Leaving the scene during the shot releases the shared reveal guard.
- `scripts/Guide/k_elder.gd.uid` records the script's Godot resource ID.
- `scripts/Guide/elder_speech.gd` supplies seven closing lines, including a reflection on the player's journey and a line for the current bloom level.
- `scripts/core/game.gd` stores K's previous lines and tracks when the player last helped a blob or guardian. It also defines counters for matching and missing blob notes.
- `tests/k_elder_tests.gd`, its `.uid`, and `tests/k_elder_tests.tscn` exercise the scene, camera handoff, Enter interaction, dialogue selection, and ending.
- `tests/world_tests.gd` lets the Spring camera finish before advancing the campaign test and verifies that the closing speech precedes the colour ending and save restoration.

## game_world.gd changes

- The campaign description, `K_REST`, `k_body`, and the ending lock now reference K's dialogue and lifecycle in `KElder`. Removed the local ending script and celebration timer state.
- `_spawn_k` installs the configured elder. `_update_k_interaction`, `_talk_to_k`, and `_show_spring_overview` delegate proximity, dialogue, and the camera to it.
- Removed `_complete_game`, `_place_k_at_rest`, `_celebrate`, and `_on_ending_dialogue`. K runs their ending flow and calls the existing colour animation.
- `debug_ending` leaves room for K's larger body and delegates to the same closing sequence. Clarified the comment on `resume_after_ending`.

## Blob note telemetry

In `EchoBlob.receive_ping_wave`, the blob owner can compute `note_matches = wave.carries_pitch_class(_expected_note())` when the source is the player, the blob is unfreed, and `_wants_specific_note()` returns true. Record it with `_add_stat("matched_blob_notes" if note_matches else "missed_blob_notes")` independently of logger availability and reuse it for the `pingheard` event. K can already use the existing wrong-note, scare, startle, and progress data.

## Shared camera teardown

The focused test confirms that leaving during the Spring shot releases the shared reveal guard. Godot reports a leaked function state from the interrupted `CameraReveal.play` tween at process exit.
