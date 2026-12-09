extends RefCounted


static func region() -> Dictionary:
	var rooms: Array = [
		[Vector2(1850, 0), 430, 345, 0.15, 51],
		[Vector2(2260, -660), 455, 345, 0.18, 52],
		[Vector2(2260, 660), 455, 345, 0.18, 53],
		[Vector2(2900, 0), 565, 485, 0.12, 54],
		[Vector2(3220, -810), 370, 330, 0.2, 55],
		[Vector2(3220, 810), 370, 330, 0.2, 56],
		[Vector2(1980, -1100), 205, 190, 0.2, 57],
		[Vector2(1980, 1100), 205, 190, 0.2, 58],
		[Vector2(4650, 0), 1240, 965, 0.10, 59],  # M chamber
		[Vector2(3920, 1170), 470, 370, 0.16, 83],
		[Vector2(3920, -1170), 470, 370, 0.16, 87],
	]
	var invitation_route := [
		Vector2(1880, 120), Vector2(1980, 273), Vector2(2070, 402),
		Vector2(2145, 525), Vector2(2245, 605),
	]
	var flower := Vector2(2320, 665)
	var sites: Array = [
		[invitation_route[0], 0, "show_me"],
		[Vector2(1770, -175), 110],
		[Vector2(2110, -620), 155], [Vector2(2390, -720), 140],
		[Vector2(2180, 790), 115], [Vector2(2490, 665), 120],
		# A reserved push: the blob that wants to be nudged onto its dotted pad.
		[Vector2(2680, -120), 155], [Vector2(2900, 125), 150, "push_pad"],
		[Vector2(3340, -660), 105], [Vector2(3430, 740), 90],
		[Vector2(1980, 1110), 88],
		[Vector2(3020, -350), 110], [Vector2(3160, 300), 115],
		[Vector2(3970, 1180), 175], [Vector2(3970, -1180), 175],
		# No sites inside M's chamber: the boss room stays clear.
	]
	# Keep the invitation path and existing advanced encounters free of trunks.
	var keep_clear: Array = [
		[Vector2(3160, -800), 190], [Vector2(3160, 820), 190], [Vector2(2000, -1060), 110],
		[flower, 95],
	]
	for waypoint in invitation_route:
		keep_clear.append([waypoint, 90])
	# Tree trunks: small rocks scattered through the forest rooms, kept away from sites.
	var rocks: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 5150
	for room_index in range(6):
		var room: Array = rooms[room_index]
		var placed := 0
		var attempts := 0
		while placed < 7 and attempts < 80:
			attempts += 1
			var angle := rng.randf() * TAU
			var distance := sqrt(rng.randf()) * 0.85
			var at: Vector2 = room[0] + Vector2(cos(angle) * room[1], sin(angle) * room[2]) * distance
			var clear := true
			for site in sites + keep_clear:
				if at.distance_to(site[0]) < site[1] + 60.0:
					clear = false
			for rock in rocks:
				if at.distance_to(rock[0]) < 120.0:
					clear = false
			if clear:
				rocks.append([at, rng.randf_range(22.0, 36.0), 600 + rocks.size()])
				placed += 1
	return {
		"name": "tato", "title": "Forest of Touch", "floor_color": Color(0.44, 0.18, 0.34),
		"flora": [Color(0.95, 0.5, 0.75), Color(0.85, 0.4, 0.6), Color(0.7, 0.9, 0.55)],
		"rooms": rooms,
		"corridors": [
			[[Vector2(760, 0), Vector2(1080, -35), Vector2(1390, 20), Vector2(1620, 0)], 225],
			[[Vector2(1910, -220), Vector2(2010, -340), Vector2(2100, -450)], 170],
			[[Vector2(1910, 220), Vector2(2010, 340), Vector2(2100, 450)], 170],
			[[Vector2(2150, 0), Vector2(2280, 30), Vector2(2420, 0)], 200],
			[[Vector2(2520, -520), Vector2(2590, -420), Vector2(2660, -330)], 160],
			[[Vector2(2520, 520), Vector2(2590, 420), Vector2(2660, 330)], 160],
			[[Vector2(2620, -720), Vector2(2760, -770), Vector2(2880, -780)], 160],
			[[Vector2(2620, 720), Vector2(2760, 770), Vector2(2880, 780)], 160],
			[[Vector2(3020, -390), Vector2(3060, -470), Vector2(3090, -540)], 150],
			[[Vector2(3020, 390), Vector2(3060, 470), Vector2(3090, 540)], 150],
			[[Vector2(2130, -870), Vector2(2060, -960), Vector2(2000, -1060)], 130],
			[[Vector2(2130, 870), Vector2(2060, 960), Vector2(2000, 1060)], 130],
			[[Vector2(3340, 0), Vector2(3480, 15), Vector2(3650, 0)], 210],
			[[Vector2(3430, 895), Vector2(3590, 995), Vector2(3760, 1120)], 180],
			[[Vector2(3430, -895), Vector2(3590, -995), Vector2(3760, -1120)], 180],
		],
		"rocks": rocks,
		"ridges": [
			[[Vector2(2620, -260), Vector2(2760, -330), Vector2(2900, -300)], 40],
			[[Vector2(2840, 300), Vector2(2980, 330), Vector2(3100, 260)], 40],
		],
		"pools": [[Vector2(3160, 820), 150, 110, 514]],  # gentle lake (advanced challenge)
		# Currents guarding the two alcoves: dash to get in, the flow carries you out.
		"currents": [
			[Vector2(2075, -950), Vector2(200, 110), Vector2(0.56, 0.83)],
			[Vector2(2075, 950), Vector2(200, 110), Vector2(0.56, -0.83)],
		],
		"sites": sites,
		"markers": {
			"entry": Vector2(1440, 0), "vassal": Vector2(5250, 0), "vassal_gate": Vector2(3480, 0),
			"m_anchor_0": Vector2(5350, -365), "m_anchor_1": Vector2(4850, 410), "m_anchor_2": Vector2(5450, 365),
			"invitation_waypoint_0": invitation_route[1], "invitation_waypoint_1": invitation_route[2],
			"invitation_waypoint_2": invitation_route[3], "invitation_waypoint_3": invitation_route[4],
			"invitation_flower": flower,
		},
	}
