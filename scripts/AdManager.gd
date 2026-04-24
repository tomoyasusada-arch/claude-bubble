extends Node

# =============================================
# AdManager.gd
# AdMobプラグイン導入前はすべてスタブ動作
# プラグイン導入後はコメントを外してIDを設定
# =============================================

# ★ AdMob広告ユニットID（実際のIDに差し替える）
# テスト用ID（実機テスト時はこちらを使う）
const INTERSTITIAL_ID_ANDROID = "ca-app-pub-3940256099942544/1033173712"
const INTERSTITIAL_ID_IOS     = "ca-app-pub-3940256099942544/4411468910"
const REWARDED_ID_ANDROID     = "ca-app-pub-3940256099942544/5224354917"
const REWARDED_ID_IOS         = "ca-app-pub-3940256099942544/1712485313"

# ★ 本番IDに差し替える時はここを変更
# const INTERSTITIAL_ID_ANDROID = "ca-app-pub-XXXXXXXXXXXXXXXX/XXXXXXXXXX"
# const INTERSTITIAL_ID_IOS     = "ca-app-pub-XXXXXXXXXXXXXXXX/XXXXXXXXXX"
# const REWARDED_ID_ANDROID     = "ca-app-pub-XXXXXXXXXXXXXXXX/XXXXXXXXXX"
# const REWARDED_ID_IOS         = "ca-app-pub-XXXXXXXXXXXXXXXX/XXXXXXXXXX"

# 広告プラグインが有効かどうか
var _plugin_available: bool = false
var _admob = null

# リワード広告の完了コールバック
var _reward_callback: Callable = Callable()

# インタースティシャルの準備状態
var _interstitial_loaded: bool = false

signal reward_earned()
signal reward_failed()

func _ready():
	_check_plugin()
	if _plugin_available:
		_setup_signals()
		_load_interstitial()
		_load_rewarded()
		print("[AdManager] AdMobプラグイン有効")
	else:
		print("[AdManager] AdMobプラグインなし（スタブモード）")

func _check_plugin():
	# Godot AdMobプラグインの存在確認
	if Engine.has_singleton("AdMob"):
		_admob = Engine.get_singleton("AdMob")
		_plugin_available = true

func _get_interstitial_id() -> String:
	if OS.get_name() == "iOS":
		return INTERSTITIAL_ID_IOS
	return INTERSTITIAL_ID_ANDROID

func _get_rewarded_id() -> String:
	if OS.get_name() == "iOS":
		return REWARDED_ID_IOS
	return REWARDED_ID_ANDROID

func _setup_signals():
	if not _admob:
		return
	# Poing Studios v3.x のシグナル名に合わせる
	# インタースティシャル
	if _admob.has_signal("interstitial_ad_closed"):
		_admob.interstitial_ad_closed.connect(_on_interstitial_closed)
	elif _admob.has_signal("interstitial_closed"):
		_admob.interstitial_closed.connect(_on_interstitial_closed)
	# リワード（v3.x: rewarded_ad_earned_reward / 旧: rewarded）
	if _admob.has_signal("rewarded_ad_earned_reward"):
		_admob.rewarded_ad_earned_reward.connect(_on_rewarded)
	elif _admob.has_signal("rewarded"):
		_admob.rewarded.connect(_on_rewarded)
	if _admob.has_signal("rewarded_ad_closed"):
		_admob.rewarded_ad_closed.connect(_on_rewarded_closed)

func _load_interstitial():
	if not _admob:
		return
	_admob.load_interstitial(_get_interstitial_id())
	print("[AdManager] インタースティシャル読み込み中")

func _load_rewarded():
	if not _admob:
		return
	_admob.load_rewarded(_get_rewarded_id())
	print("[AdManager] リワード広告読み込み中")

# =============================================
# 外部から呼ぶAPI
# =============================================

# ゲームオーバー後のインタースティシャル表示
func show_interstitial():
	if not _plugin_available:
		print("[AdManager] スタブ: インタースティシャル表示（実際には非表示）")
		return
	if _admob and _interstitial_loaded:
		_admob.show_interstitial()
	else:
		print("[AdManager] インタースティシャル未ロード")

# 針アイテム取得のリワード広告
# 完了したらcallbackを呼ぶ
func show_rewarded(callback: Callable):
	_reward_callback = callback
	if not _plugin_available:
		print("[AdManager] スタブ: リワード広告（スタブモードでは即座に報酬付与）")
		# スタブ時は即座に報酬付与（デバッグ用）
		await get_tree().create_timer(0.5).timeout
		callback.call()
		emit_signal("reward_earned")
		return
	if _admob:
		_admob.show_rewarded(_get_rewarded_id())
	else:
		print("[AdManager] リワード広告なし")
		emit_signal("reward_failed")

# =============================================
# シグナルハンドラ
# =============================================

func _on_interstitial_closed():
	print("[AdManager] インタースティシャル閉じた → 次をロード")
	_interstitial_loaded = false
	_load_interstitial()

func _on_rewarded(_currency = null, _amount = null):
	# v3.x: rewarded_ad_earned_reward(currency, amount) / 旧: rewarded(currency, amount)
	print("[AdManager] リワード付与")
	if _reward_callback.is_valid():
		_reward_callback.call()
	emit_signal("reward_earned")
	_reward_callback = Callable()

func _on_rewarded_closed():
	print("[AdManager] リワード広告閉じた → 次をロード")
	_load_rewarded()
