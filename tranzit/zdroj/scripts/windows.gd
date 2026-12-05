class_name Windows
extends RefCounted
## Company windows after OpenTTD: vehicle list, vehicle detail, graphs, news history, cheats.
## Every function takes the main node (it owns the window frame and the game).

const KINDS := [["", "Vše"], ["bus", "Autobusy"], ["truck", "Nákladní auta"], ["tram", "Tramvaje"], ["metro", "Metro"], ["train", "Vlaky"], ["ship", "Lodě"], ["air", "Letadla"]]
const GRAPHS := [["money", "Peníze na účtu"], ["income", "Tržby za měsíc"], ["value", "Hodnota firmy"], ["pass", "Cestující za měsíc"], ["rating", "Hodnocení na burze"], ["fleet", "Počet vozidel"]]

static func _label(text: String, size := 15, col := Color(1, 1, 1)) -> Label:
	var l := Label.new(); l.text = text
	l.add_theme_font_size_override("font_size", size); l.add_theme_color_override("font_color", OttdTheme.ink(col))
	return l

static func status(g: Game, v) -> String:
	if v.lost: return "nenašlo cestu"
	if v.stopped: return "zastaveno"
	if not (v is Aircraft) and v.broken > 0.0: return "porucha"
	if v is Aircraft: return "v hangáru" if v.in_hangar else ("letí" if v.flying else "na letišti")
	if v.to_depot: return "jede do depa"
	if v.loading: return "čeká na náklad"
	return "jede"

static func position(v) -> Vector3:
	if v is Train:
		return v.cars[0].global_position if not v.cars.is_empty() else Vector3.ZERO
	return v.global_position

## ---------------------------------------------------------------- vehicle list
static func vehicles(m, kind := "", sort := "profit") -> void:
	var g: Game = m.game
	var body: VBoxContainer = m._window("Vozidla", 860)
	var bar := HBoxContainer.new(); body.add_child(bar)
	for k in KINDS:
		var b := Button.new(); b.text = k[1]; b.toggle_mode = true; b.button_pressed = k[0] == kind
		var kk: String = k[0]
		b.pressed.connect(func(): vehicles(m, kk, sort))
		bar.add_child(b)
	var sbar := HBoxContainer.new(); body.add_child(sbar)
	sbar.add_child(_label("Řadit podle: ", 14, Color(0.75, 0.8, 0.86)))
	for s in [["profit", "zisku"], ["age", "stáří"], ["rel", "spolehlivosti"], ["line", "linky"]]:
		var b := Button.new(); b.text = s[1]; b.toggle_mode = true; b.button_pressed = s[0] == sort
		var ss: String = s[0]
		b.pressed.connect(func(): vehicles(m, kind, ss))
		sbar.add_child(b)
	var groups := {}
	for l in g.lines:
		if l.alive and int(l.get("owner", 0)) == 0 and str(l.get("group", "")) != "": groups[str(l.group)] = true
	if not groups.is_empty():
		var gb := HFlowContainer.new(); body.add_child(gb)
		gb.add_child(_label("Skupina: ", 14, Color(0.75, 0.8, 0.86)))
		for gname in [""] + groups.keys():
			var b := Button.new(); b.text = "všechny" if gname == "" else str(gname); b.toggle_mode = true; b.button_pressed = m.get("veh_group") == gname
			var gv: String = gname
			b.pressed.connect(func():
				m.veh_group = gv; vehicles(m, kind, sort))
			gb.add_child(b)
	var list: Array = []
	for v in Fleet.all(g):
		if (kind == "" or Fleet.kind_of(g, v) == kind) and (m.veh_group == "" or str(g.lines[v.line_index].get("group", "")) == m.veh_group): list.append(v)
	match sort:
		"profit": list.sort_custom(func(a, b): return a.profit_last + a.profit_year > b.profit_last + b.profit_year)
		"age": list.sort_custom(func(a, b): return a.bought < b.bought)
		"rel": list.sort_custom(func(a, b): return a.rel < b.rel)
		"line": list.sort_custom(func(a, b): return a.line_index < b.line_index)
	var total := 0
	for v in list: total += int(v.profit_year)
	body.add_child(_label("Vozidel: %d, zisk letos celkem: %s" % [list.size(), Game.fmt_money(total)], 15))
	if list.is_empty():
		body.add_child(_label("Zatím žádná vozidla. Postav linku a kup na ni vozidlo v okně Linky.", 15, Color(0.75, 0.8, 0.86)))
	for v in list:
		var b := Button.new(); b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.clip_text = true
		b.text = "%s  |  %s  |  %d let  |  spolehlivost %d %%  |  letos %s, loni %s  |  %s" % [Fleet.vname(v), g.lines[v.line_index].name, Fleet.age(g, v), int(v.rel * 100), Game.fmt_money(v.profit_year), Game.fmt_money(v.profit_last), status(g, v)]
		if v.lost or (not (v is Aircraft) and v.broken > 0.0): b.add_theme_color_override("font_color", Color(0.7, 0.08, 0.05))
		elif v.profit_last < 0 and Fleet.age(g, v) >= 2: b.add_theme_color_override("font_color", Color(0.55, 0.35, 0.0))
		b.pressed.connect(func(): vehicle(m, v))
		body.add_child(b)

