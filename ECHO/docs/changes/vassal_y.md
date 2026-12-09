# Vassal Y — The Lantern

1. **Glimpses.** Follow the yellow flashes and chimes. Reach Y three times as it darts between perches, leaving patches of light behind.
2. **Scattered sparks.** Three coloured sparks drift through the cave and shy away from fast approaches. Match each spark's colour with a Ping to call it back into orbit around Y.
3. **Hold the light.** Dispel eight incoming shadow wisps with yellow Pings. Wisps that reach Y drain the lantern. If the light goes out, the wisps retreat and the defence restarts with all three sparks in place.

## Files

- `scripts/Echos/Vassals/VassalY/vassal_y.gd` runs the three phases, checks live Ping wavefronts against moving targets, and keeps restores and debug completion on the existing campaign path. Y has a 98 px radius and a one-shot chamber reveal.
- `tests/vassal_y_tests.gd`, `tests/vassal_y_tests.gd.uid`, and `tests/vassal_y_tests.tscn` exercise the chamber reveal, phase transitions, rejected notes, wisp retreat and retry, and freed save restore with real Pings.
- `tests/world_tests.gd` updates `_test_sight_guardian()` to free Y through the new encounter.
- `docs/changes/vassal_y.md` records the encounter and integration changes.

## game_world.gd changes

- `_update_theme()` forwards Y's current body, spark, and wisp lights to the existing fog.
- `on_vassal_completed()` keeps Y's save and colour burst and omits the completion banner for Y.
