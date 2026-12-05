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

static var _busy := false
static var _dialog_open := false

## Checks for a new version. manual = started by the button: always tells the result.
static func check(host: Node, manual := false) -> void:
	if _busy or _dialog_open:
		return
	var windows := OS.get_name() == "Windows"
	var dir := OS.get_executable_path().get_base_dir()
	if not manual and (not windows or FileAccess.file_exists(dir + "/neaktualizovat.txt")):
		return
	_busy = true
	var req := HTTPRequest.new()
	req.timeout = 15.0
	host.add_child(req)
	req.request_completed.connect(func(result, code, _h, body):
		_busy = false
		req.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS or code != 200:
			if manual and host.has_method("toast"):
				host.toast("Aktualizace se nepodařilo ověřit (bez připojení k internetu?).")
			return
		var v: String = body.get_string_from_utf8().strip_edges()
		if v.is_empty() or not newer(v, version()):
			if manual and host.has_method("toast"):
				host.toast("Máš nejnovější verzi (%s)." % version())
			return
		_dialog_open = true
		var dlg := ConfirmationDialog.new()
		dlg.title = "Je dostupná nová verze"
		dlg.dialog_text = "Je dostupný Tranzit %s (máš verzi %s).\n\nStáhnout a nainstalovat teď? Hra se zavře, aktualizuje a znovu spustí." % [v, version()]
		dlg.ok_button_text = "Ano"; dlg.cancel_button_text = "Později"
		host.add_child(dlg)
		dlg.popup_centered()
		dlg.canceled.connect(func(): _dialog_open = false; dlg.queue_free())
		dlg.confirmed.connect(func():
			_dialog_open = false
			var script := dir + "/aktualizace.ps1"
			if windows and FileAccess.file_exists(script):
				OS.create_process("powershell.exe", ["-NoProfile", "-ExecutionPolicy", "Bypass", "-File", script])
				host.get_tree().quit()
			elif host.has_method("toast"):
				host.toast("Chybí soubor aktualizace.ps1 ve složce hry.")
		)
	)
	# the query string avoids a cached copy of the version file
	if req.request(VERSION_URL + "?t=%d" % int(Time.get_unix_time_from_system())) != OK:
		_busy = false
		req.queue_free()
