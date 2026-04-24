extends Node2D

const BUBBLE_SCENE = preload("res://scenes/Bubble.tscn")
const SCREEN_WIDTH = 720
const SCREEN_HEIGHT = 1280
const DANGER_Y = 350.0
const SPAWN_Y = 130.0
const TEXTURE_EFFECTIVE_HALF = 113.0  # 真円バブルの実測ピクセル半径
const WALL_LEFT_X = 40.0
const WALL_RIGHT_X = 680.0

var bubble_count: int = 0
var game_over: bool = false
var is_holding: bool = false
var hold_time: float = 0.0
var current_size: int = 1
var spawner_x: float = SCREEN_WIDTH / 2.0

const HOLD_GROW_SPEED = 3.5
const MAX_HOLD_TIME = 2.5
const MIN_SPAWN_SIZE = 1
const MAX_SPAWN_SIZE = 9
const DANGER_GRACE = 2.0
const SPAWN_COOLDOWN = 0.5
const STILL_SPEED_THRESHOLD = 50.0
const DANGER_CONFIRM_TIME = 1.5
const ALL_STILL_CONFIRM_TIME = 2.0

var danger_timer: float = 0.0
var all_still_timer: float = 0.0
var last_spawn_time: float = -999.0
var preview_tween: Tween = null
var pop_flash_tween: Tween = null
var needle_mode: bool = false
var is_bursting: bool = false
var released_during_burst: bool = false

var bubble_container: Node2D
var score_label: Label
var bubble_count_label: Label
var needle_button: Button
var needle_count_label: Label
var game_over_panel: ColorRect
var game_over_score: Label
var high_score_label: Label
var retry_button: Button
var preview_sprite: Sprite2D
var bgm: AudioStreamPlayer

const CHECK_MODE = false

func _ready():
	bubble_container = get_node_or_null("BubbleContainer")
	score_label = get_node_or_null("UI/ScoreLabel")
	bubble_count_label = get_node_or_null("UI/BubbleCountLabel")
	needle_button = get_node_or_null("UI/NeedleButton")
	needle_count_label = get_node_or_null("UI/NeedleCount")
	game_over_panel = get_node_or_null("UI/GameOverPanel")
	game_over_score = get_node_or_null("UI/GameOverPanel/GameOverScore")
	high_score_label = get_node_or_null("UI/GameOverPanel/HighScoreLabel")
	retry_button = get_node_or_null("UI/GameOverPanel/RetryButton")
	preview_sprite = get_node_or_null("UI/PreviewSprite")
	bgm = get_node_or_null("BGM")

	GameData.reset_score()
	game_over = false
	danger_timer = 0.0
	all_still_timer = 0.0
	needle_mode = false
	is_bursting = false
	is_holding = false
	released_during_burst = false

	if game_over_panel:
		game_over_panel.visible = false
	if preview_sprite:
		# プレビューに bubbles.png の真円フレームを設定
		var bubbles_tex_res = load("res://assets/sprites/bubbles.png") as Texture2D
		if bubbles_tex_res:
			var atlas = AtlasTexture.new()
			atlas.atlas = bubbles_tex_res
			atlas.region = Rect2(91, 378, 260, 260)  # FRAME_CIRCLE
			preview_sprite.texture = atlas
		preview_sprite.visible = false
		preview_sprite.scale = Vector2.ZERO
		preview_sprite.modulate = Color(1, 1, 1, 0.75)
	if retry_button:
		retry_button.pressed.connect(_on_retry_pressed)
	if needle_button:
		needle_button.pressed.connect(_on_needle_pressed)
		needle_button.add_theme_color_override("font_color", Color(1, 1, 1))
		needle_button.add_theme_color_override("font_hover_color", Color(1, 1, 1))
		needle_button.add_theme_color_override("font_pressed_color", Color(0.8, 0.8, 0.8))

	_setup_background()
	_update_ui()
	_update_needle_button()
	_start_bgm()

	if CHECK_MODE:
		_show_bubbles_check()

