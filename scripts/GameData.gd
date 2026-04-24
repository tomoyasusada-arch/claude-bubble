extends Node

var difficulty: String = "Normal"
var score: int = 0
var needle_count: int = 0
var bubble_limit: int = 20

const MERGE_TOLERANCE = {
	"Easy":   0.15,
	"Normal": 0.08,
	"Hard":   0.03
}

const NEEDLE_WARN_RATIO = {
	"Easy":   0.7,
	"Normal": 0.8,
	"Hard":   0.9
}

# ★ セーブファイルパス
const SAVE_PATH = "user://save_data.cfg"

# ★ 難易度別ハイスコア
var high_scores: Dictionary = {
	"Easy":   0,
	"Normal": 0,
	"Hard":   0
}

func _ready():
	load_data()

func get_tolerance() -> float:
	return MERGE_TOLERANCE[difficulty]

func get_warn_threshold() -> int:
	return int(bubble_limit * NEEDLE_WARN_RATIO[difficulty])

func add_score(bubble_size: int):
	var points = int(pow(2, bubble_size) * 10)
	score += points

func get_high_score() -> int:
	return high_scores.get(difficulty, 0)

func is_new_high_score() -> bool:
	return score > high_scores.get(difficulty, 0)

func reset_score():
	score = 0
	needle_count = 5

func finish_game():
	# ゲーム終了時にハイスコアを更新して保存
	if is_new_high_score():
		high_scores[difficulty] = score
		save_data()
		print("[GameData] ハイスコア更新 %s: %d" % [difficulty, score])

func save_data():
	var config = ConfigFile.new()
	config.set_value("highscores", "easy", high_scores["Easy"])
	config.set_value("highscores", "normal", high_scores["Normal"])
	config.set_value("highscores", "hard", high_scores["Hard"])
	var err = config.save(SAVE_PATH)
	if err != OK:
		print("[GameData] セーブ失敗 err=%d" % err)
	else:
		print("[GameData] セーブ完了")

func load_data():
	var config = ConfigFile.new()
	var err = config.load(SAVE_PATH)
	if err != OK:
		print("[GameData] セーブデータなし（初回起動）")
		return
	high_scores["Easy"]   = config.get_value("highscores", "easy", 0)
	high_scores["Normal"] = config.get_value("highscores", "normal", 0)
	high_scores["Hard"]   = config.get_value("highscores", "hard", 0)
	print("[GameData] ロード完了 HS Easy=%d Normal=%d Hard=%d" % [
		high_scores["Easy"], high_scores["Normal"], high_scores["Hard"]
	])
