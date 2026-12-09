# ECHO restructure (Dec 2026): shared brief for every worker

Read this whole file before starting. Your own task message says which part is yours.

## The project
- Godot 4.6.2 GDScript game "Echo" (2D top-down empathy game, university project). Project folder: `C:\Users\corvo\.t3\projects\echo\ECHO` (git repo root is the parent folder, branch `campaign-port`).
- Engine (console build, use this for tests): `C:\Users\corvo\Downloads\echo\Godot_v4.6.2-stable_win64_console.exe`. Never modify anything else inside `C:\Users\corvo\Downloads\echo`.
- Tests (headless, from the repo root):
  - `"<engine>" --headless --path ECHO --import` (run once after you ADD a new `class_name` script, so the global class cache knows it)
  - `"<engine>" --headless --fixed-fps 60 --path ECHO res://tests/world_tests.tscn` (campaign, ~1-2 min, prints "N checks, M failures")
  - `"<engine>" --headless --fixed-fps 60 --path ECHO res://tests/demo_tests.tscn` (demo, prints "DEMO TESTS: N checks, M failures")
  - `"<engine>" --headless --path ECHO res://tests/ui_smoke.tscn` (prints "UI SMOKE DONE")
  - grep the output for `SCRIPT ERROR` / `Parse Error` too: a parse error can make a suite look green.
- Game text is ENGLISH. The user writes Portuguese; that does not matter for code.
- The campaign: title screen -> the Clearing (tutorial) -> the Spring (hub, called "Nascente" by the user) with K (the black elder blob) -> three sense areas, each with a vassal (guardian): C = cyan, Echo Valley ("som", west, script `Echos/Vassals/VassalC/vassal_b.gd`, class `VassalB`); M = magenta, Forest of Touch ("tato", north, `VassalM`); Y = yellow, Caves of Sight ("vista", east, `VassalY`). After the three, talk to K -> ending. The "demo" (`Demo/`) is a separate showcase build that reuses many scripts; keep it working (demo_tests green) unless your task says otherwise.
- Notes/colours: 7 pitch classes C D E F G A B (indices 0..6, index 7 = high C counts as C). `EchoNotes.color_for(i)`. Player pings with E or holds number keys 1-8. `PingWave.carries_pitch_class(i)`.

## Hard rules (the user asked for these)
1. **Do not commit, do not push, do not create branches.** Work directly in the shared working tree. The user will review first.
2. **`scripts/game_world.gd`: do not add new features there.** Put new logic in its own, well-named file (one file per vassal / area / system) and only add the minimal hook in game_world.gd when there is truly no other way. EVERY change you make to game_world.gd must be listed (function name + why) in your change log (rule 6).
3. Other workers are editing other files AT THE SAME TIME in this same folder. Only edit the files your task says you own. If you must touch a file you do not own, make the smallest possible targeted patch (never rewrite or reformat a whole file), re-read the file right before patching, and list it in your change log.
4. **Tests**: do not edit `tests/world_tests.gd` unless your task explicitly allows a specific function there. Put new checks in your OWN new test scene (`tests/<your_part>_tests.gd` + `.tscn`, same style as world_tests: print "  ok  ..." / "  !!  ..." and a final "N checks, M failures" line, `get_tree().quit(code)`). Failures in existing suites that come from OTHER workers' areas are expected while everyone works; do not fix them, just mention them.
5. No text hints / tutorial messages for bosses. The user wants a low-hint baseline: communicate through visuals, sound, blob faces/emotes, not HUD text.
6. **Change log**: write `ECHO/docs/changes/<your_part>.md` listing every file you created or changed, what changed and why, and a separate section "game_world.gd changes" (or "none"). Plain, short English.
7. Keep things performant (the user found a continuous camera zoom-out laggy). Shared helper for cinematic zooms: `scripts/Camera/camera_reveal.gd` (`CameraReveal.play(host, player, focus, zoom_factor, ...)`), a one-shot temporary camera; use it, do not write another.
8. Assets: an extra free asset pack (caves / forest / night / swamp top-down vector art: stones, bushes, decor, roads, trees, lakes) is unpacked at `C:\Users\corvo\AppData\Local\Temp\claude\409917ad99cfe4fc\b4732c7d-09ff-4db0-9c5c-0ef08dc32429\scratchpad\wt_assets\x\topdown vector\` (PNG subfolders). Copy what you use into `ECHO/assets/images/<subfolder>/` (do not reference the temp path from the game).
9. Finish by running the suites, then reply with: what you did, test results (numbers), anything left undone or risky, and the path of your change log.

## Playtest findings (8 testers, 1-7 scale) that motivate this work
Lowest: "objectives were clear" 4.1, "I know what to do at each step" 4.5, "controls were clear" 4.6, "I felt good at it" 4.6. Highest: visual style 6.6, enjoyed it 6.5. Testers did not know whether they failed or succeeded an interaction; all of them tried to dash into the water at the long-ping blob; most interactions were on the left so they rarely explored the right side.

## Fixed contracts between workers (do not change these without saying so)
- Hub ("The Spring") is centred at (0,0). Its SOUTH entrance mouth is at **Vector2(0, 1150)**: the hub floor reaches it with a corridor-width opening, and the tutorial's dark passage arrives there from the south. Areas (west/north/east) must stay out of y > 1250 for |x| < 3500; the tutorial lives south of y = 1150.
- K sits at `GameWorld.K_REST` (currently (0,-150)), radius about 230 (much bigger than every vassal). Vassals end up with radius about 90-110 (bigger than now, never bigger than K).
- Vassal chamber reveal: when the player first enters a vassal's chamber, the vassal script itself calls `CameraReveal.play(...)` with a small zoom (about 0.6). K's Spring reveal is stronger (about 0.45).
- The `campaign_clearing()` entry in `WorldLayout.regions()` keeps calling `DemoLayout.campaign_clearing()`; the tutorial worker makes that function delegate to its own new layout file.