## ---------------------------------------------------------------- vehicle detail
static func vehicle(m, v) -> void:
	if not is_instance_valid(v): vehicles(m); return
	var g: Game = m.game
	var l: Dictionary = g.lines[v.line_index]
	var k := Fleet.kind_of(g, v)
	var body: VBoxContainer = m._window(Fleet.vname(v), 700)
	var life: int = Fleet.LIFE.get(k, 20)
	var t := "Linka: %s\nStav: %s\nRok výroby: %d (stáří %d let, životnost %d let)\nSpolehlivost: %d %%\nZisk letos: %s, loni: %s\n" % [l.name, status(g, v), int(v.bought), Fleet.age(g, v), life, int(v.rel * 100), Game.fmt_money(v.profit_year), Game.fmt_money(v.profit_last)]
	if v is Train:
		t += "Rychlost: %d km/h, výkon: %d kW, palivo: %s\nVagony: %d× %s\n" % [int(v.loco.vmax), int(v.loco.power) * v.n_locos, {"coal": "uhlí", "diesel": "nafta", "electric": "elektřina"}.get(v.loco.fuel, str(v.loco.fuel)), v.wagons.size(), v.wagon.name]
	elif v is Aircraft:
		t += "Rychlost: %d km/h, míst: %d, dolet: %d km, potřebná dráha: %d m\nLetů: %d, do údržby zbývá: %d měs.\n" % [int(v.model.speed), int(v.model.cap), int(v.model.get("range", 0)), int(v.model.get("runway", 0)), v.flights, maxi(0, int(Settings.air_maint - v.months_since_maint))]
	else:
		t += "Rychlost: %d km/h, kapacita: %d\n" % [int(v.model.speed), int(v.model.cap)]
	body.add_child(_label(t, 15))
	var row := HBoxContainer.new(); body.add_child(row)
	var add := func(text: String, tip: String, fn: Callable) -> void:
		var b := Button.new(); b.text = text; b.tooltip_text = tip; b.pressed.connect(fn); row.add_child(b)
	add.call("Ukázat", "Přesune pohled na vozidlo.", func(): m.rig.look_at_point(position(v)))
	add.call("Rozjet" if v.stopped else "Zastavit", "Zastavené vozidlo stojí, dokud ho nerozjedeš.", func():
		v.stopped = not v.stopped; vehicle(m, v))
	if not (v is Aircraft):
		add.call("Do depa", "Vozidlo zajede do nejbližšího depa na servis.", func():
			v.to_depot = true; vehicle(m, v))
	add.call("Klonovat", "Koupí stejné vozidlo na stejnou linku.", func():
		if Fleet.clone(g, v): Sound.play("cash")
		vehicle(m, v))
	var suc := Fleet.successor(g, v)
	var cur_name: String = v.loco.name if v is Train else v.model.name
	if not suc.is_empty() and suc.name != cur_name:
		add.call("Vyměnit za %s" % suc.name, "Výměna za nejnovější model. Staré vozidlo se odečte ve 30 % ceny.", func():
			if Fleet.renew(g, v): Sound.play("cash")
			else: m.toast("Na výměnu nemáš dost peněz.")
			vehicle(m, v))
	add.call("Prodat", "Prodá vozidlo za 30 % ceny.", func():
		g.sell_vehicle(v); Sound.play("cash"); vehicles(m))
	if v is Train:
		body.add_child(_label("\nPřestavba vagonů (15 % ceny vagonu)", 17))
		var fl := HFlowContainer.new(); body.add_child(fl)
		for w in Train.WAGONS:
			if w.name == v.wagon.name: continue
			var b := Button.new(); b.text = w.name
			var ww: Dictionary = w
			b.pressed.connect(func():
				Fleet.refit(g, v, ww); vehicle(m, v))
			fl.add_child(b)
	var gr := HBoxContainer.new(); body.add_child(gr)
	gr.add_child(_label("Skupina linky: ", 15))
	var gle := LineEdit.new(); gle.text = str(l.get("group", "")); gle.placeholder_text = "např. Příměstské, Uhlí, Expresy"; gle.custom_minimum_size = Vector2(300, 0); gle.max_length = 24
	gle.text_changed.connect(func(t: String): l["group"] = t.strip_edges())
	gr.add_child(gle)
	body.add_child(_label("\nJízdní řád linky", 17))
	var ir := HBoxContainer.new(); body.add_child(ir)
	ir.add_child(_label("Odjezd z první zastávky každých ", 15))
	var sp := SpinBox.new(); sp.min_value = 0; sp.max_value = 60; sp.step = 1; sp.value = float(l.get("interval", 0)); sp.suffix = "dní"
	sp.tooltip_text = "0 = bez intervalu, vozidla jedou hned. Jinak čekají, aby mezi nimi byl stejný odstup."
	sp.value_changed.connect(func(x: float): l["interval"] = x)
	ir.add_child(sp)
	var names: Array = []
	for si in l.stops: names.append(str(g.stops[si].name))
	var sl := _label("Zastávky: %s" % " → ".join(names), 14, Color(0.75, 0.8, 0.86)); sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(sl)
	var back := Button.new(); back.text = "← Seznam vozidel"; back.pressed.connect(func(): vehicles(m, k)); body.add_child(back)

