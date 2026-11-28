## Game loop: owns the tick order so every attempt is reproducible.
##   1. read latched input   2. step player   3. record position
##   4. step echoes          5. evaluate plates/doors, spikes, goal, fall
extends Node2D

enum State { PLAYING, DYING, WON }

const DEATH_PAUSE := 0.25
const FALL_LIMIT := 760.0

var level_index := 0
var state := State.PLAYING
var echoes_used := 0

var level: Level
var player: Player
var echoes: Array[Echo] = []
var recording := PackedVector2Array()

# Input is latched between frames and consumed on the next physics tick.
var _jump_pressed := false
var _jump_held := false

var _hud: CanvasLayer
var _title: Label
var _hint: Label
var _win_panel: PanelContainer
var _win_label: Label
var _stars_view: Control
var _stars := 0


func _ready() -> void:
	RenderingServer.set_default_clear_color(Palette.BG)
	_build_hud()
	load_level(0)


# --- Level lifecycle ---------------------------------------------------------

func load_level(index: int) -> void:
	level_index = index % LevelData.LEVELS.size()
	if level:
		level.queue_free()
	for e in echoes:
		e.queue_free()
	echoes.clear()
	if player:
		player.queue_free()

	var data: Dictionary = LevelData.LEVELS[level_index]
	level = Level.new()
	add_child(level)
	level.build(data["map"])

	player = Player.new()
	add_child(player)

	echoes_used = 0
	_hint.text = data["hint"]
	_win_panel.hide()
	start_attempt()


func start_attempt() -> void:
	player.reset(level.spawn)
	player.show()
	recording = PackedVector2Array()
	_jump_pressed = false
	for e in echoes:
		e.restart()
	level.door_open = false
	state = State.PLAYING
	_update_title()


func die() -> void:
	if state != State.PLAYING:
		return
	state = State.DYING
	echoes_used += 1
	var echo := Echo.new()
	add_child(echo)
	move_child(echo, level.get_index() + 1)  # draw behind the player
	echo.setup(player.position, recording)
	echoes.append(echo)
	player.hide()
	_update_title()
	await get_tree().create_timer(DEATH_PAUSE).timeout
	if state == State.DYING:
		start_attempt()


func win() -> void:
	state = State.WON
	var par: int = LevelData.LEVELS[level_index]["par"]
	_stars = 3 if echoes_used <= par else (2 if echoes_used <= par + 2 else 1)
	_win_label.text = "%s\n\nEchoes used: %d   (par %d)" % [
		LevelData.LEVELS[level_index]["name"], echoes_used, par]
	_stars_view.queue_redraw()
	_win_panel.show()


# --- Tick ------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if state != State.PLAYING:
		return

	var pressed := _jump_pressed
	_jump_pressed = false
	player.step(delta, pressed, _jump_held)
	recording.append(player.position)

	var prect := player.rect()
	for e in echoes:
		e.step(prect)

	# Plates: pressed by the player or by any solid echo.
	var plate_down := false
	for plate in level.plate_rects:
		if plate.intersects(prect):
			plate_down = true
		for e in echoes:
			if e.solid and plate.intersects(e.rect()):
				plate_down = true
	level.door_open = plate_down

	for spike in level.spike_rects:
		if spike.intersects(prect):
			die()
			return

	if player.position.y > FALL_LIMIT:
		die()
		return

	if level.goal_rect.intersects(prect):
		win()


# --- Input -----------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_on_jump_input(event.pressed)
	elif event is InputEventKey and not event.echo:
		match event.keycode:
			KEY_SPACE, KEY_UP, KEY_W:
				_on_jump_input(event.pressed)
			KEY_E:
				if event.pressed:
					_on_echo_button()
			KEY_R:
				if event.pressed:
					_on_reset_button()


func _on_jump_input(pressed: bool) -> void:
	if state == State.WON:
		if pressed:
			load_level(level_index + 1)
		return
	if pressed and not _jump_held:
		_jump_pressed = true
	_jump_held = pressed


func _on_echo_button() -> void:
	# Deliberate echo: end this attempt right here.
	die()


func _on_reset_button() -> void:
	load_level(level_index)


# --- HUD -------------------------------------------------------------------

