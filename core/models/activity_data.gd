class_name ActivityData
extends RefCounted
## Something planned on the timetable: a name in a category, on a day,
## maybe for a project and maybe repeating. A repeating activity is kept
## once, as its rule; each day's chip is worked out from it (see
## docs/adr/0001-repeating-activities-are-rules.md). Days taken out of the
## rule on their own ("this day only") are in `skipped`.

## How it repeats: "never", "daily", "weekdays" (Monday to Friday),
## "weekly" (the same weekday as `day`) or "custom" (the `weekdays` picked).
const REPEATS := ["never", "daily", "weekdays", "weekly", "custom"]

var id: String = ""
var name: String = ""
var category_id: String = ""
## "" when it isn't for a project.
var project_id: String = ""
## The local day (Stats.local_day) it's on, or first on when it repeats.
var day: int = 0
var repeat: String = "never"
## For "custom": the days of the week it's on, 0 Monday to 6 Sunday.
var weekdays: Array[int] = []
## The last day it repeats on, or 0 to repeat for ever.
var until_day: int = 0
## Minutes of focus aimed for on each of its days; 0 for none. Only for
## an activity that's for a project.
var target_minutes: int = 0
## Days the rule would put it on that it isn't (taken out one by one).
var skipped: Array[int] = []
## When it was made, so activities on the same day keep a steady order.
var created_unix: int = 0


func repeats() -> bool:
	return repeat != "never"


## Whether it's on local day `d`.
func occurs_on(d: int) -> bool:
	if d < day or (until_day > 0 and d > until_day) or d in skipped:
		return false
	match repeat:
		"daily":
			return true
		"weekdays":
			return Stats.weekday(d) < 5
		"weekly":
			return Stats.weekday(d) == Stats.weekday(day)
		"custom":
			return Stats.weekday(d) in weekdays
		_:
			return d == day


## The first day it's on at or after `d`, or -1 if it's never on again.
func next_on(d: int) -> int:
	var at := maxi(d, day)
	# Any rule comes round within a week, give or take skipped days.
	var last := at + 400 if until_day == 0 else mini(until_day, at + 400)
	while at <= last:
		if occurs_on(at):
			return at
		at += 1
	return -1


func copy() -> ActivityData:
	return from_dict(to_dict())


func to_dict() -> Dictionary:
	return {
		"id": id,
		"name": name,
		"category_id": category_id,
		"project_id": project_id,
		"day": day,
		"repeat": repeat,
		"weekdays": weekdays,
		"until_day": until_day,
		"target_minutes": target_minutes,
		"skipped": skipped,
		"created_unix": created_unix,
	}


static func from_dict(d: Dictionary) -> ActivityData:
	var a := ActivityData.new()
	a.id = str(d.get("id", ""))
	a.name = str(d.get("name", ""))
	a.category_id = str(d.get("category_id", ""))
	a.project_id = str(d.get("project_id", ""))
	a.day = int(d.get("day", 0))
	a.repeat = str(d.get("repeat", "never"))
	if not a.repeat in REPEATS:
		a.repeat = "never"
	for w in d.get("weekdays", []):
		if int(w) >= 0 and int(w) <= 6 and not int(w) in a.weekdays:
			a.weekdays.append(int(w))
	a.weekdays.sort()
	a.until_day = int(d.get("until_day", 0))
	a.target_minutes = maxi(0, int(d.get("target_minutes", 0)))
	for s in d.get("skipped", []):
		a.skipped.append(int(s))
	a.created_unix = int(d.get("created_unix", 0))
	return a