func _show_bubbles_check():
	var full_tex = load("res://assets/sprites/bubbles.png")

	# 各バブルの実測中心に合わせた汚染ゼロのAtlas領域
	# 基本は260x260正方形。縦伸びのみ縦長（260x379）でバブル全体を表示
	# ※横伸びは両端10px程度clip（短時間アニメのため許容）
	var frame_regions = [
		Rect2(91,  378, 260, 260),  # 0:真円   center(221,508)
		Rect2(335, 382, 342, 260),  # 1:横伸び center(506,512) 両端30px余裕
		Rect2(648, 298, 260, 379),  # 2:縦伸び center(777,488)
		Rect2(900, 376, 260, 260),  # 3:左斜め center(1029,506)
		Rect2(1207,380, 260, 260),  # 4:右斜め center(1337,510)
	]
	var labels_text = ["0:真円", "1:横伸び", "2:縦伸び", "3:左斜め", "4:右斜め"]

	# 上段3個・下段2個
	var positions = [
		Vector2(130, 350), Vector2(390, 350), Vector2(650, 350),
		Vector2(250, 750), Vector2(510, 750)
	]

	for i in 5:
		var atlas = AtlasTexture.new()
		atlas.atlas = full_tex
		atlas.region = frame_regions[i]
		var sp = Sprite2D.new()
		sp.texture = atlas
		sp.scale = Vector2(0.65, 0.65)
		sp.position = positions[i]
		add_child(sp)

		var lbl = Label.new()
		lbl.text = labels_text[i]
		lbl.position = positions[i] + Vector2(-50, 110)
		lbl.add_theme_color_override("font_color", Color(1, 1, 0))
		lbl.add_theme_font_size_override("font_size", 28)
		add_child(lbl)

func _setup_background():
	# ★ bg_nightstar.pngに変更
	var bg_path = "res://assets/sprites/bg_nightstar.png"
	if not ResourceLoader.exists(bg_path):
		bg_path = "res://assets/sprites/bg.png"
	var bg = get_node_or_null("Background")
	if not bg:
		return
	var tex = load(bg_path)
	bg.texture = tex
	var sx = float(SCREEN_WIDTH) / float(tex.get_width())
	var sy = float(SCREEN_HEIGHT) / float(tex.get_height())
	bg.scale = Vector2(max(sx, sy), max(sx, sy))
	bg.position = Vector2(SCREEN_WIDTH / 2.0, SCREEN_HEIGHT / 2.0)

func _start_bgm():
	var bgm_path = "res://assets/audio/bgm_main.ogg"
	if ResourceLoader.exists(bgm_path) and bgm:
		bgm.stream = load(bgm_path)
		bgm.play()

func _unhandled_input(event):
	if game_over:
		return
	if needle_mode:
		if event is InputEventMouseButton and event.pressed:
			var world_pos = get_canvas_transform().affine_inverse() * event.position
			_needle_select(world_pos)
			get_viewport().set_input_as_handled()
		elif event is InputEventScreenTouch and event.pressed:
			var world_pos = get_canvas_transform().affine_inverse() * event.position
			_needle_select(world_pos)
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton:
		if event.pressed:
			if not is_bursting:
				_start_hold(event.position.x)
		else:
			if is_bursting:
				released_during_burst = true
			else:
				_release_hold()
	elif event is InputEventMouseMotion and is_holding and not is_bursting:
		_update_spawner_x(event.position.x)
	elif event is InputEventScreenTouch:
		if event.pressed:
			if not is_bursting:
				_start_hold(event.position.x)
		else:
			if is_bursting:
				released_during_burst = true
			else:
				_release_hold()
	elif event is InputEventScreenDrag and is_holding and not is_bursting:
		_update_spawner_x(event.position.x)

func _update_spawner_x(x: float):
	spawner_x = clamp(x, 80, SCREEN_WIDTH - 80)
	if preview_sprite and preview_sprite.visible:
		preview_sprite.position.x = spawner_x
		var preview_radius = preview_sprite.scale.x * TEXTURE_EFFECTIVE_HALF
		if spawner_x - preview_radius <= WALL_LEFT_X or spawner_x + preview_radius >= WALL_RIGHT_X:
			_release_hold()

