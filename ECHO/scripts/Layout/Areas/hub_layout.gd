extends RefCounted


static func region() -> Dictionary:
	return {
		"name": "hub", "title": "The Spring", "floor_color": Color(0.33, 0.30, 0.38),
		"flora": [Color(0.75, 0.6, 0.9), Color(0.6, 0.8, 0.85), Color(0.9, 0.85, 0.6)],
		"rooms": [
			[Vector2(0, 0), 970, 830, 0.07, 11],
			[Vector2(0, -690), 330, 270, 0.13, 12],
			[Vector2(-860, 0), 290, 330, 0.13, 13],
			[Vector2(860, 0), 290, 330, 0.13, 14],
			[Vector2(0, 730), 340, 250, 0.12, 15],
		],
		"corridors": [[[Vector2(0, 850), Vector2(0, 1150)], 230]],
		"rocks": [
			[Vector2(-590, -440), 55, 101], [Vector2(590, -430), 50, 102],
			[Vector2(-610, 435), 50, 103], [Vector2(580, 475), 58, 104],
		],
		"ridges": [],
		"sites": [],
		"markers": {
			"center": Vector2.ZERO, "south_mouth": Vector2(0, 1150),
			"from_clearing": Vector2(0, 935), "test_start": Vector2(0, 520),
			"k_fragment_0": Vector2(-560, -260), "k_fragment_1": Vector2(560, -240),
			"k_fragment_2": Vector2(-520, 300), "k_fragment_3": Vector2(540, 320),
		},
	}
