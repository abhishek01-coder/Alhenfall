extends Node
# Minimap (circular, rotates with the camera), full map, FPS counter, health bar and controls.

const MM_ZOOM := 0.16
const WORLD := 1000.0

var game
var layer: CanvasLayer
var canvas: Control
var dim: ColorRect
var map_rect: ColorRect
var map_mat: ShaderMaterial
var mm_c := Vector2(125, 135)
var mm_r := 95.0
var map_open := false

func setup(g) -> void:
	game = g
	layer = CanvasLayer.new()
	add_child(layer)
	dim = ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.visible = false
	layer.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	map_mat = ShaderMaterial.new()
	map_mat.shader = load("res://shaders/minimap.gdshader") as Shader
	map_rect = ColorRect.new()
	map_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_rect.material = map_mat
	layer.add_child(map_rect)
	canvas = Control.new()
	layer.add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.draw.connect(_draw)
	get_viewport().size_changed.connect(layout)
	layout()

func set_map_texture(tex: Texture2D) -> void:
	map_mat.set_shader_parameter("map", tex)

func set_map(v: bool) -> void:
	map_open = v
	dim.visible = v
	layout()

func layout() -> void:
	var vs := get_viewport().get_visible_rect().size
	if map_open:
		var sz := minf(vs.x, vs.y) * 0.92
		map_rect.position = (vs - Vector2(sz, sz)) / 2.0
		map_rect.size = Vector2(sz, sz)
	else:
		map_rect.position = mm_c - Vector2(mm_r, mm_r)
		map_rect.size = Vector2(mm_r, mm_r) * 2.0
	map_mat.set_shader_parameter("circle", 0.0 if map_open else 1.0)

func refresh() -> void:
	var pp: Vector3 = game.player.global_position
	var yaw: float = game.camera_rig.yaw
	if map_open:
		map_mat.set_shader_parameter("center", Vector2(0.5, 0.5))
		map_mat.set_shader_parameter("rot", 0.0)
		map_mat.set_shader_parameter("zoom", 1.0)
	else:
		map_mat.set_shader_parameter("center", Vector2((pp.x + 500.0) / WORLD, (pp.z + 500.0) / WORLD))
		map_mat.set_shader_parameter("rot", yaw)
		map_mat.set_shader_parameter("zoom", MM_ZOOM)
	canvas.queue_redraw()

func _mp(w: Vector3, mc: Vector2, ppm: float, rr: float, org: Vector2) -> Vector2:
	var dx := w.x - org.x
	var dz := w.z - org.y
	var c := cos(rr)
	var s := sin(rr)
	return mc + Vector2(c * dx - s * dz, s * dx + c * dz) * ppm

func _txt(t: String, pos: Vector2, size: int, col: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, w: float = -1.0) -> void:
	var f := ThemeDB.fallback_font
	canvas.draw_string_outline(f, pos, t, align, w, size, 6, Color.BLACK)
	canvas.draw_string(f, pos, t, align, w, size, col)

