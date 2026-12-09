# ECHO

A 2D top-down blob exploration game built with Godot 4.6.2.

## Run

Open the project in Godot and press **F5**. Choose **New Game** to start the campaign or **Continue** to load a save. **Demo** opens the standalone showcase, which you can reset with **R**.

**Test Campaign** opens a temporary run in debug builds. Press **B** in that run to visit the first current, the areas or the vassals, and to test the ending and chord mode.

The Clearing uses the demo's nine encounters. The path to the Spring starts in the south-west dark cave (`scripts/Layout/campaign_dark_passage.gd`). Guide the lost blob into the light with pings to open the tunnel. The other blobs are optional. K is already waiting at the Spring. There is no camera zoom-out. The three sense areas can be visited in any order. Each guardian's challenge is available on arrival. Vassal C guards Echo Valley and restores cyan. M hides in a big chamber at the end of the Forest of Touch and sends slow shockwaves of random colours. A wave that reaches you throws you back across the arena; a Ping of the same colour deflects it. Deflect four in a row to get close enough to touch her: only then does she reveal herself as M, thorns out, and ask for a gentle, slow approach. Y's sparks are in the Caves of Sight. After helping all three, press **Enter** near K to talk and see the ending. The amount of colour restored still depends on how many blobs you helped.

## Controls

- **WASD / arrow keys:** move.
- **Shift:** move slowly.
- **Hold and release E:** charge and emit a Ping. A longer charge increases its range.
- **1–8 / mouse wheel:** select a tone from C4 to C5 and send a quick Ping when ready.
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
- `scripts/game_world.gd`, `scripts/Layout/` and `scripts/EncounterGenerators/`: world flow, geometry, layout, and spawning.
- `scripts/Demo/` and `scripts/Interactions/`: scenario setup and shared blob interactions.
- `scripts/Echos/` and `scripts/Environment/`: blobs, groups, vassals, and environmental objects.
- `scripts/Player/`, `scripts/Ping/` and `scripts/UI/`: movement, pings, and menus.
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

## Vassal C (Echo Valley and the end of the demo)

In the demo, Vassal C's hall is south of the dark caves. Seven note crystals (`NoteCrystal`, one per colour, with both octaves of C sharing a crystal) circle the boss. The camera widens and the arena light reveals all seven during the encounter. Each note uses its own frame in `assets/images/crystal.png`.

- Ping C to hear the melody and watch the corresponding crystals light up. Your turn starts two seconds after the last note.
- Repeat the melody by pinging the notes in order. A Ping that reaches a crystal or C can register once. A chord counts if it contains the awaited note.
- A mistake resets the attempt with a red cross, a red ring, and a sour note. C then repeats the melody and gives you another turn.
- Three phases: D G F → D G F E → D G F E A.
- Freeing C ends the demo and unlocks chord mode. The end card invites you to keep exploring and hints when blobs are still waiting. "Back to Main Menu" keeps the demo available under "Resume Demo".

The "Hold Shift to move gently" hint appears after the blob rolls away twice or after 25 seconds nearby. It fades after six seconds or after 1.5 seconds of holding the slow-walk key.

## Blob voices and replies

Blob voices use the same samples as the player's Ping (same octave and timbre), so a blob's note can be compared with yours by ear, also on laptop speakers without headphones. Blob replies to a Ping wait 0.8 s, until your own note has faded, and blob voices are louder than before (`voice_volume_db` −8 dB, softer distance fall-off).

## Playtest logging

One CSV per run in `user://playtest_logs/PlayTestAt_YYYYMMDDHHMMSS.csv` (F10 ends a run, Ctrl+F10 opens the folder). Besides the original events, the demo logs:

| Type | When | Payload |
| --- | --- | --- |
| `pingheard` (extra fields) | A note-based blob hears a Ping | `expected_note`, `used_note`, `correct_note` |
| `blob_fled` | A blob runs away | `reason`: `moved_too_fast`, `rushed_at`, `ping_too_strong`, `touched` |
| `blob_returning_home` | The follow-me blob gives up and heads back to its origin | `waypoint_reached`, `player_distance` |
| `hint_shown` | The Shift hint appears | `hint`, `flees`, `seconds_near` |
| `vassal_phase_started` / `vassal_phase_completed` | Vassal B starts / finishes a phase | `phase`, `melody` |
| `vassal_crystal_pinged` | A crystal registers during Vassal B's challenge | `phase`, `step`, `expected_note`, `used_note`, `correct` |
| `vassal_melody_reset` | Wrong note or order | `phase`, `step`, `reason` |

Vassal B also uses `interaction_started` / `interaction_finished` (`vassal_b_melody`).

Tests: `godot --headless --fixed-fps 60 --path . res://tests/demo_tests.tscn` (vassal B, slow approach, logging). `res://tests/capture_demo.tscn` (windowed) saves map screenshots.

Single-blob components live in `scripts/Interactions/`. Shared group behaviors live in `EchoBlobGroup`. Add an encounter through `EncounterSpawner` with `interaction_id` / `interaction_config`, or `group_interaction` / `group_interaction_config`. Keep placement, labels, and scene-specific decoration in the relevant world content script.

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
