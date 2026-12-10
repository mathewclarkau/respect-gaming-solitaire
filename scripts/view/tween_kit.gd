class_name TweenKit extends RefCounted

# Small animation vocabulary shared by every view: arcs, flips, pops, shakes.


static func arc_to(node: Node2D, to: Vector2, dur: float, height := 40.0) -> Tween:
	var from := node.position
	var control := (from + to) * 0.5 + Vector2(0, -height)
	var tween := node.create_tween()
	tween.tween_method(
		func(t: float) -> void:
			node.position = _bezier(from, control, to, t),
		0.0, 1.0, dur
	)
	return tween


static func flip(view: CardView, dur := 0.18) -> Tween:
	# The midpoint only re-renders the view's current face, as set by its latest
	# set_face_up(). It carries no captured value, so a flip that outlives its engine move
	# can never restore a stale face or write into the engine.
	var tween := view.create_tween()
	tween.tween_property(view, "scale", Vector2(0.0, 1.1), dur * 0.5)
	tween.tween_callback(view.refresh)
	tween.tween_property(view, "scale", Vector2(1.15, 1.0), dur * 0.3)
	tween.tween_property(view, "scale", Vector2.ONE, dur * 0.2)
	return tween


static func pop(node: Node, amount := 1.3, dur := 0.25) -> Tween:
	var tween := node.create_tween()
	tween.tween_property(node, "scale", Vector2(amount, amount), dur * 0.4)
	tween.tween_property(node, "scale", Vector2.ONE, dur * 0.6)
	return tween


static func shake(node: Node2D, amp := 3.0, dur := 0.25) -> Tween:
	var base := node.position
	var tween := node.create_tween()
	var steps := 6
	for i in steps:
		var t := float(i + 1) / float(steps)
		var offset := sin(t * PI * 4.0) * amp * (1.0 - t)
		tween.tween_property(node, "position", base + Vector2(offset, 0.0), dur / steps)
	tween.tween_property(node, "position", base, 0.02)
	return tween


static func _bezier(a: Vector2, b: Vector2, c: Vector2, t: float) -> Vector2:
	var inv := 1.0 - t
	return a * inv * inv + b * 2.0 * inv * t + c * t * t
