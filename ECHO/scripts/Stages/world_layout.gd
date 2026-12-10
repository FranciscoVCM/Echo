class_name WorldLayout
extends RefCounted
## Hand-designed world layout as data (edit freely; coordinates are in pixels).
##
## Each region:
##   rooms     [center, radius_x, radius_y, wobble 0..0.3, seed]   organic blobby spaces
##   corridors [[points...], width]                                 curved passages
##   rocks     [center, radius, seed]                               solid obstacles
##   ridges    [[points...], thickness]                             curved solid walls (maze-like bits)
##   dark_region true                                                 marks all of a region as dark for shared FOV/interactions
##   dark_zones [polygons...]                                         marks smaller dark zones within a region
##   sites     [center, radius, optional reserved pattern]                                     where PCG places encounters
##   markers   name -> position                                     hand-placed content anchors
##
## Corridors may form loops between rooms on purpose: big explorable spaces with alcoves,
## never a single path with dead ends.


## Bump when area positions change (old saves then regenerate their areas).
const LAYOUT_VERSION := 4

const HUB_LAYOUT := preload("res://scripts/Stages/Areas/Hub/hub_layout.gd")
const VISTA_LAYOUT := preload("res://scripts/Stages/Areas/Vista/vista_layout.gd")
const SOM_LAYOUT := preload("res://scripts/Stages/Areas/Som/som_layout.gd")
const TATO_LAYOUT := preload("res://scripts/Stages/Areas/Tato/tato_layout.gd")


static func regions() -> Array:
	# Areas follow the CMY order around the hub: C (Vale) west, M (Bosque) north,
	# Y (Grutas) east. They were authored elsewhere and are moved by these transforms.
	return [
		HUB_LAYOUT.region(),
		DemoLayout.campaign_clearing(),
		_transform(VISTA_LAYOUT.region(), "vista"),
		_transform(SOM_LAYOUT.region(), "som"),
		_transform(TATO_LAYOUT.region(), "tato"),
	]


## Where each area was authored -> where it sits now.
##   vista: authored west, mirrored to the east      (x, y) -> (-x, y)
##   som:   authored north, turned to the west       (x, y) -> (y, -x)
##   tato:  authored east, turned to the north       (x, y) -> (y, -x)
static func transform_point(area: String, p: Vector2) -> Vector2:
	match area:
		"vista":
			return Vector2(-p.x, p.y)
		"som", "tato":
			return Vector2(p.y, -p.x)
	return p


static func _swaps_axes(area: String) -> bool:
	return area == "som" or area == "tato"


static func _transform(region: Dictionary, area: String) -> Dictionary:
	var swap := _swaps_axes(area)
	var rooms: Array = []
	for room in region.get("rooms", []):
		rooms.append([transform_point(area, room[0]), room[2] if swap else room[1], room[1] if swap else room[2], room[3], room[4]])
	region["rooms"] = rooms
	for key in ["corridors", "ridges"]:
		var lines: Array = []
		for line in region.get(key, []):
			var points: Array = []
			for point in line[0]:
				points.append(transform_point(area, point))
			lines.append([points, line[1]])
		region[key] = lines
	var rocks: Array = []
	for rock in region.get("rocks", []):
		rocks.append([transform_point(area, rock[0]), rock[1], rock[2]])
	region["rocks"] = rocks
	var pools: Array = []
	for pool in region.get("pools", []):
		pools.append([transform_point(area, pool[0]), pool[2] if swap else pool[1], pool[1] if swap else pool[2], pool[3]])
	region["pools"] = pools
	var currents: Array = []
	for current in region.get("currents", []):
		var direction: Vector2 = transform_point(area, current[2])
		currents.append([transform_point(area, current[0]), current[1], direction])
	region["currents"] = currents
	var sites: Array = []
	for site in region.get("sites", []):
		var transformed: Array = site.duplicate()
		transformed[0] = transform_point(area, site[0])
		sites.append(transformed)
	region["sites"] = sites
	var markers := {}
	for name in region.get("markers", {}):
		markers[name] = transform_point(area, region["markers"][name])
	region["markers"] = markers
	return region
