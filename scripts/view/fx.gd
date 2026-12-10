class_name FxLayer extends Node2D

# Juice: gold bursts, spark showers, floating XP numbers and full-screen flashes.
# Everything is a one-shot node that frees itself.

const GOLD := Color("#F2B134")
const GOLD_LIGHT := Color("#FFD166")
const CRIMSON := Color("#C8102E")


func burst(pos: Vector2, color := GOLD) -> void:
	var particles := _emitter(pos, "spark", 12, 0.5, color)
	particles.spread = 180.0
	particles.initial_velocity_min = 40.0
	particles.initial_velocity_max = 90.0
	particles.gravity = Vector2(0.0, 200.0)
	particles.scale_amount_min = 1.0
	particles.scale_amount_max = 2.0
	_launch(particles)


func shower(pos: Vector2) -> void:
	var particles := _emitter(pos, "star", 40, 0.9, GOLD)
	particles.direction = Vector2(0.0, -1.0)
	particles.spread = 70.0
	particles.initial_velocity_min = 120.0
	particles.initial_velocity_max = 220.0
	particles.gravity = Vector2(0.0, 400.0)
	particles.scale_amount_min = 1.0
	particles.scale_amount_max = 2.0
	var ramp := Gradient.new()
	ramp.set_color(0, GOLD)
	ramp.set_color(1, CRIMSON)
	particles.color_initial_ramp = ramp
	_launch(particles)


func float_text(pos: Vector2, text: String, color := GOLD) -> void:
	var label := PixelLabel.new()
	label.set_text(text)
	label.set_color(color)
	label.position = pos
	add_child(label)
	var tween := label.create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "position:y", pos.y - 24.0, 0.8)
	tween.tween_property(label, "modulate:a", 0.0, 0.8)
	tween.chain().tween_callback(label.queue_free)


func flash(color: Color, alpha := 0.35) -> void:
	var rect := ColorRect.new()
	rect.color = Color(color.r, color.g, color.b, alpha)
	rect.size = Vector2(640, 360)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rect)
	var tween := rect.create_tween()
	tween.tween_property(rect, "color:a", 0.0, 0.4)
	tween.tween_callback(rect.queue_free)


func _emitter(pos: Vector2, texture_name: String, amount: int, lifetime: float,
		color: Color) -> CPUParticles2D:
	var particles := CPUParticles2D.new()
	particles.texture = CardTextures.ui(texture_name)
	particles.position = pos
	particles.amount = amount
	particles.lifetime = lifetime
	particles.explosiveness = 1.0
	particles.one_shot = true
	particles.color = color
	return particles


func _launch(particles: CPUParticles2D) -> void:
	add_child(particles)
	particles.emitting = true
	var timer := get_tree().create_timer(particles.lifetime + 0.2)
	timer.timeout.connect(particles.queue_free)
