## Game loop: owns the tick order so every attempt is reproducible.
##   1. read latched input   2. step player   3. record position
##   4. step echoes          5. evaluate plates/doors, spikes, goal, fall
##
## Echoes obey gravity: a new echo falls onto whatever is below it, and when
## the level's echo limit makes the oldest one fade, anything resting on it
## falls too. Falls are resolved instantly on the tile grid, so physics never
## depends on frame timing.
extends Node2D

enum State { MENU, PLAYING, DYING, WON }

const DEATH_PAUSE := 0.25
const FALL_LIMIT := 760.0
const MENU_COLUMNS := 5
const SUPPORT_EPSILON := 0.5

var level_index := 0
var state := State.MENU
var echoes_used := 0

var level: Level
var player: Player
var echoes: Array[Echo] = []
var recording := PackedVector2Array()
## The living echo the player stood on last tick, if any: it carries the player.
var _riding: Echo

# Input is latched between frames and consumed on the next physics tick.
var _jump_pressed := false
var _jump_held := false

var _hud: CanvasLayer
var _play_ui: Control
var _title: Label
var _hint: Label
var _win_panel: PanelContainer
var _win_label: Label
var _stars_view: Control
var _stars := 0
var _menu: Control
var _menu_grid: GridContainer
var _menu_world := 0
var _world_title: Label
var _prev_world: Button
var _next_world: Button


func _ready() -> void:
	RenderingServer.set_default_clear_color(Palette.BG)
	_build_hud()
	_build_menu()
	show_menu()


static func stars_for(used: int, par: int) -> int:
	if used <= par:
		return 3
	return 2 if used <= par + 2 else 1


# --- Level lifecycle ---------------------------------------------------------

func show_menu() -> void:
	var resume_world := LevelData.world_of(level_index) if level else _latest_world()
	_clear_level()
	state = State.MENU
	_play_ui.hide()
	_menu_world = resume_world
	_refresh_menu()
	_menu.show()


func _latest_world() -> int:
	var latest := 0
	for i in LevelData.LEVELS.size():
		if SaveData.is_unlocked(i):
			latest = i
	return LevelData.world_of(latest)


func load_level(index: int) -> void:
	_clear_level()
	level_index = index % LevelData.LEVELS.size()
	var data: Dictionary = LevelData.LEVELS[level_index]
	level = Level.new()
	add_child(level)
	level.build(data["map"])

	player = Player.new()
	add_child(player)

	echoes_used = 0
	_hint.text = data["hint"]
	_win_panel.hide()
	_menu.hide()
	_play_ui.show()
	start_attempt()


func _clear_level() -> void:
	if level:
		level.queue_free()
		level = null
	for e in echoes:
		e.queue_free()
	echoes.clear()
	if player:
		player.queue_free()
		player = null


func start_attempt() -> void:
	player.reset(level.spawn)
	player.show()
	recording = PackedVector2Array()
	_jump_pressed = false
	_riding = null
	for e in echoes:
		e.restart(level.spawn)
	level.door_open = false
	state = State.PLAYING
	_update_title()


func die() -> void:
	if state != State.PLAYING:
		return
	state = State.DYING
	echoes_used += 1
	var limit: int = LevelData.LEVELS[level_index].get("limit", 0)
	if limit > 0 and echoes.size() >= limit:
		echoes.pop_front().queue_free()
	var echo := Echo.new()
	add_child(echo)
	move_child(echo, level.get_index() + 1)  # draw behind the player
	echo.setup(player.position, recording, LevelData.LEVELS[level_index].get("living", false))
	echoes.append(echo)
	_settle_echoes()
	for i in echoes.size():
		echoes[i].doomed = limit > 0 and echoes.size() >= limit and i == 0
	player.hide()
	_update_title()
	await get_tree().create_timer(DEATH_PAUSE).timeout
	if state == State.DYING:
		start_attempt()


## Drops every echo onto the highest support below it: walls, doors or other
## echoes. Lowest echoes settle first, so stacks collapse correctly when an
## echo underneath fades.
func _settle_echoes() -> void:
	var order := echoes.duplicate()
	order.sort_custom(func(a: Echo, b: Echo) -> bool: return a.final_pos.y > b.final_pos.y)
	var settled: Array[Rect2] = []
	for e: Echo in order:
		var r := e.rect()
		var land_y := INF
		for s in level.wall_rects + level.door_rects + settled:
			var overlaps_x := s.position.x < r.end.x - SUPPORT_EPSILON and s.end.x > r.position.x + SUPPORT_EPSILON
			if overlaps_x and s.position.y >= r.end.y - SUPPORT_EPSILON:
				land_y = minf(land_y, s.position.y)
		if land_y < INF:
			e.move_to(Vector2(r.get_center().x, land_y - Player.SIZE * 0.5))
		settled.append(e.rect())


func win() -> void:
	state = State.WON
	var data: Dictionary = LevelData.LEVELS[level_index]
	var par: int = data["par"]
	_stars = stars_for(echoes_used, par)
	SaveData.record(data["id"], _stars)
	_win_label.text = "%s\n\nEchoes used: %d   (par %d)" % [data["name"], echoes_used, par]
	_stars_view.queue_redraw()
	_win_panel.show()


