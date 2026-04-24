extends Node2D

func _ready():
	pass

func _on_easy_pressed():
	GameData.difficulty = "Easy"
	get_tree().change_scene_to_file("res://scenes/Game.tscn")

func _on_normal_pressed():
	GameData.difficulty = "Normal"
	get_tree().change_scene_to_file("res://scenes/Game.tscn")

func _on_hard_pressed():
	GameData.difficulty = "Hard"
	get_tree().change_scene_to_file("res://scenes/Game.tscn")