## ---------------------------------------------------------------- graphs
class Graph extends Control:
	var data: PackedFloat64Array = PackedFloat64Array()
	var labels: PackedStringArray = PackedStringArray()
	var money := true
	func _draw() -> void:
		var r := Rect2(Vector2(90, 10), size - Vector2(100, 40))
		draw_rect(r, Color(0.08, 0.1, 0.13), true)
		var font := get_theme_default_font()
		if data.size() < 2:
			draw_string(font, r.position + Vector2(20, 40), "Graf se objeví po dvou měsících hry.", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.8, 0.84, 0.9))
			return
		var lo := 0.0; var hi := 1.0
		for v in data:
			lo = minf(lo, v); hi = maxf(hi, v)
		if hi - lo < 1.0: hi = lo + 1.0
		for i in 5:
			var f := i / 4.0
			var y := r.position.y + r.size.y * (1.0 - f)
			draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(1, 1, 1, 0.12), 1.0)
			var val := lo + (hi - lo) * f
			draw_string(font, Vector2(4, y + 5), Game.fmt_money(int(val)) if money else str(int(val)), HORIZONTAL_ALIGNMENT_LEFT, 84, 12, Color(0.08, 0.08, 0.1))
		if lo < 0.0:
			var y0 := r.position.y + r.size.y * (1.0 - (0.0 - lo) / (hi - lo))
			draw_line(Vector2(r.position.x, y0), Vector2(r.end.x, y0), Color(1, 0.5, 0.4, 0.7), 1.5)
		var pts := PackedVector2Array()
		for i in data.size():
			pts.append(Vector2(r.position.x + r.size.x * i / float(data.size() - 1), r.position.y + r.size.y * (1.0 - (data[i] - lo) / (hi - lo))))
		draw_polyline(pts, Color(0.35, 0.8, 1.0), 2.5, true)
		var step := maxi(1, data.size() / 6)
		for i in range(0, data.size(), step):
			draw_string(font, Vector2(pts[i].x - 16, r.end.y + 18), labels[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.08, 0.08, 0.1))

static func graphs(m, key := "money") -> void:
	var g: Game = m.game
	var body: VBoxContainer = m._window("Grafy firmy", 860)
	var bar := HFlowContainer.new(); body.add_child(bar)
	for gr in GRAPHS:
		var b := Button.new(); b.text = gr[1]; b.toggle_mode = true; b.button_pressed = gr[0] == key
		var kk: String = gr[0]
		b.pressed.connect(func(): graphs(m, kk))
		bar.add_child(b)
	var c := Graph.new(); c.custom_minimum_size = Vector2(800, 340)
	c.money = key in ["money", "income", "value"]
	for h in g.history:
		c.data.append(float(h.get(key, 0)))
		c.labels.append("%d/%d" % [int(h.m), int(h.y) % 100])
	body.add_child(c)
	if not g.history.is_empty():
		var h: Dictionary = g.history[g.history.size() - 1]
		body.add_child(_label("Poslední měsíc: peníze %s, tržby %s, hodnota firmy %s, cestující %d, vozidel %d" % [Game.fmt_money(int(h.money)), Game.fmt_money(int(h.income)), Game.fmt_money(int(h.value)), int(h.pass), int(h.fleet)], 14, Color(0.75, 0.8, 0.86)))

## ---------------------------------------------------------------- news history
static func news(m) -> void:
	var g: Game = m.game
	var body: VBoxContainer = m._window("Zprávy", 760)
	if g.news.is_empty():
		body.add_child(_label("Zatím žádné zprávy.", 15, Color(0.75, 0.8, 0.86)))
	for i in range(g.news.size() - 1, -1, -1):
		var n: Array = g.news[i]
		var l := _label("%s   %s" % [n[0], n[1]], 14)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(l)

