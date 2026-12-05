class_name Settings
extends RefCounted
## Graphics settings saved in user://nastaveni.cfg.

const PATH := "user://nastaveni.cfg"
const QUALITY_NAMES := ["Nízká", "Střední", "Vysoká", "Ultra"]
static var quality := 2
static var fullscreen := true
static var vsync := true
static var render_scale := 100      # percent
static var traffic := true
static var sound := 80              # percent
static var view_ottd := true        # orthographic view like OpenTTD
static var air_maint := 12          # months between full maintenance of aircraft
static var breakdowns := 1          # 0 none, 1 reduced, 2 normal
static var service_days := 150      # 0 = no service visits
static var autorenew := true
static var photo := true            # photo textures
static var realistic_buildings := true   # buildings drawn by period with photo facades
static var loaded := false
static var rules := {}               # the player's preferred game settings for new games (Rules.DEFS)

static func load_settings() -> void:
	if loaded:
		return
	loaded = true
	var cf := ConfigFile.new()
	if cf.load(PATH) != OK:
		return
	quality = clampi(int(cf.get_value("grafika", "kvalita", quality)), 0, 3)
	fullscreen = bool(cf.get_value("grafika", "cela_obrazovka", fullscreen))
	vsync = bool(cf.get_value("grafika", "vsync", vsync))
	render_scale = clampi(int(cf.get_value("grafika", "meritko", render_scale)), 50, 100)
	traffic = bool(cf.get_value("grafika", "provoz_aut", traffic))
	sound = clampi(int(cf.get_value("zvuk", "hlasitost", sound)), 0, 100)
	view_ottd = bool(cf.get_value("grafika", "pohled_openttd", view_ottd))
	air_maint = clampi(int(cf.get_value("hra", "udrzba_letadel", air_maint)), 3, 36)
	breakdowns = clampi(int(cf.get_value("hra", "poruchy", breakdowns)), 0, 2)
	service_days = clampi(int(cf.get_value("hra", "servis_dny", service_days)), 0, 720)
	autorenew = bool(cf.get_value("hra", "autoobnova", autorenew))
	photo = bool(cf.get_value("grafika", "foto_textury", photo))
	realistic_buildings = bool(cf.get_value("grafika", "budovy_podle_obdobi", realistic_buildings))
	var rr = cf.get_value("hra", "pravidla", {})
	if rr is Dictionary: rules = rr
	Mats.photo = photo
	Sound.volume = sound / 100.0

static func save_settings() -> void:
	var cf := ConfigFile.new()
	cf.set_value("grafika", "kvalita", quality)
	cf.set_value("grafika", "cela_obrazovka", fullscreen)
	cf.set_value("grafika", "vsync", vsync)
	cf.set_value("grafika", "meritko", render_scale)
	cf.set_value("grafika", "provoz_aut", traffic)
	cf.set_value("zvuk", "hlasitost", sound)
	cf.set_value("grafika", "pohled_openttd", view_ottd)
	cf.set_value("hra", "udrzba_letadel", air_maint)
	cf.set_value("hra", "poruchy", breakdowns)
	cf.set_value("hra", "servis_dny", service_days)
	cf.set_value("hra", "autoobnova", autorenew)
	cf.set_value("hra", "pravidla", rules)
	cf.set_value("grafika", "foto_textury", photo)
	cf.set_value("grafika", "budovy_podle_obdobi", realistic_buildings)
	Mats.photo = photo
	Sound.volume = sound / 100.0
	cf.save(PATH)

## Apply to the window, viewport, environment and sun (the last two may be null).
static func apply(vp: Viewport, env: Environment, sun: DirectionalLight3D) -> void:
	if DisplayServer.get_name() != "headless" and not OS.has_feature("editor"):
		var want := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_MAXIMIZED
		if DisplayServer.window_get_mode() != want and not OS.get_cmdline_user_args().has("--shot") and not OS.get_cmdline_user_args().has("--gallery"):
			DisplayServer.window_set_mode(want)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X, Viewport.MSAA_8X][quality]
	vp.scaling_3d_scale = render_scale / 100.0
	RenderingServer.directional_shadow_atlas_set_size([2048, 4096, 8192, 16384][quality], true)
	RenderingServer.directional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, RenderingServer.SHADOW_QUALITY_SOFT_HIGH][quality])
	if env != null:
		env.ssao_enabled = quality >= 1
		env.glow_enabled = quality >= 1
		env.ssil_enabled = quality >= 3
	if sun != null:
		sun.directional_shadow_max_distance = [350.0, 550.0, 800.0, 1200.0][quality]
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if quality == 0 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
