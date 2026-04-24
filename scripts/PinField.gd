extends Node2D

# 釘の配置設定
const PIN_RADIUS = 6.0          # 釘の当たり判定半径
const PIN_VISUAL_RADIUS = 5.0   # 釘の見た目半径
const PIN_COLOR = Color(0.7, 0.7, 0.8, 0.9)

# フィールドの範囲（壁の内側）
const FIELD_LEFT = 60.0
const FIELD_RIGHT = 660.0
const FIELD_TOP = 280.0    # DangerLine以下
const FIELD_BOTTOM = 1100.0

# 難易度ごとの釘の数
const PIN_COUNT = {
	"Easy":   6,
	"Normal": 10,
	"Hard":   16
}

# 釘同士の最小距離
const MIN_PIN_DISTANCE = 80.0

var pins: Array = []

func _ready():
	_generate_pins()

func _generate_pins():
	# 既存の釘を削除
	for child in get_children():
		child.queue_free()
	pins.clear()

	var count = PIN_COUNT.get(GameData.difficulty, 10)
	var rng = RandomNumberGenerator.new()
	rng.randomize()

	var attempts = 0
	var placed = 0
	while placed < count and attempts < 500:
		attempts += 1
		var x = rng.randf_range(FIELD_LEFT, FIELD_RIGHT)
		var y = rng.randf_range(FIELD_TOP, FIELD_BOTTOM)
		var pos = Vector2(x, y)

		# 他の釘と近すぎないか確認
		var too_close = false
		for existing in pins:
			if pos.distance_to(existing) < MIN_PIN_DISTANCE:
				too_close = true
				break
		if too_close:
			continue

		pins.append(pos)
		_create_pin(pos)
		placed += 1

	print("[PinField] 釘配置完了 count=%d difficulty=%s" % [placed, GameData.difficulty])

func _create_pin(pos: Vector2):
	var pin = StaticBody2D.new()
	pin.position = pos

	# 当たり判定
	var col = CollisionShape2D.new()
	var shape = CircleShape2D.new()
	shape.radius = PIN_RADIUS
	col.shape = shape
	pin.add_child(col)

	# PhysicsMaterial（弾性あり）
	var mat = PhysicsMaterial.new()
	mat.bounce = 0.5
	mat.friction = 0.1
	pin.physics_material_override = mat

	# 見た目（小さい円）
	var draw = _PinDraw.new()
	draw.radius = PIN_VISUAL_RADIUS
	draw.color = PIN_COLOR
	pin.add_child(draw)

	add_child(pin)

# 釘の見た目を描画するカスタムノード
class _PinDraw extends Node2D:
	var radius: float = 5.0
	var color: Color = Color.WHITE

	func _draw():
		draw_circle(Vector2.ZERO, radius, color)
		# 光沢感
		draw_circle(Vector2(-radius * 0.25, -radius * 0.3), radius * 0.3, Color(1, 1, 1, 0.5))