func _build_hud() -> void:
	_hud = CanvasLayer.new()
	add_child(_hud)

	_title = Label.new()
	_title.position = Vector2(56, 20)
	_title.add_theme_font_size_override("font_size", 26)
	_title.add_theme_color_override("font_color", Palette.TEXT)
	_hud.add_child(_title)

	_hint = Label.new()
	_hint.position = Vector2(56, 58)
	_hint.add_theme_font_size_override("font_size", 20)
	_hint.add_theme_color_override("font_color", Color(Palette.TEXT, 0.6))
	_hud.add_child(_hint)

	# Icons are drawn as shapes, not glyphs: the web export has no system
	# font fallback, so symbols like ↺ or ★ would render as empty boxes.
	var reset := _make_button("", Vector2(1280 - 56 - 72, 16), Vector2(72, 72), 36)
	reset.pressed.connect(_on_reset_button)
	var reset_icon := Control.new()
	reset_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reset_icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	reset_icon.draw.connect(func() -> void: _draw_reset_icon(reset_icon, Vector2(36, 36)))
	reset.add_child(reset_icon)

	# Lives in the floor strip (rows 16-17) so it never covers the play area.
	var echo := _make_button("ECHO", Vector2(1280 - 48 - 240, 646), Vector2(240, 66), 28)
	echo.pressed.connect(_on_echo_button)
	# Fire on press, not release: timing matters.
	echo.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS

	_win_panel = PanelContainer.new()
	_win_panel.position = Vector2(390, 210)
	_win_panel.custom_minimum_size = Vector2(500, 300)
	_win_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(Palette.BG, 0.92)
	style.border_color = Palette.GOAL
	style.set_border_width_all(2)
	style.set_corner_radius_all(12)
	_win_panel.add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 16)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_win_panel.add_child(box)
	_win_label = _make_label(28, Palette.TEXT)
	box.add_child(_win_label)
	_stars_view = Control.new()
	_stars_view.custom_minimum_size = Vector2(200, 56)
	_stars_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stars_view.draw.connect(_draw_stars)
	box.add_child(_stars_view)
	var cont := _make_label(24, Color(Palette.TEXT, 0.7))
	cont.text = "Tap to continue"
	box.add_child(cont)
	_hud.add_child(_win_panel)
	_win_panel.hide()


func _make_label(font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l


func _draw_reset_icon(c: Control, center: Vector2) -> void:
	var r := 16.0
	var start := deg_to_rad(-60.0)
	var end := deg_to_rad(240.0)
	c.draw_arc(center, r, start, end, 32, Palette.TEXT, 4.0, true)
	# Arrowhead at the start of the arc, pointing back along it.
	var tip := center + Vector2.from_angle(start) * r
	var tangent := Vector2.from_angle(start - PI * 0.5)
	var normal := Vector2.from_angle(start)
	c.draw_colored_polygon(PackedVector2Array([
		tip + tangent * 9.0,
		tip - normal * 8.0 - tangent * 3.0,
		tip + normal * 8.0 - tangent * 3.0,
	]), Palette.TEXT)


func _draw_stars() -> void:
	var size := _stars_view.size
	for i in 3:
		var center := Vector2(size.x * 0.5 + (i - 1) * 60.0, size.y * 0.5)
		var pts := PackedVector2Array()
		for k in 10:
			var radius := 24.0 if k % 2 == 0 else 10.0
			pts.append(center + Vector2.from_angle(-PI * 0.5 + k * PI / 5.0) * radius)
		if i < _stars:
			_stars_view.draw_colored_polygon(pts, Palette.GOAL)
		else:
			pts.append(pts[0])
			_stars_view.draw_polyline(pts, Color(Palette.GOAL, 0.5), 2.0, true)


func _make_button(text: String, pos: Vector2, size: Vector2, font_size: int) -> Button:
	var b := Button.new()
	b.text = text
	b.position = pos
	b.size = size
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", font_size)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(Palette.PLAYER, 0.15)
	normal.border_color = Color(Palette.PLAYER, 0.6)
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(int(minf(size.x, size.y) * 0.5) - 1)
	normal.anti_aliasing = false
	var pressed := normal.duplicate()
	pressed.bg_color = Color(Palette.PLAYER, 0.35)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", normal)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_color_override("font_color", Palette.TEXT)
	_hud.add_child(b)
	return b


func _update_title() -> void:
	var data: Dictionary = LevelData.LEVELS[level_index]
	_title.text = "%d. %s     Echoes: %d  (par %d)" % [
		level_index + 1, data["name"], echoes_used, data["par"]]
