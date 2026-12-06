# ECHO

A 2D top-down blob exploration game built with Godot 4.6.2.

## Run

Open the project in Godot and press **F5** to start from the title screen. Choose **Demo** to enter the closed interaction showcase. Press **R** there to reset the whole demo. Campaign options are hidden while the demo is being prepared.

## Controls

- **WASD / arrow keys:** move.
- **Shift:** move slowly.
- **Hold and release E:** charge and emit a Ping. A longer charge increases its range.
- **1–8 / mouse wheel:** select a Ping tone from C4 to C5.
- **Q:** toggle the unlocked chord for the selected tone.
- **Space:** charge and release a dash.
- **N:** show note names; **Enter:** advance dialogue; **Esc:** pause; **H:** show controls.

Controls can be rebound from Options.

## Tests

Run the scripted world tests with:

```text
godot --headless --fixed-fps 60 --path . res://tests/world_tests.tscn
```

## Project structure

- `assets/`: audio, fonts, images, and shaders.
- `scenes/`: reusable Godot scenes.
- `scripts/core/`: settings, input, progress, and save data.
- `scripts/world/`: world geometry, layout, spawning, fog, and world flow.
- `scripts/echo/`: blobs, groups, and vassals.
- `scripts/ui/`: title screen, menus, HUD, and dialogue.
- `resources/`: reusable movement and visual resources.
- `tests/`: automated scripts and scenes.

## Code overview

- `PlayerController` handles player input, movement, dash, and collision feedback.
- `TopDownMovement` is a reusable movement profile resource.
- `BlobVisual` draws the player’s organic contour and movement animations.
- `PingEmitter` and `PingWave` handle Ping input, samples, propagation, and collisions.
- `EchoBlob` extends `BlobBase` with world interactions and behavior.
- `GameWorld` assembles the explorable world and its systems.

## Reusable blob interactions

Interaction behavior is registered independently of Demo placement. `DemoContent` only defines where its showcase encounters go; `EncounterSpawner` is shared by Demo and GameWorld and attaches behavior from `BlobInteractionCatalog` using an interaction ID and configuration. The same ID can therefore be used in a normal world encounter without copying or reimplementing the Demo logic.

Current interaction IDs:

| ID | Behavior |
| --- | --- |
| `sound_connection` | `EchoBlobGroup.TIME_WINDOW`: connect differently toned blobs within a time window. |
| `frightened_blob` | `EchoBlob.Need.GENTLE`: calm a blob with nearby, low-charge Pings. |
| `show_me` | `BlobInvitationInteraction`: follow a blob that leads to a point of interest. |
| `ping_guidance` | `BlobPingGuidanceInteraction`: use Ping origins to guide a blob, including through dark areas. |
| `three_notes` | `EchoBlob.Need.MELODY`: repeat a blob's melody in order. |
| `dash_current` | `BlobDashCurrentInteraction`: cross a current with charged dashes while the blob demonstrates it. |
| `long_ping` | `BlobLongPingInteraction`: respond to a blob with a fully charged Ping. |
| `same_wave_angle` | `EchoBlobGroup.SAME_WAVE`: find a position where one Ping reaches all group members. |
| `calm_approach` | `EchoBlob.Need.NERVOUS`: come close slowly (Shift) and stay calm beside it, then call its note. Moving fast nearby makes it roll away. |

## Vassal B (end of the demo)

South of the dark caves is Vassal B's hall (`VassalB`, `scripts/echo/vassal_b.gd`). Eight note crystals (`NoteCrystal`, C4…C5, the crystal sprite recoloured per note by `resources/crystal_tint.gdshader`) hover in a circle around it.

- Ping B and it sings a melody, lighting each crystal as it sings. Pinging is locked while it sings.
- Repeat the melody by pinging the crystals' notes in order. A Ping reaches every crystal, but only the one of that note registers and lights up. Both Cs count as C.
- A wrong note or order dims everything and B sings again. With nothing played for 15 s it also sings again.
- Three phases: D G F → D G F E → D G F E A.
- Freeing B ends the demo (end card). If other interactions are still unsolved, the card says some blobs are still waiting and you can keep exploring. Solving every interaction still restores the world's colour.

The slow-approach blob is never explained: a "Hold Shift to move gently" hint appears only after it rolls away twice (or after 25 s near it).

## Playtest logging (demo)

One CSV per run in `user://playtest_logs/PlayTestAt_YYYYMMDDHHMMSS.csv` (F10 ends a run, Ctrl+F10 opens the folder). Besides the original events, the demo logs:

| Type | When | Payload |
| --- | --- | --- |
| `pingheard` (extra fields) | A note-based blob hears a Ping | `expected_note`, `used_note`, `correct_note` |
| `blob_fled` | A blob runs away | `reason`: `moved_too_fast`, `rushed_at`, `ping_too_strong`, `touched` |
| `blob_returning_home` | The follow-me blob gives up and heads back to its origin | `waypoint_reached`, `player_distance` |
| `hint_shown` | The Shift hint appears | `hint`, `flees`, `seconds_near` |
| `vassal_phase_started` / `vassal_phase_completed` | Vassal B starts / finishes a phase | `phase`, `melody` |
| `vassal_crystal_pinged` | A crystal registers during Vassal B's challenge | `phase`, `step`, `expected_note`, `used_note`, `correct` |
| `vassal_melody_reset` / `vassal_melody_replayed` | Wrong note / idle replay | `phase`, `step`, `reason` |

Vassal B also uses `interaction_started` / `interaction_finished` (`vassal_b_melody`).

Tests: `godot --headless --fixed-fps 60 --path . res://tests/demo_tests.tscn` (vassal B, slow approach, logging). `res://tests/capture_demo.tscn` (windowed) saves map screenshots.

Single-blob components live in `scripts/interactions/`; shared group behaviors live in `EchoBlobGroup`. Add an encounter through `EncounterSpawner` with `interaction_id` / `interaction_config`, or `group_interaction` / `group_interaction_config`. Keep placement, labels, and scene-specific decoration in the relevant world content script.

`PlayerController`, `PingEmitter`, `PingWave`, `DashMechanics`, `BlobBase`, and `EchoBlobGroup` are shared gameplay systems used by both the Demo and GameWorld. The interaction scripts call the shared `EchoBlob` interaction API for feedback, voice and emotes rather than implementing Demo-only copies.

Example encounter entry:

```gdscript
{
	"id": "world:show_me_blob",
	"area": "vista",
	"blobs": [{
		"id": "show_me_blob",
		"pos": [420.0, 180.0],
		"note": 2,
		"interaction_id": "show_me",
		"interaction_config": {
			"waypoints": [Vector2(500.0, 180.0), Vector2(620.0, 240.0)],
			"destination": Vector2(620.0, 240.0),
		},
	}],
}
```