## ---------------------------------------------------------------- cheats
static func cheats(m) -> void:
	var g: Game = m.game
	var body: VBoxContainer = m._window("Cheaty", 520)
	body.add_child(_label("Pro zkoušení hry. Použité cheaty se zapíšou do uložené hry.", 14, Color(0.75, 0.8, 0.86)))
	var add := func(text: String, fn: Callable) -> void:
		var b := Button.new(); b.text = text; b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(func():
			fn.call(); g.cheated = true; cheats(m))
		body.add_child(b)
	add.call("Přidat 10 000 000 Kč", func(): g.money += 10000000)
	add.call("Přidat 1 000 000 000 Kč", func(): g.money += 1000000000)
	add.call("Posunout rok o 1 dopředu (teď %d)" % g.year, func(): g.year += 1)
	add.call("Posunout rok o 10 dopředu", func(): g.year += 10)
	add.call("Posunout rok o 10 zpět", func(): g.year = maxi(1900, g.year - 10))
	add.call("Poruchy vozidel: %s" % ["žádné", "omezené", "běžné"][Settings.breakdowns], func(): Settings.breakdowns = (Settings.breakdowns + 1) % 3)
	add.call("Opravit všechna vozidla (spolehlivost 100 %)", func():
		for v in Fleet.all(g):
			v.rel = 1.0
			if not (v is Aircraft): v.broken = 0.0)
	if g.cheated: body.add_child(_label("V této hře už byly cheaty použité.", 14, Color(1.0, 0.85, 0.4)))

## ---------------------------------------------------------------- companies and league table
static func league(m) -> void:
	var g: Game = m.game
	g.ensure_companies()
	var body: VBoxContainer = m._window("Firmy a žebříček", 760)
	var rows: Array = []
	for ci in g.companies.size():
		var co: Dictionary = g.companies[ci]
		var nl := 0; var nv := 0
		for l in g.lines:
			if l.alive and int(l.get("owner", 0)) == ci:
				nl += 1; nv += l.buses.size()
		var st: Dictionary = co.state if ci != g.company else {"money": g.money, "loan": g.loan, "rating": g.rating}
		rows.append([g.value_of(ci), ci, nl, nv, st])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	var place := 1
	for r in rows:
		var co: Dictionary = g.companies[r[1]]
		var st: Dictionary = r[4]
		var col := Color(1, 1, 1)
		var parts: PackedStringArray = str(co.colour).split(",")
		if parts.size() == 3: col = Color(float(parts[0]), float(parts[1]), float(parts[2])).lightened(0.45)
		var head := _label("%d. %s%s" % [place, co.name, "  (ty)" if r[1] == 0 else ("  – zkrachovala" if co.get("dead", false) else "")], 19, col)
		body.add_child(head)
		if r[1] == 0:
			var er := HBoxContainer.new(); body.add_child(er)
			er.add_child(_label("Název: ", 14, Color(0.75, 0.8, 0.86)))
			var le := LineEdit.new(); le.text = co.name; le.custom_minimum_size = Vector2(220, 0); le.max_length = 28
			le.text_submitted.connect(func(t: String):
				if t.strip_edges() != "": co.name = t.strip_edges()
				league(m))
			er.add_child(le)
			er.add_child(_label("   Barva: ", 14, Color(0.75, 0.8, 0.86)))
			for lc in Game.LINE_COLOURS:
				var cb := ColorRect.new(); cb.custom_minimum_size = Vector2(22, 22); cb.color = Minimap._col(lc)
				var lcs: String = lc
				cb.gui_input.connect(func(e: InputEvent):
					if e is InputEventMouseButton and e.pressed:
						co.colour = lcs; league(m))
				er.add_child(cb)
		var txt := "Hodnota firmy: %s   |   peníze: %s   |   úvěr: %s\nLinky: %d   |   vozidla: %d   |   hodnocení na burze: %d" % [Game.fmt_money(int(r[0])), Game.fmt_money(int(st.money)), Game.fmt_money(int(st.loan)), r[2], r[3], int(st.rating)]
		if co.get("ai", false): txt += "\nPovaha: %s – %s" % [co.style, Rival.STYLE_INFO.get(co.style, "")]
		body.add_child(_label(txt + "\n", 14, Color(0.8, 0.84, 0.9)))
		place += 1
	if g.companies.size() == 1:
		body.add_child(_label("Hraješ bez konkurence. Konkurenty zvolíš při zakládání nové hry.", 14, Color(0.75, 0.8, 0.86)))

