extends Node
# Touch layout and input plus keyboard shortcuts.
# On foot: joystick + Jump / Crouch / Run.  In a car: Left / Right, Gas / Reverse and Brake
# (these only exist while you are inside a car).

var game
var walk_buttons := {}
var car_buttons := {}
var joy_c := Vector2.ZERO
var joy_r := 88.0
var joy := Vector2.ZERO
var run_toggle := false
var touches := {}
var held := {}
var was_driving := false

func setup(g) -> void:
	game = g
	get_viewport().size_changed.connect(layout)
	layout()

func layout() -> void:
	var vs := get_viewport().get_visible_rect().size
	joy_c = Vector2(190, vs.y - 190)
	var view := {"c": Vector2(vs.x - 55, 135), "r": 34.0, "t": "View"}
	walk_buttons = {
		"jump": {"c": Vector2(vs.x - 100, vs.y - 110), "r": 50.0, "t": "Jump"},
		"crouch": {"c": Vector2(vs.x - 215, vs.y - 85), "r": 40.0, "t": "Crouch"},
		"run": {"c": Vector2(vs.x - 100, vs.y - 235), "r": 40.0, "t": "Run"},
		"drive": {"c": Vector2(vs.x - 230, vs.y - 195), "r": 46.0, "t": "Enter"},
		"view": view,
	}
	car_buttons = {
		"left": {"c": Vector2(130, vs.y - 120), "r": 54.0, "t": "Left"},
		"right": {"c": Vector2(275, vs.y - 120), "r": 54.0, "t": "Right"},
		"gas": {"c": Vector2(vs.x - 110, vs.y - 230), "r": 54.0, "t": "Gas"},
		"reverse": {"c": Vector2(vs.x - 110, vs.y - 95), "r": 46.0, "t": "Reverse"},
		"brake": {"c": Vector2(vs.x - 250, vs.y - 110), "r": 50.0, "t": "Brake"},
		"drive": {"c": Vector2(vs.x - 250, vs.y - 230), "r": 44.0, "t": "Exit"},
		"view": view,
	}

func active_buttons() -> Dictionary:
	var drv: bool = game.vehicles.driving
	return car_buttons if drv else walk_buttons

func is_held(k: String) -> bool:
	return int(held.get(k, 0)) > 0

func _k(code: Key) -> float:
	return 1.0 if Input.is_key_pressed(code) else 0.0

func _process(_dt: float) -> void:
	var drv: bool = game.vehicles.driving
	if drv != was_driving:
		was_driving = drv
		held.clear()
		joy = Vector2.ZERO
	var kx := _k(KEY_D) + _k(KEY_RIGHT) - _k(KEY_A) - _k(KEY_LEFT)
	var ky := _k(KEY_W) + _k(KEY_UP) - _k(KEY_S) - _k(KEY_DOWN)
	game.input.move = Vector2(clampf(joy.x + kx, -1.0, 1.0), clampf(joy.y + ky, -1.0, 1.0))
	game.input.run = run_toggle or Input.is_key_pressed(KEY_SHIFT)
	var st := kx + (1.0 if is_held("right") else 0.0) - (1.0 if is_held("left") else 0.0)
	var th := ky + (1.0 if is_held("gas") else 0.0) - (1.0 if is_held("reverse") else 0.0)
	game.input.steer = clampf(st, -1.0, 1.0)
	game.input.throttle = clampf(th, -1.0, 1.0)
	game.input.brake = is_held("brake") or Input.is_key_pressed(KEY_SPACE)

func _joy(p: Vector2) -> void:
	var d := p - joy_c
	if d.length() > 60.0:
		d = d.normalized() * 60.0
	joy = Vector2(d.x, -d.y) / 60.0

func _down(idx: int, p: Vector2) -> void:
	var hud = game.hud
	if hud.map_open:
		hud.set_map(false)
		touches[idx] = "ui"
		return
	if p.distance_to(hud.mm_c) <= hud.mm_r:
		hud.set_map(true)
		touches[idx] = "ui"
		return
	var drv: bool = game.vehicles.driving
	var btns: Dictionary = active_buttons()
	for k in btns:
		var b: Dictionary = btns[k]
		var bc: Vector2 = b["c"]
		var br: float = b["r"]
		if p.distance_to(bc) <= br + 14.0:
			touches[idx] = "btn"
			match k:
				"jump": game.input.jump_pressed = true
				"crouch": game.input.crouch = not game.input.crouch
				"run": run_toggle = not run_toggle
				"view": game.input.first_person = not game.input.first_person
				"drive": game.input.interact_pressed = true
				"left", "right", "gas", "reverse", "brake":
					held[k] = int(held.get(k, 0)) + 1
					touches[idx] = "hold:" + str(k)
			return
	if not drv and p.distance_to(joy_c) <= joy_r + 25.0:
		touches[idx] = "joy"
		_joy(p)
	else:
		touches[idx] = "look"
		game.input.look_active = true

func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		var t := e as InputEventScreenTouch
		if t.pressed:
			_down(t.index, t.position)
		else:
			var role: String = touches.get(t.index, "")
			if role == "joy":
				joy = Vector2.ZERO
			elif role == "look":
				game.input.look_active = false
			elif role.begins_with("hold:"):
				var hk := role.substr(5)
				held[hk] = maxi(0, int(held.get(hk, 0)) - 1)
			touches.erase(t.index)
	elif e is InputEventScreenDrag:
		var d := e as InputEventScreenDrag
		var role2: String = touches.get(d.index, "")
		if role2 == "joy":
			_joy(d.position)
		elif role2 == "look":
			game.input.look += d.relative
	elif e is InputEventKey:
		var k := e as InputEventKey
		if k.pressed and not k.echo:
			match k.keycode:
				KEY_SPACE:
					if not game.vehicles.driving:
						game.input.jump_pressed = true
				KEY_C: game.input.crouch = not game.input.crouch
				KEY_V: game.input.first_person = not game.input.first_person
				KEY_E: game.input.interact_pressed = true
				KEY_M: game.hud.set_map(not game.hud.map_open)
