extends RefCounted


static func region() -> Dictionary:
	return {
		"name": "vista", "title": "Caves of Sight", "floor_color": Color(0.50, 0.42, 0.14),
		"dark_region": true,
		"flora": [Color(0.95, 0.85, 0.4), Color(0.9, 0.7, 0.3), Color(0.8, 0.9, 0.6)],
		"rooms": [
			[Vector2(-1850, 0), 425, 345, 0.15, 31],
			[Vector2(-2220, -625), 430, 307, 0.18, 32],
			[Vector2(-2210, 640), 432, 315, 0.18, 33],
			[Vector2(-2880, 0), 590, 480, 0.12, 34],
			[Vector2(-3000, -830), 365, 320, 0.2, 35],
			[Vector2(-3010, 830), 370, 325, 0.2, 36],
			[Vector2(-2530, -1010), 185, 165, 0.2, 37],
			[Vector2(-1650, 850), 190, 185, 0.2, 38],
			[Vector2(-3730, 0), 310, 260, 0.18, 39],
			[Vector2(-5050, 0), 990, 955, 0.10, 40],  # Y chamber
			[Vector2(-3980, 1015), 325, 280, 0.14, 81],
			[Vector2(-3980, -1015), 325, 280, 0.14, 84],
		],
		"corridors": [
			[[Vector2(-1040, 0), Vector2(-1370, 0), Vector2(-1720, 0)], 245],
			[[Vector2(-1880, -225), Vector2(-2010, -365), Vector2(-2130, -500)], 190],
			[[Vector2(-1870, 225), Vector2(-2000, 370), Vector2(-2120, 500)], 190],
			[[Vector2(-2210, 0), Vector2(-2320, 30), Vector2(-2450, 0)], 230],
			[[Vector2(-2510, -660), Vector2(-2650, -740), Vector2(-2800, -785)], 180],
			[[Vector2(-2880, -415), Vector2(-2930, -535), Vector2(-2980, -640)], 180],
			[[Vector2(-2510, 670), Vector2(-2670, 760), Vector2(-2800, 800)], 180],
			[[Vector2(-2900, 425), Vector2(-2940, 545), Vector2(-2980, 640)], 180],
			[[Vector2(-2340, -810), Vector2(-2420, -910), Vector2(-2530, -1010)], 145],
			[[Vector2(-1920, 740), Vector2(-1800, 805), Vector2(-1680, 850)], 145],
			[[Vector2(-3370, 0), Vector2(-3510, 20), Vector2(-3670, 0)], 200],
			[[Vector2(-3980, 0), Vector2(-4220, 15), Vector2(-4470, 0)], 230],
			[[Vector2(-3300, 880), Vector2(-3580, 940), Vector2(-3800, 1000)], 180],
			[[Vector2(-3300, -880), Vector2(-3580, -940), Vector2(-3800, -1000)], 180],
		],
		"rocks": [
			[Vector2(-2820, 10), 70, 301], [Vector2(-2600, -220), 45, 302], [Vector2(-3060, 260), 50, 303],
			[Vector2(-2120, -620), 55, 304], [Vector2(-2240, 700), 48, 305], [Vector2(-1760, -190), 40, 306],
			[Vector2(-2980, -880), 50, 307],
			[Vector2(-5350, -590), 66, 309], [Vector2(-4770, 470), 58, 310], [Vector2(-5700, 490), 60, 311],
		],
		"ridges": [
			[[Vector2(-3080, -240), Vector2(-2900, -280), Vector2(-2700, -180)], 48],
			[[Vector2(-3040, 160), Vector2(-2840, 250), Vector2(-2640, 200)], 48],
			[[Vector2(-2300, 520), Vector2(-2160, 470), Vector2(-2020, 540)], 40],
		],
		"pools": [[Vector2(-2980, 860), 190, 140, 312]],
		"sites": [
			[Vector2(-1500, -30), 0, "ping_guidance"],
			[Vector2(-1830, 155), 130], [Vector2(-2010, -105), 100],
			[Vector2(-2280, -575), 125], [Vector2(-2350, 660), 130],
			[Vector2(-2630, -32), 135], [Vector2(-2670, 345), 100],
			[Vector2(-3180, -695), 105], [Vector2(-3220, 720), 100],
			[Vector2(-1680, 850), 90], [Vector2(-3690, 130), 100], [Vector2(-3780, -125), 110],
			[Vector2(-4020, 1020), 180], [Vector2(-4020, -1020), 180],
			# No sites inside Y's chamber: the boss room stays clear.
		],
		"markers": {
			"entry": Vector2(-1260, 0), "guide_destination": Vector2(-860, 0),
			"vassal": Vector2(-5050, 0), "vassal_gate": Vector2(-4110, 0),
			"spark_0": Vector2(-5780, -225), "spark_1": Vector2(-4800, -335), "spark_2": Vector2(-5280, 550),
			"y_anchor_0": Vector2(-5720, -25), "y_anchor_1": Vector2(-5200, -510),
			"y_anchor_2": Vector2(-4950, 420), "y_anchor_3": Vector2(-5600, 350),
		},
	}
