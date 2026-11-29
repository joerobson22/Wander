class_name CategoryData
extends RefCounted
## A band of the timetable: a name and a strong colour (its band is a muted
## wash of it), and the projects whose activities land in it by default.

var id: String = ""
var name: String = ""
var colour: Color = Color("#4d84c4")
## The projects that belong here: picking one for an activity moves the
## activity into this category. A project belongs to one category at most.
var projects: Array[String] = []


func to_dict() -> Dictionary:
	return {"id": id, "name": name, "colour": colour.to_html(false), "projects": projects}


static func from_dict(d: Dictionary) -> CategoryData:
	var c := CategoryData.new()
	c.id = str(d.get("id", ""))
	c.name = str(d.get("name", ""))
	var hex := str(d.get("colour", ""))
	if Color.html_is_valid(hex):
		c.colour = Color(hex)
	for p in d.get("projects", []):
		c.projects.append(str(p))
	return c
