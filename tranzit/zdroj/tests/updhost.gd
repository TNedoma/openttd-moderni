extends Node
func toast(t: String) -> void:
	print("UPD ", t); get_tree().quit()
func _ready():
	Updater.check(self, true)
	await get_tree().create_timer(20.0).timeout
	print("UPD dialog or timeout; children: ", get_child_count()); get_tree().quit()
