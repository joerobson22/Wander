class_name ChoicePills
extends HFlowContainer
## A row of pills to pick from, wrapping onto more lines when there are
## many: the picked one is filled in (in its own colour if it has one, else
## ink), the rest soft. An option can carry a colour, shown as a dot before
## its name. With `multi`, any number can be picked and tapping toggles.
## Used in the timetable's popups (category, project, target, repeat).

signal chosen(id: String)

const HEIGHT := 36

var multi := false
var picked: Array[String] = []
var _options: Array = []  # [[id, label, colour or null], ...]
var _buttons := {}


func _init(options: Array, selected: Variant, many: bool = false) -> void:
	multi = many
	_options = options
	add_theme_constant_override("h_separation", 8)
	add_theme_constant_override("v_separation", 8)
	if selected is Array:
		for id in selected:
			picked.append(str(id))
	elif selected != null and str(selected) != "":
		picked.append(str(selected))
	for o in options:
		var b := Button.new()
		b.text = str(o[1])
		b.custom_minimum_size.y = HEIGHT
		b.add_theme_font_size_override("font_size", 14)
		b.accessibility_name = b.text
		var id := str(o[0])
		b.pressed.connect(func(): _tap(id))
		add_child(b)
		_buttons[id] = b
	_restyle()


## The one picked (single choice), or "".
func value() -> String:
	return picked[0] if not picked.is_empty() else ""


func select(id: String) -> void:
	picked.clear()
	if id != "":
		picked.append(id)
	_restyle()


func _tap(id: String) -> void:
	if multi:
		if id in picked:
			picked.erase(id)
		else:
			picked.append(id)
	else:
		picked.assign([id])
	_restyle()
	chosen.emit(id)


func _restyle() -> void:
	for o in _options:
		var id := str(o[0])
		var b: Button = _buttons[id]
		var on := id in picked
		var colour = o[2] if o.size() > 2 else null
		var fill: Color = (colour if colour is Color else UI.INK) if on else UI.SURFACE_SOFT
		var ink: Color = UI.SURFACE_SOFT if on and not colour is Color else (UI.ON_COLOUR if on else UI.INK)
		if on and colour is Color and (colour as Color).get_luminance() > 0.62:
			ink = UI.INK
		UI.style_button(b, fill, ink, 999)
		for s in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			var sb := b.get_theme_stylebox(s) as StyleBoxFlat
			sb.content_margin_left = 12 if colour is Color else 14
			sb.content_margin_right = 14
			sb.content_margin_top = 4
			sb.content_margin_bottom = 4
		if colour is Color:
			b.icon = Icons.texture("dot", 12, Color.WHITE)
			var dot: Color = UI.ON_COLOUR if on else colour
			for k in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color", "icon_focus_color"]:
				b.add_theme_color_override(k, dot if not (on and ink == UI.INK) else UI.INK)
		b.accessibility_name = Text.t("timetable.picked_item", {"item": b.text}) if on else b.text
