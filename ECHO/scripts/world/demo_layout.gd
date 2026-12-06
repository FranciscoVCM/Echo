class_name DemoLayout
extends RefCounted
## A compact, connected showcase map for the demo interactions.

## Vassal B's hall lies south of the dark caves.
const VASSAL_B_CENTER := Vector2(-1420.0, 2850.0)

const CAMPAIGN_OFFSET := Vector2(0.0, 2300.0)

static func regions() -> Array:
	return [main_areas(), spawn()]

static func main_areas(include_boss: bool = true) -> Dictionary:
	var region := {
		"name": "demo",
		"floor_color": Color(0.29, 0.34, 0.37),
		"dark_zones": [
			WorldGeometry.noisy_ellipse(Vector2(-1450.0, 1510.0), 700.0, 490.0, 0.08, 3130, 48),
			WorldGeometry.noisy_ellipse(Vector2(-720.0, 1570.0), 210.0, 190.0, 0.08, 3131, 40),
		],
		"rooms": [
			[Vector2.ZERO, 920.0, 700.0, 0.12, 3101],
			[Vector2(-1000.0, -700.0), 470.0, 380.0, 0.14, 3102],
			[Vector2(0.0, -900.0), 480.0, 330.0, 0.13, 3103],
			[Vector2(1000.0, -700.0), 470.0, 380.0, 0.13, 3104],
			[Vector2(-1000.0, 700.0), 470.0, 380.0, 0.13, 3105],
			[Vector2(-1340.0, 1510.0), 500.0, 420.0, 0.10, 3106],
			[Vector2(-1840.0, 1260.0), 230.0, 190.0, 0.13, 3112],
			[Vector2(-720.0, 1570.0), 140.0, 150.0, 0.12, 3115],
			[Vector2(1275.0, 0.0), 300.0, 220.0, 0.12, 3107],
			[Vector2(1250.0, 1080.0), 760.0, 530.0, 0.14, 3108],
			# West nook: the blob that only lets you near if you come slowly (Shift).
			[Vector2(-1520.0, 0.0), 310.0, 250.0, 0.13, 3161],
		],
		"corridors": [
			[[Vector2(-660.0, -500.0), Vector2(-810.0, -600.0)], 190.0],
			[[Vector2(0.0, -350.0), Vector2(0.0, -570.0)], 190.0],
			[[Vector2(660.0, -500.0), Vector2(810.0, -600.0)], 190.0],
			[[Vector2(-660.0, 500.0), Vector2(-810.0, 600.0)], 190.0],
			[[Vector2(-1030.0, 900.0), Vector2(-1110.0, 965.0), Vector2(-1090.0, 1035.0), Vector2(-1210.0, 1105.0)], 145.0],
			[[Vector2(-1680.0, 1270.0), Vector2(-1600.0, 1320.0), Vector2(-1550.0, 1400.0), Vector2(-1480.0, 1450.0)], 135.0],
			[[Vector2(-925.0, 1480.0), Vector2(-850.0, 1510.0), Vector2(-800.0, 1570.0)], 105.0],
			[[Vector2(450.0, 0.0), Vector2(710.0, 0.0), Vector2(1000.0, 0.0)], 180.0],
			[[Vector2(1250.0, 480.0), Vector2(1250.0, 700.0)], 200.0],
			[[Vector2(670.0, 450.0), Vector2(900.0, 730.0)], 190.0],
			[[Vector2(-860.0, 20.0), Vector2(-1050.0, -10.0), Vector2(-1250.0, 10.0)], 170.0],

		],
		"rocks": [
			[Vector2(-280.0, -100.0), 74.0, 3110],
			[Vector2(280.0, 150.0), 48.0, 3111],
			[Vector2(475.0, -245.0), 54.0, 3117],
			[Vector2(620.0, 310.0), 44.0, 3118],
			[Vector2(-545.0, 270.0), 48.0, 3119],
			[Vector2(-760.0, -485.0), 42.0, 3120],
			[Vector2(540.0, -500.0), 50.0, 3121],
			[Vector2(-1080.0, -800.0), 52.0, 3122],
			[Vector2(1080.0, -810.0), 58.0, 3113],
			[Vector2(-1120.0, 820.0), 48.0, 3114],
			[Vector2(-1360.0, 1440.0), 72.0, 3132],
			[Vector2(-1260.0, 1665.0), 54.0, 3133],
			[Vector2(-1580.0, 1585.0), 62.0, 3134],
			[Vector2(-1710.0, 1190.0), 45.0, 3135],
			[Vector2(-1120.0, 1430.0), 48.0, 3136],
			[Vector2(-1450.0, 1760.0), 46.0, 3137],
			[Vector2(-1790.0, 1400.0), 42.0, 3138],

			[Vector2(150.0, 500.0), 42.0, 3140],
			[Vector2(-1640.0, -110.0), 40.0, 3166],
		],
		"ridges": [
			# Short contour pairs frame the demo's current barrier and note alcove.
			[[Vector2(920.0, -90.0), Vector2(1000.0, -90.0)], 28.0],
			[[Vector2(920.0, 90.0), Vector2(1000.0, 90.0)], 28.0],
			[[Vector2(-170.0, -970.0), Vector2(-90.0, -970.0)], 22.0],
		],
		"pools": [[Vector2(1250.0, 1080.0), 430.0, 340.0, 3116]],
		"currents": [[Vector2(2090.0, 1270.0), Vector2(200.0, 100.0), Vector2(0.8572, 0.5950)]],
		"markers": {
			"start": Vector2(3200.0, 1100.0),
			"connection": Vector2(-1000.0, -700.0),
			"shy": Vector2(1000.0, -700.0),
			"follow": Vector2(-1000.0, 700.0),
			"guide": Vector2(-1250.0, 1360.0),
			"guide_destination": Vector2(-1100.0, 900.0),
			"simon": Vector2(0.0, -900.0),
			"dash": Vector2(1275.0, 0.0),
			"long_ping": Vector2(1250.0, 1080.0),
			"same_wave_angle": Vector2(-65.0, -330.0),
			"calm_approach": Vector2(-1560.0, 40.0),
			"vassal_b": VASSAL_B_CENTER,
		},
	}


	if include_boss:
		region["rooms"].append([VASSAL_B_CENTER, 860.0, 600.0, 0.10, 3160])
		region["corridors"].append([[Vector2(-1360.0, 1880.0), Vector2(-1420.0, 2010.0), Vector2(-1390.0, 2160.0), Vector2(-1400.0, 2260.0)], 180.0])
		region["rocks"].append([VASSAL_B_CENTER + Vector2(-620.0, -150.0), 70.0, 3162])
		region["rocks"].append([VASSAL_B_CENTER + Vector2(560.0, 260.0), 84.0, 3163])
		region["rocks"].append([VASSAL_B_CENTER + Vector2(380.0, -380.0), 56.0, 3164])
		region["rocks"].append([VASSAL_B_CENTER + Vector2(-450.0, 380.0), 60.0, 3165])
	return region


