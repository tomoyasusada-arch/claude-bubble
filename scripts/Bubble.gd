extends RigidBody2D

@export var bubble_size: int = 1
var is_merging: bool = false
var is_popping: bool = false

const SIZE_RADIUS = {
	1: 20, 2: 28, 3: 37, 4: 47,
	5: 58, 6: 70, 7: 83, 8: 97,
	9: 112, 10: 128
}
const MAX_SIZE = 10
const TEXTURE_EFFECTIVE_HALF = 113.0  # 真円バブルの実測ピクセル半径（bubbles.png解析値）
const SPRITE_OFFSET_X = 0.0
const SPRITE_OFFSET_Y = 0.0  # 真円フレームがリージョン中心に合わせて設定済みなのでオフセット不要
const BUBBLE_ALPHA = 0.5

const SE_BOUNCE = "res://assets/audio/se_bounce.ogg"
const SE_MERGE  = "res://assets/audio/se_merge.ogg"
const SE_POP    = "res://assets/audio/se_pop.ogg"

# bubbles.png: 1536x1024
# 各バブルの実測中心から算出した汚染ゼロのAtlas領域
# 基本260x260正方形。縦伸びのみ260x379（バブル全高319pxを収容）
const BUBBLES_TEX  = "res://assets/sprites/bubbles.png"

# コマインデックス
const FRAME_CIRCLE  = 0  # 真円
const FRAME_WIDE    = 1  # 横伸び
const FRAME_TALL    = 2  # 縦伸び
const FRAME_LEFT    = 3  # 左斜め
const FRAME_RIGHT   = 4  # 右斜め

# 各フレームのAtlas領域（bubbles.png実測値）
const FRAME_REGIONS = [
	Rect2(91,  378, 260, 260),  # FRAME_CIRCLE: center(221,508) ✅ 汚染なし
	Rect2(335, 382, 342, 260),  # FRAME_WIDE:   center(506,512) ✅ 汚染なし・両端30px余裕
	Rect2(648, 298, 260, 379),  # FRAME_TALL:   center(777,488) ✅ 汚染なし（縦長でフル表示）
	Rect2(900, 376, 260, 260),  # FRAME_LEFT:   center(1029,506) ✅ 汚染なし
	Rect2(1207,380, 260, 260),  # FRAME_RIGHT:  center(1337,510) ✅ 汚染なし
]

const SIZE_GRAVITY = {
	1: 0.25, 2: 0.24, 3: 0.23, 4: 0.22,
	5: 0.21, 6: 0.20, 7: 0.19, 8: 0.18,
	9: 0.17, 10: 0.16
}

const AIR_RESISTANCE = 0.0008
const ANGULAR_AIR_RESISTANCE = 0.15
const SETTLE_SPEED = 25.0
const SETTLE_DAMP = 8.0

var sprite: Sprite2D
var col: CollisionShape2D
var sound: AudioStreamPlayer2D
var base_scale: Vector2 = Vector2.ONE
var prev_velocity: Vector2 = Vector2.ZERO

var bubbles_tex: Texture2D = null
var deform_tween: Tween = null
var current_frame: int = FRAME_CIRCLE

func _ready():
	sprite = _find_child_of_type("Sprite2D")
	col = _find_child_of_type("CollisionShape2D")
	sound = _find_child_of_type("AudioStreamPlayer2D")

	set_deferred("contact_monitor", true)
	set_deferred("max_contacts_reported", 8)
	set_deferred("can_sleep", true)

	lock_rotation = false
	gravity_scale = SIZE_GRAVITY.get(bubble_size, 0.20)

	mass = 0.08
	var mat = PhysicsMaterial.new()
	mat.bounce = 0.75
	mat.friction = 0.5
	physics_material_override = mat
	linear_damp = 0.0
	angular_damp = 2.0

	call_deferred("_connect_signals")

	var radius = SIZE_RADIUS.get(bubble_size, 20)
	if col:
		var new_shape = CircleShape2D.new()
		new_shape.radius = radius
		col.shape = new_shape

	# テクスチャ読み込み
	if ResourceLoader.exists(BUBBLES_TEX):
		bubbles_tex = load(BUBBLES_TEX)

	if sprite and bubbles_tex:
		var scale_factor = float(radius) / TEXTURE_EFFECTIVE_HALF
		base_scale = Vector2(scale_factor, scale_factor)
		sprite.offset = Vector2(SPRITE_OFFSET_X, SPRITE_OFFSET_Y)
		sprite.rotation = 0.0
		sprite.modulate = Color(1, 1, 1, BUBBLE_ALPHA)
		_set_frame(FRAME_CIRCLE)

