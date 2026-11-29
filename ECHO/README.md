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
