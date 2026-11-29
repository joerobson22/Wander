class_name Fold
extends Container
## Holds a body and shows `open` (0..1) of its height, so the body slides
## out downwards from under whatever is above it and back, fading as it
## goes. Clips while it's part way. Used by a project's panel (its details
## under the header) and by forms whose extra fields drop down from the one
## they depend on (slide_to(1.0) to show, slide_to(0.0) to hide).

var open := 1.0
var target := 1.0
var _body: Control


func _init(body: Control, start: float) -> void:
	_body = body
	add_child(body)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_set_open(start)
	target = start


func slide_to(to: float, seconds: float) -> void:
	target = to
	if seconds <= 0.0:
		Motion.tween(self, "fold").kill()
		_set_open(to)
		return
	Motion.method(self, "fold", _set_open, open, to, seconds)


func _set_open(v: float) -> void:
	open = v
	clip_contents = v < 0.999
	_body.modulate.a = clampf(v * 1.6, 0.0, 1.0)
	_body.visible = v > 0.001
	update_minimum_size()


func _get_minimum_size() -> Vector2:
	var m := _body.get_combined_minimum_size()
	return Vector2(m.x, roundf(m.y * open))


func _notification(what: int) -> void:
	if what == NOTIFICATION_SORT_CHILDREN:
		fit_child_in_rect(_body, Rect2(Vector2.ZERO, Vector2(size.x, _body.get_combined_minimum_size().y)))
