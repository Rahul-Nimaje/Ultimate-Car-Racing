extends Node
## Opens the race, or the showroom when the app wants to show a car.


func _ready() -> void:
	get_tree().change_scene_to_file.call_deferred("res://showroom.tscn" if Bridge.new().showing() else "res://main.tscn")