## ---------------------------------------------------------------- goals
static func goals(m) -> void:
	var g: Game = m.game
	var body: VBoxContainer = m._window("Cíle firmy", 700)
	body.add_child(_label("Splněno %d z %d. Za každý cíl dostaneš odměnu." % [g.goals_done.size(), Game.GOALS.size()], 15, Color(0.75, 0.8, 0.86)))
	for gl in Game.GOALS:
		var done: bool = g.goals_done.has(gl[0])
		var row := HBoxContainer.new(); body.add_child(row)
		var l := _label(("✔ " if done else "○ ") + str(gl[1]), 16, Color(0.55, 0.9, 0.55) if done else Color(1, 1, 1))
		l.custom_minimum_size = Vector2(360, 0); row.add_child(l)
		if done:
			row.add_child(_label("splněno v roce %d" % int(g.goals_done[gl[0]]), 14, Color(0.75, 0.8, 0.86)))
		else:
			var pr: Array = g.goal_progress(gl[0])
			var pb := ProgressBar.new(); pb.custom_minimum_size = Vector2(160, 18); pb.max_value = 1.0; pb.value = clampf(float(pr[0]) / maxf(float(pr[1]), 1.0), 0.0, 1.0); pb.show_percentage = false
			row.add_child(pb)
			row.add_child(_label("  odměna %s" % Game.fmt_money(int(int(gl[2]) * g.cost_index())), 14, Color(0.75, 0.8, 0.86)))

## ---------------------------------------------------------------- saved sections (blueprints)
static func blueprints(m) -> void:
	var g: Game = m.game
	var body: VBoxContainer = m._window("Uložené sekce", 700)
	body.add_child(_label("Zkopírovanou sekci (Ctrl+C) si tu uložíš a vložíš ji kdykoli znovu, i v jiné hře.", 14, Color(0.75, 0.8, 0.86)))
	var row := HBoxContainer.new(); body.add_child(row)
	var le := LineEdit.new(); le.placeholder_text = "název sekce, třeba Nádraží 4 koleje"; le.custom_minimum_size = Vector2(340, 0); le.max_length = 40
	row.add_child(le)
	var sv := Button.new(); sv.text = "Uložit právě zkopírovanou sekci"
	sv.disabled = Blueprint.is_empty(m.blueprint)
	sv.tooltip_text = "Nejdřív něco zkopíruj (Ctrl+C)." if sv.disabled else "Uloží sekci tak, jak je teď otočená."
	var do_save := func() -> void:
		if Blueprint.save(m.blueprint, le.text): m.toast("Sekce uložena: %s" % le.text.strip_edges())
		else: m.toast("Napiš název sekce.")
		blueprints(m)
	sv.pressed.connect(do_save)
	le.text_submitted.connect(func(_t: String): do_save.call())
	row.add_child(sv)
	if not Blueprint.is_empty(m.blueprint):
		body.add_child(_label("Ve schránce: %d úseků, %d návěstidel, %d × %d políček, cena asi %s" % [m.blueprint.runs.size(), m.blueprint.signals.size(), int(m.blueprint.w), int(m.blueprint.h), Game.fmt_money(Blueprint.cost(g, m.blueprint))], 14))
	var names := Blueprint.saved()
	body.add_child(_label("\nUložené sekce: %d" % names.size(), 17))
	for n in names:
		var bp := Blueprint.load_saved(n)
		if bp.is_empty(): continue
		var r := HBoxContainer.new(); body.add_child(r)
		var l := _label("%s  –  %d × %d políček, %d úseků, asi %s" % [n, int(bp.w), int(bp.h), bp.runs.size(), Game.fmt_money(Blueprint.cost(g, bp))], 15)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; l.clip_text = true; r.add_child(l)
		var nn: String = n
		var use := Button.new(); use.text = "Vložit"
		use.pressed.connect(func():
			m.blueprint = Blueprint.load_saved(nn)
			m._close_win(); m.set_tool(m.Tool.PASTE)
			m.toast("Sekce %s: klikni, kam ji vložit. R otáčí." % nn))
		r.add_child(use)
		var del := Button.new(); del.text = "Smazat"
		del.pressed.connect(func():
			Blueprint.delete_saved(nn); blueprints(m))
		r.add_child(del)

## ---------------------------------------------------------------- depot: buy vehicles like in OpenTTD
const KIND_NAMES := {"bus": "Autobusy", "truck": "Nákladní auta", "tram": "Tramvaje", "ship": "Lodě", "train": "Vlaky", "air": "Letadla", "metro": "Metro"}

static func _kind_lines(g: Game, kind: String) -> Array:
	var out: Array = []
	for li in g.lines.size():
		var l: Dictionary = g.lines[li]
		if l.alive and l.kind == kind and int(l.get("owner", 0)) == 0: out.append(li)
	return out

