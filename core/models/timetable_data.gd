class_name TimetableData
extends RefCounted
## Everything on the timetable that gets saved: the categories (top to
## bottom), the activities, and per activity per day whether it was ticked
## off by hand and how full its bar was when you last saw it (so the next
## visit can animate from there). Keys for a day of an activity are
## "<activity id>@<local day>" (see key()).

## The categories a new timetable starts with, top to bottom.
const STARTERS := [
	["coursework", "#4d84c4"], ["revision", "#7c62c9"], ["events", "#c45b7d"], ["exercise", "#3aa39a"],
]
const MAX_CATEGORIES := 6

var categories: Array[CategoryData] = []
var activities: Array[ActivityData] = []
## key -> true for days ticked off by hand.
var done: Dictionary = {}
## key -> how full its bar was last shown (0..1).
var seen: Dictionary = {}
## False until the starter categories have been made (once per account).
var set_up := false


static func key(activity_id: String, day: int) -> String:
	return "%s@%d" % [activity_id, day]


func category(id: String) -> CategoryData:
	for c in categories:
		if c.id == id:
			return c
	return null


func activity(id: String) -> ActivityData:
	for a in activities:
		if a.id == id:
			return a
	return null


## The category a project's activities go in by default, or null.
func category_for_project(project_id: String) -> CategoryData:
	if project_id == "":
		return null
	for c in categories:
		if project_id in c.projects:
			return c
	return null


func to_dict() -> Dictionary:
	return {
		"set_up": set_up,
		"categories": categories.map(func(c): return c.to_dict()),
		"activities": activities.map(func(a): return a.to_dict()),
		"done": done,
		"seen": seen,
	}


static func from_dict(d: Dictionary) -> TimetableData:
	var t := TimetableData.new()
	t.set_up = bool(d.get("set_up", false))
	for c in d.get("categories", []):
		if c is Dictionary:
			t.categories.append(CategoryData.from_dict(c))
	for a in d.get("activities", []):
		if a is Dictionary:
			t.activities.append(ActivityData.from_dict(a))
	var got_done = d.get("done", {})
	if got_done is Dictionary:
		for k in got_done:
			if bool(got_done[k]):
				t.done[str(k)] = true
	var got_seen = d.get("seen", {})
	if got_seen is Dictionary:
		for k in got_seen:
			t.seen[str(k)] = clampf(float(got_seen[k]), 0.0, 1.0)
	return t