# --- Tick ------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if state != State.PLAYING:
		return

	# Living echoes move first; one the player stands on lifts or lowers them.
	# Only the vertical part carries over: both run right at the same speed.
	for e in echoes:
		var moved := e.advance()
		if e == _riding:
			player.position.y += moved.y

	var pressed := _jump_pressed
	_jump_pressed = false
	player.step(delta, pressed, _jump_held)
	recording.append(player.position)

	_riding = null
	for i in player.get_slide_collision_count():
		var hit := player.get_slide_collision(i)
		if hit.get_normal().y < -0.7:
			for e in echoes:
				if e.living and hit.get_collider() == e.body:
					_riding = e

	var prect := player.rect()
	for e in echoes:
		e.update_solid(prect)

	# Doors open while every plate is held down by the player or a solid echo.
	var all_down := not level.plate_rects.is_empty()
	for plate in level.plate_rects:
		var down := plate.intersects(prect)
		for e in echoes:
			if plate.intersects(e.current_rect()):
				down = true
		all_down = all_down and down
	level.door_open = all_down

	for spike in level.spike_rects:
		if spike.intersects(prect):
			die()
			return

	# Springs: an echo resting on one covers it; otherwise touching it while
	# not moving up launches the player.
	for i in level.spring_rects.size():
		var spring := level.spring_rects[i]
		var covered := false
		for e in echoes:
			if spring.grow(-2).intersects(e.current_rect()):
				covered = true
		if covered != level.spring_covered[i]:
			level.spring_covered[i] = covered
		if not covered and player.velocity.y >= 0.0 and spring.intersects(prect):
			player.launch()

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
			KEY_ESCAPE:
				if event.pressed:
					show_menu()


func _on_jump_input(pressed: bool) -> void:
	match state:
		State.MENU:
			return
		State.WON:
			if pressed:
				_continue_after_win()
			return
	if pressed and not _jump_held:
		_jump_pressed = true
	_jump_held = pressed


func _continue_after_win() -> void:
	if level_index + 1 < LevelData.LEVELS.size():
		load_level(level_index + 1)
	else:
		show_menu()


func _on_echo_button() -> void:
	# Deliberate echo: end this attempt right here.
	die()


func _on_reset_button() -> void:
	if state != State.MENU:
		load_level(level_index)


# --- HUD -------------------------------------------------------------------
# Icons are drawn as shapes, not glyphs: the web export has no system font
# fallback, so symbols like ↺ or ★ would render as empty boxes.

func _build_hud() -> void:
	_hud = CanvasLayer.new()
	add_child(_hud)
	_play_ui = _make_layer()
	_hud.add_child(_play_ui)

	_title = Label.new()
	_title.position = Vector2(56, 20)
	_title.add_theme_font_size_override("font_size", 26)
	_title.add_theme_color_override("font_color", Palette.TEXT)
	_play_ui.add_child(_title)

	_hint = Label.new()
	_hint.position = Vector2(56, 58)
	_hint.add_theme_font_size_override("font_size", 20)
	_hint.add_theme_color_override("font_color", Color(Palette.TEXT, 0.6))
	_play_ui.add_child(_hint)

	var levels := _make_button(_play_ui, "LEVELS", Vector2(1280 - 56 - 72 - 16 - 150, 16), Vector2(150, 72), 24)
	levels.pressed.connect(show_menu)

	var reset := _make_button(_play_ui, "", Vector2(1280 - 56 - 72, 16), Vector2(72, 72), 36)
	reset.pressed.connect(_on_reset_button)
	var reset_icon := _make_canvas(Vector2.ZERO)
	reset_icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	reset_icon.draw.connect(func() -> void: _draw_reset_icon(reset_icon, Vector2(36, 36)))
	reset.add_child(reset_icon)

	# Lives in the floor strip (rows 16-17) so it never covers the play area.
	var echo := _make_button(_play_ui, "ECHO", Vector2(1280 - 48 - 240, 646), Vector2(240, 66), 28)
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
	_stars_view = _make_canvas(Vector2(200, 56))
	_stars_view.draw.connect(func() -> void:
		_draw_stars(_stars_view, _stars_view.size * 0.5, _stars, 24.0, 60.0))
	box.add_child(_stars_view)
	var cont := _make_label(24, Color(Palette.TEXT, 0.7))
	cont.text = "Tap to continue"
	box.add_child(cont)
	_play_ui.add_child(_win_panel)
	_win_panel.hide()


# --- Level select ------------------------------------------------------------

