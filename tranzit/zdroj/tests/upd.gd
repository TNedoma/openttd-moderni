extends SceneTree
var msg := ""
func toast(t: String) -> void: msg = t
func _init():
	var n := Node.new(); n.set_script(load("res://tests/updhost.gd")); root.add_child(n)