static func _new_line(m, kind: String, model: Dictionary) -> void:
	m._close_win()
	m._set_param(m.Tool.LINE, kind)
	m.set_tool(m.Tool.LINE)
	m.pending_model = model
	m._update_line_bar()
	m.toast("Klikej na zastávky v pořadí, jak má linka jet. Pak dole stiskni Dokončit linku.")

static func depot(m, di: int) -> void:
	var g: Game = m.game
	var dp: Dictionary = g.depots[di]
	var kinds: Array = ["train"] if dp.get("rail", false) else (["ship"] if dp.get("ship", false) else ["bus", "truck", "tram"])
	buy_window(m, "Vlakové depo" if dp.get("rail", false) else ("Lodní depo" if dp.get("ship", false) else "Depo"), kinds)

static func buy_window(m, title: String, kinds: Array) -> void:
	var g: Game = m.game
	var body: VBoxContainer = m._window(title, 820)
	body.add_child(_label("Vyber vozidlo. Pak zvolíš linku, po které pojede, nebo naklikáš novou.", 14, Color(0.75, 0.8, 0.86)))
	for kind in kinds:
		body.add_child(_label("\n" + str(KIND_NAMES.get(kind, kind)), 19))
		if kind == "train":
			var lines := _kind_lines(g, "train")
			var locos := Train.loco_models(g.year)
			if locos.is_empty():
				body.add_child(_label("V roce %d není žádná lokomotiva." % g.year, 15)); continue
			var names: Array = []
			for lm in locos: names.append("%s (%d km/h, %s)" % [lm.name, int(lm.vmax), Game.fmt_money(int(float(lm.price) * g.cost_index()))])
			var ll := _label("Lokomotivy v roce %d: %s" % [g.year, ", ".join(names)], 14); ll.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			body.add_child(ll)
			for li in lines:
				var b := Button.new(); b.alignment = HORIZONTAL_ALIGNMENT_LEFT
				b.text = "Sestavit vlak na linku: %s (%d vlaků)" % [g.lines[li].name, g.lines[li].buses.size()]
				var lv: int = li
				b.pressed.connect(func(): m._close_win(); m._train_dialog(lv))
				body.add_child(b)
			var nb := Button.new(); nb.text = "Nová vlaková linka – naklikat nádraží, pak sestavíš vlak"; nb.alignment = HORIZONTAL_ALIGNMENT_LEFT
			nb.pressed.connect(func(): _new_line(m, "train", {}))
			body.add_child(nb)
			continue
		var models: Array = g.current_models(kind)
		if models.is_empty():
			body.add_child(_label("V roce %d zatím nic.%s" % [g.year, " Tramvaje potřebují tramvajovou trať." if kind == "tram" else ""], 14, Color(0.75, 0.8, 0.86))); continue
		for mo in models:
			var b := Button.new(); b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.text = "%s  –  %s %d, %d km/h, %s" % [mo.name, "nosnost (t)" if mo.get("freight", false) or kind == "truck" else "míst", int(mo.cap), int(mo.speed), Game.fmt_money(int(float(mo.price) * g.cost_index()))]
			var mv: Dictionary = mo; var kv: String = kind
			b.pressed.connect(func(): pick_line(m, kv, mv, title, kinds))
			body.add_child(b)

static func pick_line(m, kind: String, model: Dictionary, title: String, kinds: Array) -> void:
	var g: Game = m.game
	var body: VBoxContainer = m._window("%s – kam pojede?" % model.name, 760)
	var lines := _kind_lines(g, kind)
	if lines.is_empty():
		body.add_child(_label("Zatím nemáš žádnou linku tohoto druhu. Naklikej novou.", 15, Color(0.75, 0.8, 0.86)))
	for li in lines:
		var l: Dictionary = g.lines[li]
		var b := Button.new(); b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var names: Array = []
		for si in l.stops: names.append(str(g.stops[si].name))
		b.text = "Koupit na linku %s (%d vozidel): %s" % [l.name, l.buses.size(), " → ".join(names)]
		b.clip_text = true
		var lv: int = li
		b.pressed.connect(func():
			if g.add_bus(lv, model):
				Sound.play("cash"); m.toast("%s koupen na linku %s." % [model.name, g.lines[lv].name])
			pick_line(m, kind, model, title, kinds))
		body.add_child(b)
	var nb := Button.new(); nb.text = "Nová linka – naklikat zastávky"; nb.alignment = HORIZONTAL_ALIGNMENT_LEFT
	nb.pressed.connect(func(): _new_line(m, kind, model))
	body.add_child(nb)
	var back := Button.new(); back.text = "← Zpět na výběr vozidla"; back.pressed.connect(func(): buy_window(m, title, kinds)); body.add_child(back)