func _connect_signals():
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)

# ★ フレーム切り替え（バブル実測位置ベースのAtlas切り出し）
func _set_frame(frame: int):
	if not sprite or not bubbles_tex:
		return
	current_frame = frame
	var atlas = AtlasTexture.new()
	atlas.atlas = bubbles_tex
	atlas.region = FRAME_REGIONS[frame]
	sprite.texture = atlas
	sprite.scale = base_scale


func _physics_process(delta):
	if is_popping:
		prev_velocity = Vector2.ZERO
		return

	var speed = linear_velocity.length()
	if speed > 0.1:
		apply_central_force(-linear_velocity.normalized() * AIR_RESISTANCE * speed * speed)
	if abs(angular_velocity) > 0.01:
		apply_torque(-sign(angular_velocity) * ANGULAR_AIR_RESISTANCE * angular_velocity * angular_velocity)
	if speed < SETTLE_SPEED and speed > 0.1:
		linear_velocity = linear_velocity * (1.0 - delta * SETTLE_DAMP * (1.0 - speed / SETTLE_SPEED))
	if speed < 2.0:
		linear_velocity = Vector2.ZERO

	# 衝突検出
	var prev_speed = prev_velocity.length()
	if prev_speed > 20.0:
		var vel_change = linear_velocity - prev_velocity
		var impact = vel_change.length()
		if impact > 30.0:
			_on_impact(prev_velocity, linear_velocity, impact)

	prev_velocity = linear_velocity

func _process(_delta):
	if is_popping or not sprite:
		return
	if deform_tween and deform_tween.is_running():
		return
	# 静止中は真円に戻す
	if current_frame != FRAME_CIRCLE:
		_animate_to_frame(FRAME_CIRCLE, 0.3)

func _on_impact(vel_before: Vector2, vel_after: Vector2, impact: float):
	# 衝突方向から適切なフレームを選ぶ
	var hit_normal = (vel_after - vel_before).normalized()
	var angle = hit_normal.angle()  # -PI〜PI

	# 衝突法線からフレームを決定
	var frame: int
	var abs_angle = abs(angle)
	if abs_angle < PI / 4.0 or abs_angle > 3.0 * PI / 4.0:
		# ほぼ水平衝突 → 縦伸び
		frame = FRAME_TALL
	elif abs_angle > PI / 4.0 and abs_angle < 3.0 * PI / 4.0:
		# ほぼ垂直衝突（床・天井）→ 横伸びフレームで潰れ表現
		_animate_to_frame(FRAME_WIDE, 0.08)
		return
	else:
		frame = FRAME_WIDE

	_animate_to_frame(frame, 0.08)


