# Interaction feedback

Eight playtesters reported uncertainty about whether an interaction had worked. Objective clarity averaged 4.1/7 and control clarity 4.6/7. All eight tried to dash into the lake toward the long-ping blob. The interaction cues now demonstrate range, charge, and outcomes in play.

## Files changed

- `scripts/Echos/echo_blob.gd` adds failed, partial, and completed reactions with distinct sounds, faces, and movement. A third failed attempt triggers a one-time mime. Gentle blobs cover their eyes for loud pings and peek at a soft preview in reach. Nervous blobs retreat faster and farther from running approaches and repeated strong pings.
- `scripts/Echos/echo_blob_group.gd` gives each linked colour its own refreshed timer, counts a wrong wave once per group, and reacts when a link or incomplete shared wave expires.
- `scripts/Echos/blob_visual.gd` shows a lengthening arrow throughout a dash charge and brightens it when the aimed crossing is reachable.
- `scripts/Echos/echo_hud.gd` updates the existing controls help to describe holding a numbered note key to ping.
- `scripts/Ping/ping_emitter.gd` shares one radius calculation between the dashed preview and release, including chord scaling. E and individual note keys use the same hold-and-release controls.
- `scripts/Player/player_controller.gd` checks the current ahead of an aimed dash and applies a short bump and impact sound when the charge falls below the current's threshold.
- `scripts/Interactions/blob_interaction.gd` routes progress, failure, and mime cues through the blob. `Invitation/blob_invitation.gd` and `GuideWithPings/blob_ping_guidance.gd` use the shared outcomes for following and guiding.
- `scripts/Interactions/LongPing/blob_long_ping.gd` draws a listening ring visible from shore, reacts to short waves, and flashes the rings as its mime.
- `scripts/Interactions/DashAirCurrent/dash_air_current.gd` reacts to rejected crossings and demonstrates the crossing with a streak after repeated failures.
- `scripts/Interactions/blob_interaction_catalog.gd` adds `nervous_blob` and resolves the older `calm_approach` alias.
- `scripts/Demo/demo_content.gd` uses the nervous name while preserving the original campaign save key and layout marker. The demo's existing Shift hint still uses its original timing.
- `scripts/Feedback/outcome_sound.gd` caches short cues pitched around each blob's note. `scripts/Feedback/cue_ring.gd` draws dashed rings in one batch on the existing ping overlay. Godot tracks both scripts with their adjacent `.gd.uid` files.
- `tests/feedback_tests.gd` and `tests/feedback_tests.tscn` check playback, release range, group timing, nervous movement, current crossings, and mimes. `tests/demo_tests.gd` follows the nervous naming and readiness state.

## game_world.gd changes

None.