func _build_menu() -> void:
	_menu = _make_layer()
	_hud.add_child(_menu)

	var title := _make_label(56, Palette.PLAYER)
	title.text = "LAST ECHO"
	title.position = Vector2(0, 36)
	title.size = Vector2(1280, 70)
	_menu.add_child(title)

	_world_title = _make_label(26, Palette.TEXT)
	_world_title.position = Vector2(0, 118)
	_world_title.size = Vector2(1280, 36)
	_menu.add_child(_world_title)

	_menu_grid = GridContainer.new()
	_menu_grid.columns = MENU_COLUMNS
	_menu_grid.add_theme_constant_override("h_separation", 24)
	_menu_grid.add_theme_constant_override("v_separation", 24)
	_menu.add_child(_menu_grid)
	var grid_width := MENU_COLUMNS * 150 + (MENU_COLUMNS - 1) * 24
	_menu_grid.position = Vector2((1280 - grid_width) * 0.5, 186)

	# One tile per level; _refresh_menu shows only the current world's.
	for i in LevelData.LEVELS.size():
		var b := _make_button(_menu_grid, str(LevelData.index_in_world(i) + 1), Vector2.ZERO, Vector2(150, 120), 40)
		b.custom_minimum_size = Vector2(150, 120)
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.pressed.connect(load_level.bind(i))
		var stars := _make_canvas(Vector2.ZERO)
		stars.set_anchors_preset(Control.PRESET_FULL_RECT)
		var level_id: String = LevelData.LEVELS[i]["id"]
		stars.draw.connect(func() -> void:
			_draw_stars(stars, Vector2(75, 98), SaveData.best_stars(level_id), 10.0, 26.0))
		b.add_child(stars)

	# Arrows flank the world title, so they stay put however many rows a world has.
	_prev_world = _make_arrow_button(Vector2(640 - 240 - 56, 100), -1)
	_next_world = _make_arrow_button(Vector2(640 + 240, 100), 1)


func _make_arrow_button(pos: Vector2, direction: int) -> Button:
	var b := _make_button(_menu, "", pos, Vector2(56, 56), 24)
	b.pressed.connect(func() -> void:
		_menu_world = clampi(_menu_world + direction, 0, LevelData.WORLDS.size() - 1)
		_refresh_menu())
	var icon := _make_canvas(Vector2.ZERO)
	icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	icon.draw.connect(func() -> void:
		var c := Vector2(28, 28)
		var d := float(direction)
		icon.draw_colored_polygon(PackedVector2Array([
			c + Vector2(12 * d, 0), c + Vector2(-8 * d, -14), c + Vector2(-8 * d, 14),
		]), Palette.TEXT))
	b.add_child(icon)
	return b


func _refresh_menu() -> void:
	var world: Dictionary = LevelData.WORLDS[_menu_world]
	_world_title.text = "World %d: %s" % [_menu_world + 1, world["name"]]
	for i in _menu_grid.get_child_count():
		var b := _menu_grid.get_child(i) as Button
		b.visible = LevelData.world_of(i) == _menu_world
		var unlocked := SaveData.is_unlocked(i)
		b.disabled = not unlocked
		b.modulate = Color.WHITE if unlocked else Color(1, 1, 1, 0.3)
		b.get_child(0).queue_redraw()
	_set_arrow(_prev_world, _menu_world > 0)
	_set_arrow(_next_world, _menu_world < LevelData.WORLDS.size() - 1)


func _set_arrow(b: Button, enabled: bool) -> void:
	b.disabled = not enabled
	b.modulate = Color.WHITE if enabled else Color(1, 1, 1, 0.2)


# --- Widgets -----------------------------------------------------------------

func _make_layer() -> Control:
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _make_canvas(min_size: Vector2) -> Control:
	var c := Control.new()
	c.custom_minimum_size = min_size
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _make_label(font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l


func _make_button(parent: Control, text: String, pos: Vector2, size: Vector2, font_size: int) -> Button:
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
	normal.set_corner_radius_all(int(minf(minf(size.x, size.y) * 0.5 - 1, 36)))
	normal.anti_aliasing = false
	if size.y >= 100:
		# Level tiles: explicit margins keep them at their set height and
		# leave room for the stars under the number.
		normal.content_margin_top = 4
		normal.content_margin_bottom = 36
	var pressed := normal.duplicate()
	pressed.bg_color = Color(Palette.PLAYER, 0.35)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", normal)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("disabled", normal)
	b.add_theme_color_override("font_color", Palette.TEXT)
	b.add_theme_color_override("font_disabled_color", Palette.TEXT)
	parent.add_child(b)
	return b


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


func _draw_stars(c: Control, center: Vector2, filled: int, radius: float, spacing: float) -> void:
	for i in 3:
		var at := center + Vector2((i - 1) * spacing, 0)
		var pts := PackedVector2Array()
		for k in 10:
			var r := radius if k % 2 == 0 else radius * 0.42
			pts.append(at + Vector2.from_angle(-PI * 0.5 + k * PI / 5.0) * r)
		if i < filled:
			c.draw_colored_polygon(pts, Palette.GOAL)
		else:
			pts.append(pts[0])
			c.draw_polyline(pts, Color(Palette.GOAL, 0.5), 2.0, true)


func _update_title() -> void:
	var data: Dictionary = LevelData.LEVELS[level_index]
	var text := "%s. %s     Echoes: %d  (par %d)" % [
		LevelData.label_of(level_index), data["name"], echoes_used, data["par"]]
	var limit: int = data.get("limit", 0)
	if limit > 0:
		text += "     Max %d at once" % limit
	_title.text = text