func _animate_to_frame(frame: int, duration: float):
	if deform_tween:
		deform_tween.kill()
	if not sprite:
		return

	# 連続衝突時の乱れ防止：スケールをベースに戻してから開始
	sprite.scale = base_scale
	_set_frame(frame)

	# 衝突方向に応じたスケール誇張（泡らしい弾力感）
	var peak_scale := base_scale
	if frame == FRAME_WIDE:
		# 床・天井衝突：横に広がり縦に縮む
		peak_scale = Vector2(base_scale.x * 1.12, base_scale.y * 0.88)
	elif frame == FRAME_TALL:
		# 壁衝突：縦に伸び横に縮む
		peak_scale = Vector2(base_scale.x * 0.88, base_scale.y * 1.12)
	elif frame != FRAME_CIRCLE:
		# 斜め衝突：わずかに膨らむ
		peak_scale = base_scale * 1.06

	deform_tween = create_tween()
	if frame != FRAME_CIRCLE:
		# 変形ピークへ素早く到達
		deform_tween.tween_property(sprite, "scale", peak_scale, duration) \
			.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		# エラスティックでゆっくり真円スケールに戻る（ここが「泡感」）
		deform_tween.tween_property(sprite, "scale", base_scale, 0.4) \
			.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_ELASTIC)
		deform_tween.tween_callback(func():
			if sprite: sprite.scale = base_scale
			_set_frame(FRAME_CIRCLE)
		)
	else:
		# 静止復帰：スケールをエラスティックでリセット
		deform_tween.tween_property(sprite, "scale", base_scale, duration) \
			.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_ELASTIC)
		deform_tween.tween_callback(func():
			if sprite: sprite.scale = base_scale
		)

func _find_child_of_type(type_name: String) -> Node:
	for child in get_children():
		if child.get_class() == type_name:
			return child
	return null

func _on_body_entered(body):
	if body.has_method("get_bubble_size"):
		if not is_merging and not body.is_merging:
			_try_merge(body)

func _try_merge(other):
	var other_size = other.get_bubble_size()
	var tolerance = GameData.get_tolerance()
	var size_diff = abs(bubble_size - other_size) / float(max(bubble_size, other_size))
	if size_diff <= tolerance and bubble_size < MAX_SIZE:
		is_merging = true
		other.is_merging = true
		var new_size = max(bubble_size, other_size) + 1
		_do_merge(other, new_size)

func _do_merge(other, new_size: int):
	var merge_pos = (position + other.position) / 2.0
	_play_se(SE_MERGE)
	GameData.add_score(new_size)
	var game = _find_game()
	if game:
		game.on_bubble_merged(self, other, new_size, merge_pos)
	else:
		var s = load("res://scenes/Bubble.tscn")
		if s:
			var nb = s.instantiate()
			nb.bubble_size = new_size
			nb.position = merge_pos
			get_parent().add_child(nb)
		other.queue_free()
		queue_free()

func _find_game() -> Node:
	var p = get_parent()
	while p:
		if p.has_method("on_bubble_merged"):
			return p
		p = p.get_parent()
	return null

func get_bubble_size() -> int:
	return bubble_size

func set_needle_mode(enabled: bool):
	if sprite:
		sprite.modulate = Color(1.0, 0.6, 0.6, BUBBLE_ALPHA) if enabled else Color(1, 1, 1, BUBBLE_ALPHA)

func is_sleeping_or_slow() -> bool:
	return linear_velocity.length() < 20.0

func pop():
	if is_popping:
		return
	is_popping = true
	if deform_tween:
		deform_tween.kill()
	_play_se(SE_POP)
	var game_ref = _find_game()
	var self_ref = weakref(self)
	if sprite:
		var current_scale = sprite.scale
		var burst_scale = current_scale * 1.6
		if col:
			col.set_deferred("disabled", true)
		freeze = true
		var tween = create_tween()
		tween.set_parallel(true)
		tween.tween_property(sprite, "scale", burst_scale, 0.18)\
			.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)
		tween.tween_property(sprite, "modulate", Color(1, 1, 1, 0.0), 0.18)\
			.set_ease(Tween.EASE_IN)
		tween.set_parallel(false)
		tween.tween_callback(func():
			if is_instance_valid(game_ref) and game_ref.has_method("spawn_pop_effect"):
				game_ref.spawn_pop_effect(position, current_scale.x)
			var self_obj = self_ref.get_ref()
			if self_obj:
				self_obj.queue_free()
		)
	else:
		queue_free()

func _play_se(path: String):
	if not sound:
		return
	if ResourceLoader.exists(path):
		sound.stream = load(path)
		sound.play()