func _needle_select(world_pos: Vector2):
	if not bubble_container:
		return
	var closest = null
	var closest_dist = INF
	for bubble in bubble_container.get_children():
		var dist = bubble.position.distance_to(world_pos)
		var col = bubble.get_node_or_null("CollisionShape2D")
		var r = col.shape.radius * 2.0 if col else 100.0
		if dist < r and dist < closest_dist:
			closest_dist = dist
			closest = bubble
	if closest:
		GameData.needle_count -= 1
		_launch_dart(closest)
		_exit_needle_mode()
		_update_ui()
		_update_needle_button()

func _launch_dart(target_bubble):
	var dart_tex_path = "res://assets/sprites/darts.png"
	if not ResourceLoader.exists(dart_tex_path):
		target_bubble.pop()
		return
	var full_tex = load(dart_tex_path) as Texture2D
	var atlas = AtlasTexture.new()
	atlas.atlas = full_tex
	atlas.region = Rect2(0, 0, 512, 512)
	var dart = Sprite2D.new()
	dart.texture = atlas
	dart.scale = Vector2(0.12, 0.12)
	var start_pos = target_bubble.position + Vector2(200, 200)
	dart.position = start_pos
	add_child(dart)
	var dir = (target_bubble.position - start_pos).normalized()
	dart.rotation = dir.angle() - PI / 1.3
	var b_ref = weakref(target_bubble)
	var tween = create_tween()
	tween.tween_property(dart, "position", target_bubble.position, 0.25)\
		.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_callback(func():
		dart.queue_free()
		var b = b_ref.get_ref()
		if b:
			b.pop()
	)

func _start_hold(touch_x: float):
	is_holding = true
	released_during_burst = false
	hold_time = 0.0
	current_size = MIN_SPAWN_SIZE
	spawner_x = clamp(touch_x, 80, SCREEN_WIDTH - 80)
	if preview_sprite:
		preview_sprite.position = Vector2(spawner_x, SPAWN_Y)
		preview_sprite.modulate = Color(1, 1, 1, 0.75)
		preview_sprite.visible = true
	_start_preview_grow()

func _start_preview_grow():
	if preview_tween:
		preview_tween.kill()
	if not preview_sprite:
		return
	var target_scale = float(_get_radius_for_size(MAX_SPAWN_SIZE)) / TEXTURE_EFFECTIVE_HALF
	var start_scale = float(_get_radius_for_size(MIN_SPAWN_SIZE)) / TEXTURE_EFFECTIVE_HALF
	preview_sprite.scale = Vector2(start_scale, start_scale)
	preview_tween = create_tween()
	preview_tween.tween_property(preview_sprite, "scale",
		Vector2(target_scale, target_scale), MAX_HOLD_TIME).set_ease(Tween.EASE_IN)

func _release_hold():
	is_holding = false
	if preview_tween:
		preview_tween.kill()
		preview_tween = null
	if preview_sprite:
		preview_sprite.visible = false
	_spawn_bubble()

func _get_radius_for_size(size: int) -> int:
	var radii = {1:20, 2:28, 3:37, 4:47, 5:58, 6:70, 7:83, 8:97, 9:112, 10:128}
	return radii.get(size, 20)

func _process(delta):
	if game_over:
		return
	if is_holding and not is_bursting:
		hold_time += delta
		current_size = min(int(hold_time * HOLD_GROW_SPEED) + MIN_SPAWN_SIZE, MAX_SPAWN_SIZE)
		if hold_time >= MAX_HOLD_TIME:
			is_holding = false
			hold_time = 0.0
			is_bursting = true
			released_during_burst = false
			if preview_tween:
				preview_tween.kill()
				preview_tween = null
			_burst_preview()
	_update_ui()

