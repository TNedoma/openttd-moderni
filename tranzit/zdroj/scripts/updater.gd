class_name Updater
extends RefCounted
## Checks GitHub for a newer version and runs the PowerShell updater (Windows).

const VERSION_URL := "https://raw.githubusercontent.com/TNedoma/openttd-moderni/main/tranzit/verze.txt"

static func version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "0.0"))

static func newer(a: String, b: String) -> bool:
	var pa := a.split("."); var pb := b.split(".")
	for i in maxi(pa.size(), pb.size()):
		var x := int(pa[i]) if i < pa.size() else 0
		var y := int(pb[i]) if i < pb.size() else 0
		if x != y:
			return x > y
	return false

static func check(host: Node) -> void:
	if OS.get_name() != "Windows":
		return
	var dir := OS.get_executable_path().get_base_dir()
	if FileAccess.file_exists(dir + "/neaktualizovat.txt"):
		return
	var req := HTTPRequest.new()
	host.add_child(req)
	req.request_completed.connect(func(result, code, _h, body):
		req.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS or code != 200:
			return
		var v: String = body.get_string_from_utf8().strip_edges()
		if v.is_empty() or not newer(v, version()):
			return
		var dlg := ConfirmationDialog.new()
		dlg.title = "Je dostupná nová verze"
		dlg.dialog_text = "Je dostupný Tranzit %s (máš verzi %s).\n\nStáhnout a nainstalovat teď? Hra se zavře, aktualizuje a znovu spustí." % [v, version()]
		dlg.ok_button_text = "Ano"; dlg.cancel_button_text = "Ne"
		host.add_child(dlg)
		dlg.popup_centered()
		dlg.confirmed.connect(func():
			var script := dir + "/aktualizace.ps1"
			if FileAccess.file_exists(script):
				OS.create_process("powershell.exe", ["-NoProfile", "-ExecutionPolicy", "Bypass", "-File", script])
				host.get_tree().quit()
		)
	)
	req.request(VERSION_URL)