## ---------------------------------------------------------------- game settings (like OpenTTD's Settings)
static func rules(m) -> void:
	var g: Game = m.game
	var body: VBoxContainer = m._window("Nastavení hry", 760)
	body.add_child(_label("Platí hned a uloží se s hrou. Stejné nastavení dostane i příští nová hra.", 14, Color(0.75, 0.8, 0.86)))
	var section := ""
	for r in Rules.DEFS:
		if r[4] != section:
			section = r[4]
			body.add_child(_label("\n" + section, 18))
		var row := HBoxContainer.new(); body.add_child(row)
		var l := _label(str(r[1]), 15); l.custom_minimum_size = Vector2(430, 0); row.add_child(l)
		var key: String = r[0]
		var apply := func(v) -> void:
			g.rules[key] = v
			Settings.rules[key] = v
			Settings.save_settings()
			Game.no_expire = bool(g.rule("never_expire"))
		if r[2] is String:
			var cb := CheckButton.new(); cb.button_pressed = bool(g.rule(key)); cb.focus_mode = Control.FOCUS_NONE
			cb.toggled.connect(func(on: bool): apply.call(on))
			row.add_child(cb)
		else:
			var ob := OptionButton.new(); ob.focus_mode = Control.FOCUS_NONE
			for o in r[2]: ob.add_item(str(o))
			ob.selected = int(g.rule(key))
			ob.item_selected.connect(func(i: int): apply.call(i))
			row.add_child(ob)
	body.add_child(_label("\nPoruchy, servis, autoobnova, zvuk a grafika jsou v Menu → Nastavení.", 14, Color(0.75, 0.8, 0.86)))

## ---------------------------------------------------------------- performance rating
static func score(m) -> void:
	var g: Game = m.game
	var res: Array = Rules.score(g)
	var body: VBoxContainer = m._window("Hodnocení výkonu firmy", 700)
	body.add_child(_label("%d bodů z 1000 – %s" % [int(res[0]), Rules.score_name(int(res[0]))], 22))
	for r in res[1]:
		var row := HBoxContainer.new(); body.add_child(row)
		var l := _label(str(r[0]), 15); l.custom_minimum_size = Vector2(330, 0); row.add_child(l)
		var pb := ProgressBar.new(); pb.custom_minimum_size = Vector2(150, 18); pb.max_value = float(r[2]); pb.value = float(r[1]); pb.show_percentage = false
		row.add_child(pb)
		row.add_child(_label("  %d / %d   (%s)" % [int(r[1]), int(r[2]), str(r[3])], 14, Color(0.75, 0.8, 0.86)))
	if g.companies.size() > 1:
		body.add_child(_label("\nKonkurence", 18))
		for ci in range(1, g.companies.size()):
			g.act_as(ci)
			var rs: Array = Rules.score(g)
			g.act_as(0)
			body.add_child(_label("%s: %d bodů – %s" % [g.companies[ci].name, int(rs[0]), Rules.score_name(int(rs[0]))], 15))

## ---------------------------------------------------------------- station list
static func stations(m) -> void:
	var g: Game = m.game
	var body: VBoxContainer = m._window("Stanice", 820)
	var list: Array = []
	for si in g.stops.size():
		var s: Dictionary = g.stops[si]
		if s.alive and int(s.get("owner", 0)) == 0 and not s.get("waypoint", false) and not s.get("buoy", false): list.append(si)
	list.sort_custom(func(a, b): return int(g.stops[a].waiting) > int(g.stops[b].waiting))
	body.add_child(_label("Stanic a zastávek: %d. Seřazeno podle čekajících." % list.size(), 14, Color(0.75, 0.8, 0.86)))
	for si in list:
		var s: Dictionary = g.stops[si]
		var cargo := ""
		for c in s.cargo:
			if int(s.cargo[c]) > 0: cargo += ", %s %d t" % [Industry.cargo_name(c), int(s.cargo[c])]
		var nl := 0
		for l in g.lines:
			if l.alive and l.stops.has(si): nl += 1
		var b := Button.new(); b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.clip_text = true
		b.text = "%s  |  čeká %d%s  |  hodnocení %d %%  |  linek %d%s" % [s.name, int(s.waiting), cargo, int(s.get("rating", 50.0)), nl, ("  |  součást stanice %s" % s.station_name) if s.has("station_name") else ""]
		if nl == 0: b.add_theme_color_override("font_color", Color(0.55, 0.35, 0.0))
		var tv: Vector2i = s.tile
		b.pressed.connect(func(): m.rig.look_at_point(g.world.center(tv.x, tv.y)))
		body.add_child(b)