func _burst_preview():
	if not preview_sprite:
		is_bursting = false
		return
	var burst_scale = preview_sprite.scale
	var target_scale = burst_scale * 1.6
	if pop_flash_tween:
		pop_flash_tween.kill()
	var ps_ref = weakref(preview_sprite)
	pop_flash_tween = create_tween()
	pop_flash_tween.set_parallel(true)
	pop_flash_tween.tween_property(preview_sprite, "scale", target_scale, 0.2)\
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)
	pop_flash_tween.tween_property(preview_sprite, "modulate",
		Color(1, 1, 1, 0.0), 0.2).set_ease(Tween.EASE_IN)
	pop_flash_tween.set_parallel(false)
	pop_flash_tween.tween_callback(func():
		is_bursting = false
		hold_time = 0.0
		current_size = MIN_SPAWN_SIZE
		var ps = ps_ref.get_ref()
		if not ps:
			return
		if released_during_burst:
			released_during_burst = false
			is_holding = false
			ps.visible = false
			ps.modulate = Color(1, 1, 1, 0.75)
		else:
			var min_s = float(_get_radius_for_size(MIN_SPAWN_SIZE)) / TEXTURE_EFFECTIVE_HALF
			ps.scale = Vector2(min_s, min_s)
			ps.modulate = Color(1, 1, 1, 0.75)
			ps.position = Vector2(spawner_x, SPAWN_Y)
			ps.visible = true
			is_holding = true
			_start_preview_grow()
	)

func spawn_pop_effect(pos: Vector2, scale_factor: float):
	var particles = CPUParticles2D.new()
	particles.position = pos
	particles.emitting = true
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.amount = 20
	particles.lifetime = 0.8
	particles.direction = Vector2(0, -1)
	particles.spread = 180.0
	var base_vel = 60.0 + scale_factor * 800.0
	particles.initial_velocity_min = base_vel * 0.6
	particles.initial_velocity_max = base_vel
	particles.gravity = Vector2(0, 150)
	particles.scale_amount_min = 2.0 + scale_factor * 10.0
	particles.scale_amount_max = 4.0 + scale_factor * 16.0
	var gradient = Gradient.new()
	gradient.set_color(0, Color(0.7, 0.95, 1.0, 1.0))
	gradient.set_color(1, Color(0.9, 0.7, 1.0, 0.0))
	particles.color_ramp = gradient
	add_child(particles)
	var p_ref = weakref(particles)
	get_tree().create_timer(1.2).timeout.connect(func():
		var p = p_ref.get_ref()
		if p:
			p.queue_free()
	)

func _spawn_bubble():
	if not bubble_container:
		return
	var now = Time.get_ticks_msec() / 1000.0
	if now - last_spawn_time < SPAWN_COOLDOWN:
		return
	if bubble_count >= GameData.bubble_limit:
		return
	last_spawn_time = now
	var bubble = BUBBLE_SCENE.instantiate()
	bubble.bubble_size = current_size
	bubble.position = Vector2(spawner_x, SPAWN_Y)
	bubble.set_meta("spawn_grace", true)
	bubble_container.add_child(bubble)
	bubble_count += 1
	bubble.tree_exited.connect(_on_bubble_removed)
	var b_ref = weakref(bubble)
	get_tree().create_timer(DANGER_GRACE).timeout.connect(func():
		var b = b_ref.get_ref()
		if b:
			b.remove_meta("spawn_grace")
	)
	_update_needle_button()
	_update_ui()

func on_bubble_merged(self_bubble, other_bubble, new_size: int, merge_pos: Vector2):
	call_deferred("_do_merge_deferred", self_bubble, other_bubble, new_size, merge_pos)