func _draw() -> void:
	var vs := get_viewport().get_visible_rect().size
	var f := ThemeDB.fallback_font
	var pp: Vector3 = game.player.global_position
	var yaw: float = game.camera_rig.yaw
	var driving: bool = game.vehicles.driving
	var mc := mm_c
	var ppm := (mm_r * 2.0) / (WORLD * MM_ZOOM)
	var rr := yaw
	var org := Vector2(pp.x, pp.z)
	if map_open:
		mc = vs / 2.0
		ppm = minf(vs.x, vs.y) * 0.92 / WORLD
		rr = 0.0
		org = Vector2.ZERO
	# blips: yellow = cars, red = pedestrians, white arrow = you
	for c in game.vehicles.cars:
		var cn: Node3D = c
		if cn == game.vehicles.vehicle:
			continue
		var pt := _mp(cn.global_position, mc, ppm, rr, org)
		if map_open or pt.distance_to(mc) < mm_r - 5.0:
			canvas.draw_rect(Rect2(pt - Vector2(3.5, 3.5), Vector2(7, 7)), Color(1.0, 0.85, 0.2))
	for e in game.npcs.list:
		var d: Dictionary = e
		if d["down"]:
			continue
		var n3: Node3D = d["n"]
		var pt2 := _mp(n3.global_position, mc, ppm, rr, org)
		if map_open or pt2.distance_to(mc) < mm_r - 5.0:
			canvas.draw_circle(pt2, 3.5, Color(1.0, 0.25, 0.25))
	var ac := mc if not map_open else _mp(pp, mc, ppm, rr, org)
	var ad := Vector2(0, -1) if not map_open else Vector2(-sin(yaw), -cos(yaw))
	var perp := Vector2(-ad.y, ad.x)
	canvas.draw_colored_polygon(PackedVector2Array([ac + ad * 11.0, ac - ad * 7.0 + perp * 7.0, ac - ad * 7.0 - perp * 7.0]), Color.WHITE)
	_txt("FPS = %d" % int(Engine.get_frames_per_second()), Vector2(vs.x - 220, 34), 24, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT, 200.0)
	if map_open:
		_txt("Tap anywhere to close", Vector2(vs.x / 2.0 - 150, vs.y - 14), 18, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 300.0)
		return
	# health bar, message, joystick and buttons
	var health: float = game.survival.health
	var hw := 240.0
	canvas.draw_rect(Rect2(vs.x / 2.0 - hw / 2.0, 12, hw, 16), Color(0, 0, 0, 0.55))
	canvas.draw_rect(Rect2(vs.x / 2.0 - hw / 2.0 + 2.0, 14, (hw - 4.0) * health / 100.0, 12), Color(0.85, 0.2, 0.2).lerp(Color(0.3, 0.9, 0.35), health / 100.0))
	var msg_t: float = game.survival.msg_t
	if msg_t > 0.0:
		var msg: String = game.survival.msg
		_txt(msg, Vector2(vs.x / 2.0 - 200, 72), 22, Color(1, 0.95, 0.6), HORIZONTAL_ALIGNMENT_CENTER, 400.0)
	var touch = game.touch
	if not driving:
		var jc: Vector2 = touch.joy_c
		var jr: float = touch.joy_r
		var jv: Vector2 = touch.joy
		canvas.draw_circle(jc, jr, Color(0, 0, 0, 0.35))
		canvas.draw_arc(jc, jr, 0, TAU, 48, Color(1, 1, 1, 0.65), 3.0, true)
		canvas.draw_circle(jc + jv * Vector2(60, -60), 36, Color(1, 1, 1, 0.7))
	var btns: Dictionary = touch.active_buttons()
	for k in btns:
		var b: Dictionary = btns[k]
		var bc: Vector2 = b["c"]
		var br: float = b["r"]
		var t: String = b["t"]
		var on: bool = (k == "run" and touch.run_toggle) or (k == "crouch" and game.input.crouch) or touch.is_held(k)
		if k == "view":
			t = "1st" if game.input.first_person else "3rd"
		if k == "drive":
			t = "Exit" if driving else "Enter"
		canvas.draw_circle(bc, br, Color(1, 1, 1, 0.75) if on else Color(0, 0, 0, 0.4))
		canvas.draw_arc(bc, br, 0, TAU, 32, Color(1, 1, 1, 0.65), 2.0, true)
		canvas.draw_string(f, bc + Vector2(-br, 6), t, HORIZONTAL_ALIGNMENT_CENTER, br * 2.0, 18, Color.BLACK if on else Color.WHITE)
	if not OS.has_feature("mobile"):
		_txt("WASD move / drive | Shift run | Space jump / brake | C crouch | V view | E car | M map | drag to look", Vector2(14, 22), 14, Color.WHITE)
	var dead: float = game.survival.dead_time
	if dead > 0.0:
		canvas.draw_rect(Rect2(Vector2.ZERO, vs), Color(0.5, 0, 0, 0.45))
		_txt("WASTED", vs / 2.0 + Vector2(-200, 20), 72, Color(1, 0.25, 0.25), HORIZONTAL_ALIGNMENT_CENTER, 400.0)