static func campaign_clearing() -> Dictionary:
	var region := main_areas(false)
	var entrance := spawn()
	region["name"] = "clearing"
	region["title"] = "The Clearing"
	region["sites"] = []
	region["flora"] = [Color(0.5, 0.85, 0.55), Color(0.85, 0.9, 0.5), Color(0.55, 0.8, 0.9)]
	region["rooms"].append_array(entrance["rooms"])
	region["corridors"].append_array(entrance["corridors"])
	for key in ["rooms", "rocks", "pools", "currents"]:
		for item in region[key]:
			item[0] += CAMPAIGN_OFFSET
	for key in ["corridors", "ridges"]:
		for line in region[key]:
			for index in range(line[0].size()):
				line[0][index] += CAMPAIGN_OFFSET
	for zone_index in range(region["dark_zones"].size()):
		var zone: PackedVector2Array = region["dark_zones"][zone_index]
		for point_index in range(zone.size()):
			zone[point_index] += CAMPAIGN_OFFSET
		region["dark_zones"][zone_index] = zone
	for key in region["markers"]:
		region["markers"][key] += CAMPAIGN_OFFSET
	region["markers"].erase("vassal_b")
	region["markers"]["gate"] = Vector2(0.0, 920.0)
	region["corridors"].append([[Vector2(0.0, 1260.0), Vector2(0.0, 600.0)], 190.0])
	return region


static func spawn() ->Dictionary:
	return {
		"name": "demo",
		"floor_color": Color(0.29, 0.34, 0.37),
		"dark_zones": [

		],
		"rooms": [
			[Vector2(3200.0, 1100.0), 250.0, 200.0, 0.13, 3154],
		],
		"corridors": [
			[[Vector2(2000.0, 1200.0), Vector2(2500.0, 1500.0),Vector2(3200.0, 1300.0)], 180.0],
		],
		"rocks": [
			
		],
		"ridges": [

		],
		# "currents": [[Vector2(955.0, 0.0), Vector2(180.0, 100.0), Vector2.LEFT]],
	}