## ---------------------------------------------------------------- station window
static func station(m, si: int) -> void:
	var g: Game = m.game
	var s: Dictionary = g.stops[si]
	if not s.alive: return
	var body: VBoxContainer = m._window(str(s.name), 700)
	var own: bool = int(s.get("owner", 0)) == 0
	if own:
		var rr := HBoxContainer.new(); body.add_child(rr)
		rr.add_child(_label("Název: ", 14, Color(0.75, 0.8, 0.86)))
		var le := LineEdit.new(); le.text = str(s.name); le.custom_minimum_size = Vector2(360, 0); le.max_length = 40
		le.text_submitted.connect(func(t: String):
			if t.strip_edges() != "":
				s.name = t.strip_edges()
				if s.has("label"): s.label.text = s.name
			station(m, si))
		rr.add_child(le)
	else:
		body.add_child(_label("Patří firmě %s." % g.companies[int(s.owner)].name, 15))
	var rating := int(s.get("rating", 50.0))
	var txt := "Hodnocení stanice: %d %% (%s)\nČeká cestujících: %d\nObyvatel v dosahu: %d (dosah %d políček)\n%s" % [rating, "výborné" if rating >= 80 else ("dobré" if rating >= 60 else ("průměrné" if rating >= 40 else "špatné – cestující odcházejí")), int(s.waiting), int(s.catchment), g.cover_of(s), "Přijímá cestující." if s.accepts else "V dosahu bydlí málo lidí, cestující sem nejezdí."]
	if g.transfer_count(si) > 0: txt += "\nPřestupující, kteří čekají na navazující linku: %d" % g.transfer_count(si)
	if s.has("station_name"): txt += "\nSoučást stanice %s (%d částí, společní cestující i náklad)." % [s.station_name, g.group_members(g.group_of(si)).size()]
	body.add_child(_label(txt, 15))
	body.add_child(_label("\nČekající náklad", 17))
	var anyc := false
	for c in s.cargo:
		if int(s.cargo[c]) > 0:
			anyc = true
			body.add_child(_label("%s: %d t" % [Industry.cargo_name(c), int(s.cargo[c])], 15))
	if not anyc: body.add_child(_label("Žádný.", 14, Color(0.75, 0.8, 0.86)))
	var acc: Array = []
	for c in Industry.CARGO:
		if Industry.accepts(g, si, c) != -1: acc.append(Industry.cargo_name(c))
	var al := _label("\nPřijímá náklad: %s" % (", ".join(acc) if not acc.is_empty() else "nic"), 15); al.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(al)
	for ii in s.inds: body.add_child(_label("V dosahu: %s" % g.industries[ii].name, 14, Color(0.75, 0.8, 0.86)))
	body.add_child(_label("\nLinky", 17))
	var nl := 0
	for li in g.lines.size():
		var l: Dictionary = g.lines[li]
		if not l.alive or not l.stops.has(si): continue
		nl += 1
		body.add_child(_label("%s – %d vozidel%s" % [l.name, l.buses.size(), "" if int(l.get("owner", 0)) == 0 else " (konkurence)"], 15))
	if nl == 0: body.add_child(_label("Sem zatím nejezdí žádná linka.", 14, Color(1.0, 0.85, 0.4)))
	var go := Button.new(); go.text = "Ukázat na mapě"; go.focus_mode = Control.FOCUS_NONE
	var tv: Vector2i = s.tile
	go.pressed.connect(func(): m.rig.look_at_point(g.world.center(tv.x, tv.y)))
	body.add_child(go)

## ---------------------------------------------------------------- cargo payment rates
static func cargo_rates(m) -> void:
	var g: Game = m.game
	var body: VBoxContainer = m._window("Výkupní ceny", 760)
	var note := _label("Kolik dostaneš za 1 cestujícího nebo 1 tunu vezenou 40 políček (20 km). Čím déle je náklad na cestě, tím méně. Pomalá doprava se u drahého zboží nevyplatí.", 14, Color(0.75, 0.8, 0.86))
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; body.add_child(note)
	var grid := GridContainer.new(); grid.columns = 5; grid.add_theme_constant_override("h_separation", 26); body.add_child(grid)
	for h in ["Náklad", "do 10 dní", "30 dní", "60 dní", "90 dní"]: grid.add_child(_label(h, 15))
	var dist := 40.0
	var rows: Array = [["Cestující", 45.0, 12.0, 0.35]]
	for c in Industry.CARGO: rows.append([str(Industry.CARGO[c][0]), float(Industry.CARGO[c][1]), 20.0, 0.4])
	rows.sort_custom(func(a, b): return a[1] > b[1])
	for r in rows:
		grid.add_child(_label(str(r[0]), 15))
		for days in [10.0, 30.0, 60.0, 90.0]:
			var fac := clampf(1.6 - days / (dist * 0.5 + float(r[2])), float(r[3]), 1.0)
			grid.add_child(_label(Game.fmt_money(int(dist * float(r[1]) * fac * g.fare_index())), 15))
