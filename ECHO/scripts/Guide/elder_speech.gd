class_name ElderSpeech
extends RefCounted
## K's closing speech: the journey, a few numbers, a quiet nudge about the voices still out
## there (never at the top tier, and never saying it would help), then K's sacrifice.
## Tiers come from WorldBloom.tier(): 1 (<25% of the small blobs helped), 2 (25-50%),
## 3 (50-80%), 4 (80%+).

## The nudge: there are voices still waiting. It never says that helping them would change
## anything; the player finds that out. No nudge at tier 4.
const UNHEARD_LINES := {
	1: "Most of the small voices out there are still unheard. Many are waiting for someone to listen.",
	2: "Many small voices are still out there, unresolved, waiting to be heard.",
	3: "A few voices are still out there, waiting in the quiet corners for someone to stop and listen.",
}

## How the burst will feel, by tier.
const BURST_LINES := {
	1: "There is not much colour left in me, but what there is, I give back.",
	2: "What I hold is yours now. Let it fall where the voices are.",
	3: "There is so much colour in me now. Watch where it lands.",
	4: "Every voice is home. I have never held this much colour. Stand back.",
}


## stats: {"helped": int, "total": int, "by_area": {area: [freed, total]}, "pings": int,
##         "play_minutes": int, "scares": int, "gentle": int}
static func lines(level: int, reflection: String, stats: Dictionary = {}) -> Array:
	var tier := clampi(level, 1, 4)
	var result: Array = [
		"Cyan, magenta and yellow. The valley, the forest and the caves. I can hear all three from here again.",
		"When you woke in the Clearing, this world had gone grey. Its voices had stopped listening to one another.",
	]
	result.append_array(_journey(stats))
	if not reflection.is_empty():
		result.append(reflection)
	if UNHEARD_LINES.has(tier):
		result.append(UNHEARD_LINES[tier])
	result.append_array([
		"I am K, the dark ink that gives the other colours their edges.",
		"When the voices went quiet, I drew all the colour into myself to keep it safe. I kept it too long.",
		"The guardians can carry their colour, but the world needs what I took. To truly give it back, I have to let it go. All of it, and me with it.",
		"Do not be sad. Ink is meant to spread.",
		BURST_LINES[tier],
	])
	return result


static func _journey(stats: Dictionary) -> Array:
	if stats.is_empty():
		return []
	var journey: Array = []
	var helped := int(stats.get("helped", 0))
	var total := int(stats.get("total", 0))
	if total > 0:
		journey.append("You helped %d of the %d small voices in this world%s" % [
			helped, total, "." if helped == 0 else ", and each of them remembers you."])
	var by_area: Dictionary = stats.get("by_area", {})
	var parts: Array[String] = []
	for area in ["clearing", "som", "tato", "vista"]:
		if by_area.has(area):
			var pair: Array = by_area[area]
			parts.append("%d of %d in %s" % [int(pair[0]), int(pair[1]), KElder.AREA_NAMES[area]])
	if not parts.is_empty():
		journey.append("That was %s." % ", ".join(parts))
	var pings := int(stats.get("pings", 0))
	var minutes := int(stats.get("play_minutes", 0))
	if pings > 0:
		journey.append("You sent %d Pings into the dark%s." % [pings,
			"" if minutes <= 0 else " over %d minute%s" % [minutes, "" if minutes == 1 else "s"]])
	var gentle := int(stats.get("gentle", 0))
	var scares := int(stats.get("scares", 0))
	if gentle > scares and gentle > 0:
		journey.append("The shy ones still talk about how softly you came close.")
	elif scares > 0:
		journey.append("A few of the nervous ones still jump when they hear footsteps. They have forgiven you.")
	return journey
