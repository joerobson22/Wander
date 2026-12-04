class_name CategoryButton
extends Button
## An ongoing project's category, beside its deadline on the Projects
## screen: the timetable's three-line category icon in a circle. Without a
## category it looks like the deadline's empty circle; once the project is
## in one, the circle fills with that category's colour. Tapping it picks
## the category (edit()), the same timetable band the project's activities
## land in by default.

const SIZE := 42.0
const PHONE_SIZE := 36.0

var project_id := ""
var _colour := Color.TRANSPARENT
var _shade := 0.0


func _init(p: ProjectData, across: float = SIZE) -> void:
	project_id = p.id
	flat = true
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Cursor.HOVER
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	custom_minimum_size = Vector2(across, across)
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	var c := App.state.timetable.category_for_project(p.id)
	if c:
		_colour = c.colour
		accessibility_name = Text.t("project.category_change", {"project": p.name, "category": c.name})
	else:
		accessibility_name = Text.t("project.category_add", {"project": p.name})
	mouse_entered.connect(_shade_to.bind(1.0))
	mouse_exited.connect(_shade_to.bind(0.0))
	pressed.connect(func(): edit(project_id))


## The popup: "Assign to category" (or "Change category" once it has one)
## over the timetable's categories as chips in their colours, the current
## one filled in. Tapping one puts the project in it; tapping the current
## one again, or the button under them, takes it out.
static func edit(id: String) -> Modal:
	var p := App.state.project(id)
	if p == null:
		return null
	App.set_up_timetable()
	var t := App.state.timetable
	var current := t.category_for_project(id)
	var m := Modal.open(400)
	m.header.add_child(m.heading_row(Text.t("project.category_change_title" if current else "project.category_assign_title")))
	if t.categories.is_empty():
		m.body.add_child(UI.para(Text.t("project.category_none")))
		return m
	var options := t.categories.map(func(c: CategoryData): return [c.id, c.name, c.colour])
	var chips := ChoicePills.new(options, current.id if current else "")
	chips.chosen.connect(func(category_id: String):
		m.close()
		if current and category_id == current.id:
			_assign(p, "")
		else:
			_assign(p, category_id))
	m.body.add_child(chips)
	if current:
		var out := UI.button(Text.t("project.category_remove", {"category": current.name}), func():
			m.close()
			_assign(p, ""), "quiet")
		m.footer.add_child(out)
	return m


static func _assign(p: ProjectData, category_id: String) -> void:
	App.set_project_category(p.id, category_id)
	var c := App.state.timetable.category(category_id)
	if c:
		Toast.show_text(Text.t("project.category_set", {"project": p.name, "category": c.name}), "category")
	else:
		Toast.show_text(Text.t("project.category_removed", {"project": p.name}), "category")


func _shade_to(v: float) -> void:
	Motion.method(self, "shade", func(x: float):
		_shade = x
		queue_redraw(), _shade, v, Motion.FAST)


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5 - 1.5
	var px := int(r * 0.95)
	if _colour.a > 0.0:
		var fill := _colour.darkened(0.12 * _shade)
		draw_circle(c, r, fill, true, -1.0, true)
		draw_arc(c, r, 0, TAU, 40, _colour.darkened(0.25), 2.0, true)
		draw_texture(Icons.texture("category", px, UI.ON_COLOUR), c - Vector2(px, px) * 0.5)
		return
	# No category: the same empty circle as a project with no deadline.
	draw_circle(c, r, UI.SURFACE_SOFT.lerp(UI.ACCENT_SOFT, _shade), true, -1.0, true)
	draw_arc(c, r, 0, TAU, 40, UI.LINE.lerp(UI.ACCENT, _shade), 2.0, true)
	draw_texture(Icons.texture("category", px, UI.INK_SOFT), c - Vector2(px, px) * 0.5, Color(1, 1, 1, 1.0 - _shade))
	draw_texture(Icons.texture("category", px, UI.ACCENT), c - Vector2(px, px) * 0.5, Color(1, 1, 1, _shade))
