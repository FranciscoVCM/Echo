extends RefCounted


static func region() -> Dictionary:
	var rocks: Array = [
		[Vector2(-225, -1880), 40, 401], [Vector2(90, -1860), 38, 402],
		[Vector2(270, -1400), 40, 403], [Vector2(-350, -1510), 57, 404],
		[Vector2(-590, -2960), 46, 405], [Vector2(820, -2120), 45, 409],
	]
	for index in range(6):
		var angle := TAU * index / 6.0 + 0.3
		rocks.append([Vector2(0, -2450) + Vector2(cos(angle), sin(angle)) * 230.0, 42, 420 + index])
	return {
		"name": "som", "title": "Echo Valley", "floor_color": Color(0.14, 0.36, 0.44),
		"flora": [Color(0.4, 0.85, 0.95), Color(0.6, 0.95, 0.9), Color(0.5, 0.7, 0.95)],
		"rooms": [
			[Vector2(0, -1660), 680, 365, 0.12, 41],
			[Vector2(-760, -2190), 370, 450, 0.15, 42],
			[Vector2(790, -2190), 400, 450, 0.15, 43],
			[Vector2(0, -2480), 540, 430, 0.1, 44],
			[Vector2(-550, -3170), 380, 360, 0.18, 45],
			[Vector2(560, -3170), 385, 365, 0.18, 46],
			[Vector2(-1020, -1830), 170, 195, 0.18, 47],
			[Vector2(1060, -1830), 185, 195, 0.18, 48],
			[Vector2(0, -5350), 985, 1020, 0.10, 49],  # C chamber
			[Vector2(-980, -3900), 330, 310, 0.16, 82],
			[Vector2(980, -3900), 330, 310, 0.16, 85],
			[Vector2(0, -3890), 350, 370, 0.14, 86],
		],
		"corridors": [
			[[Vector2(0, -830), Vector2(32, -1060), Vector2(0, -1370)], 225],
			[[Vector2(-400, -1800), Vector2(-530, -1930), Vector2(-655, -2040)], 205],
			[[Vector2(400, -1800), Vector2(540, -1930), Vector2(665, -2040)], 205],
			[[Vector2(0, -1930), Vector2(10, -2020), Vector2(0, -2150)], 225],
			[[Vector2(-490, -2330), Vector2(-420, -2360), Vector2(-360, -2400)], 175],
			[[Vector2(490, -2330), Vector2(420, -2360), Vector2(360, -2400)], 175],
			[[Vector2(-260, -2770), Vector2(-350, -2890), Vector2(-450, -3000)], 190],
			[[Vector2(260, -2770), Vector2(350, -2890), Vector2(450, -3000)], 190],
			[[Vector2(-960, -2040), Vector2(-1010, -1950), Vector2(-1020, -1830)], 155],
			[[Vector2(970, -2040), Vector2(1020, -1950), Vector2(1060, -1830)], 155],
			[[Vector2(-465, -3380), Vector2(-305, -3590), Vector2(-190, -3740)], 180],
			[[Vector2(465, -3380), Vector2(305, -3590), Vector2(190, -3740)], 180],
			[[Vector2(-745, -3360), Vector2(-885, -3570), Vector2(-960, -3750)], 175],
			[[Vector2(745, -3360), Vector2(885, -3570), Vector2(960, -3750)], 175],
			[[Vector2(0, -4150), Vector2(-12, -4330), Vector2(0, -4580)], 230],
		],
		"rocks": rocks,
		"ridges": [
			[[Vector2(-1010, -2270), Vector2(-920, -2400), Vector2(-720, -2460)], 44],
			[[Vector2(1080, -2270), Vector2(970, -2400), Vector2(770, -2460)], 44],
			[[Vector2(-890, -2190), Vector2(-830, -2140), Vector2(-770, -2090)], 40],
		],
		"pools": [[Vector2(560, -3060), 180, 140, 413]],
		"sites": [
			[Vector2(345, -1630), 150, "same_wave_angle"],
			[Vector2(-350, -1620), 0, "ping_contrast"],
			[Vector2(-850, -2485), 145], [Vector2(795, -2520), 145],
			[Vector2(-1020, -1800), 85], [Vector2(1070, -1780), 85],
			[Vector2(-290, -2580), 120], [Vector2(295, -2590), 120],
			[Vector2(-530, -3210), 145], [Vector2(585, -3360), 105],
			[Vector2(-980, -3940), 175], [Vector2(980, -3940), 175],
			[Vector2(-145, -3870), 115], [Vector2(145, -3870), 115],
			# No sites inside C's chamber: the boss room stays clear.
		],
		"markers": {
			"entry": Vector2(0, -1300), "vassal": Vector2(0, -5350), "vassal_gate": Vector2(0, -4290),
			"long_ping": Vector2(-340, -1420),
			"stone_0": Vector2(-570, -5420), "stone_1": Vector2(0, -5920), "stone_2": Vector2(570, -5420),
		},
	}
