class_name ClearingLayout
extends RefCounted
## Campaign Clearing in world coordinates. Its only exit is the Spring's south mouth.

const START := Vector2(0, 3400)
const MELODY := Vector2(-175, 3210)
const CONNECTION := Vector2(-700, 2860)
const NERVOUS := Vector2(670, 3250)
const LONG_PING := Vector2(930, 2660)
const CURRENT := Vector2(0, 2540)
const SPRING_MOUTH := Vector2(0, 1150)
const DARK_WIDTH := 240.0
const DARK_PATH := [
	Vector2(0, 2270), Vector2(-120, 2090), Vector2(-165, 1870),
	Vector2(-90, 1650), Vector2(0, 1450), SPRING_MOUTH,
]


static func region() -> Dictionary:
	return {
		"name": "clearing", "title": "The Clearing",
		"floor_color": Color(0.29, 0.34, 0.37),
		"flora": [Color(0.5, 0.85, 0.55), Color(0.85, 0.9, 0.5), Color(0.55, 0.8, 0.9)],
		"rooms": [
			[Vector2(0, 3240), 355.0, 300.0, 0.10, 4101],
			[CONNECTION, 355.0, 240.0, 0.11, 4102],
			# Wider, and without the rock that used to corner the nervous blob.
			[NERVOUS, 345.0, 232.0, 0.10, 4103],
			[Vector2(800, 2660), 510.0, 350.0, 0.08, 4104],
			[CURRENT, 440.0, 225.0, 0.08, 4105],
		],
		"corridors": [
			[[Vector2(110, 3090), Vector2(245, 2915), Vector2(200, 2640)], 200.0],
			[[Vector2(-265, 3120), Vector2(-440, 2990), CONNECTION], 185.0],
			[[Vector2(265, 3310), Vector2(450, 3310), NERVOUS], 180.0],
			[[Vector2(310, 2555), Vector2(460, 2610), Vector2(570, 2660)], 190.0],
			[[Vector2(-220, 2440), Vector2(-140, 2345), DARK_PATH[0]], 195.0],
			[DARK_PATH, DARK_WIDTH],
		],
		"dark_zones": _passage_darkness(),
		"rocks": [
			[Vector2(-260, 3400), 38.0, 4110],
			[Vector2(-850, 2980), 45.0, 4111],
			[Vector2(485, 2795), 35.0, 4113],
			[Vector2(-170, 2145), 27.0, 4114],
			[Vector2(-248, 1880), 35.0, 4115],
			[Vector2(-8, 1675), 38.0, 4116],
			[Vector2(-75, 1355), 29.0, 4117],
		],
		"pools": [[LONG_PING, 284.0, 273.0, 4118]],
		"currents": [[CURRENT, Vector2(264, 100), Vector2.RIGHT]],
		"sites": [],
		"markers": {"start": START},
	}


static func _passage_darkness() -> Array:
	# Follow the exact path used for the floor, with a small margin for contour simplification.
	var shape := Geometry2D.offset_polyline(WorldGeometry.smooth_polyline(DARK_PATH),
		DARK_WIDTH * 0.5 + 6.0, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND)
	# The rounded floor overlaps the Spring's mouth to weld the two floor contours.
	# Darkness ends at the mouth, where the passage opens into the Spring.
	var clearing_side := PackedVector2Array([
		Vector2(-400, SPRING_MOUTH.y), Vector2(400, SPRING_MOUTH.y),
		Vector2(400, 2500), Vector2(-400, 2500),
	])
	return Geometry2D.intersect_polygons(shape[0], clearing_side)