func _do_merge_deferred(self_bubble, other_bubble, new_size: int, merge_pos: Vector2):
	if not bubble_container:
		return
	if not is_instance_valid(self_bubble) or not is_instance_valid(other_bubble):
		return
	var s = load("res://scenes/Bubble.tscn")
	if s:
		var nb = s.instantiate()
		nb.bubble_size = new_size
		nb.position = merge_pos
		nb.set_meta("spawn_grace", true)
		bubble_container.add_child(nb)
		nb.tree_exited.connect(_on_bubble_removed)
		bubble_count += 1
		var nb_ref = weakref(nb)
		get_tree().create_timer(DANGER_GRACE).timeout.connect(func():
			var n = nb_ref.get_ref()
			if n:
				n.remove_meta("spawn_grace")
		)
	if is_instance_valid(other_bubble):
		other_bubble.queue_free()
	if is_instance_valid(self_bubble):
		self_bubble.queue_free()

func _on_bubble_removed():
	bubble_count = max(0, bubble_count - 1)
	_update_needle_button()
	_update_ui()

func _on_needle_pressed():
	if needle_mode:
		_exit_needle_mode()
		return
	if GameData.needle_count <= 0:
		AdManager.show_rewarded(func():
			GameData.needle_count += 1
			_update_ui()
			_update_needle_button()
		)
		return
	_enter_needle_mode()

func _enter_needle_mode():
	needle_mode = true
	if needle_button:
		needle_button.text = "キャンセル"
		needle_button.modulate = Color(1.0, 0.8, 0.3)
	if bubble_container:
		for bubble in bubble_container.get_children():
			if bubble.has_method("set_needle_mode"):
				bubble.set_needle_mode(true)

func _exit_needle_mode():
	needle_mode = false
	if needle_button:
		needle_button.text = "針を使う"
	_update_needle_button()
	if bubble_container:
		for bubble in bubble_container.get_children():
			if bubble.has_method("set_needle_mode"):
				bubble.set_needle_mode(false)

func _update_needle_button():
	if not needle_button or needle_mode:
		return
	if GameData.needle_count <= 0:
		needle_button.modulate = Color(1, 0.4, 0.4)
	else:
		needle_button.modulate = Color(1, 1, 1)

func _check_game_over(delta: float):
	if not bubble_container:
		return
	var danger_bubble = false
	var all_still = true
	for bubble in bubble_container.get_children():
		if not is_instance_valid(bubble):
			continue
		if bubble.has_meta("spawn_grace"):
			all_still = false
			continue
		if bubble.is_merging:
			all_still = false
			continue
		var spd = bubble.linear_velocity.length()
		if spd > STILL_SPEED_THRESHOLD:
			all_still = false
		if bubble.position.y < DANGER_Y and spd < STILL_SPEED_THRESHOLD:
			danger_bubble = true
	if danger_bubble:
		danger_timer += delta
		if danger_timer >= DANGER_CONFIRM_TIME:
			_trigger_game_over()
	else:
		danger_timer = 0.0
	if bubble_count >= GameData.bubble_limit and all_still:
		all_still_timer += delta
		if all_still_timer >= ALL_STILL_CONFIRM_TIME:
			_trigger_game_over()
	else:
		all_still_timer = 0.0

func _trigger_game_over():
	if game_over:
		return
	game_over = true
	if bgm:
		bgm.stop()
	GameData.finish_game()
	if game_over_score:
		var new_hs = GameData.get_high_score() == GameData.score and GameData.score > 0
		game_over_score.text = "Score: %d%s" % [GameData.score, "  NEW!" if new_hs else ""]
	if high_score_label:
		high_score_label.text = "Best: %d" % GameData.get_high_score()
	if game_over_panel:
		game_over_panel.visible = true

func _update_ui():
	if score_label:
		score_label.text = "Score: %d" % GameData.score
	if bubble_count_label:
		bubble_count_label.text = "%d / %d" % [bubble_count, GameData.bubble_limit]
	if needle_count_label:
		needle_count_label.text = "x%d" % GameData.needle_count

func _on_retry_pressed():
	AdManager.show_interstitial()
	get_tree().reload_current_scene()

func _on_title_pressed():
	get_tree().change_scene_to_file("res://scenes/TitleSelect.tscn")

func _physics_process(delta):
	if not game_over:
		_check_game_over(delta)
