class_name OttdTheme
extends RefCounted
## The look of OpenTTD: grey bevelled windows and buttons, dark text, coloured caption bars.

const BG := Color(0.66, 0.66, 0.66)
const LIGHT := Color(0.86, 0.86, 0.86)
const DARK := Color(0.33, 0.33, 0.33)
const TEXT := Color(0.04, 0.04, 0.04)
const DIM := Color(0.2, 0.2, 0.24)
const CAPTION := Color(0.27, 0.33, 0.42)

static func box(bg: Color, raised := true, margin := 6) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_width_left = 2; sb.border_width_top = 2; sb.border_width_right = 2; sb.border_width_bottom = 2
	# one border colour only, so a raised box gets a light edge and a pressed one a dark edge
	sb.border_color = LIGHT if raised else DARK
	sb.shadow_color = Color(0, 0, 0, 0.35) if raised else Color(0, 0, 0, 0)
	sb.shadow_size = 1; sb.shadow_offset = Vector2(1, 1)
	sb.content_margin_left = margin; sb.content_margin_right = margin
	sb.content_margin_top = margin * 0.6; sb.content_margin_bottom = margin * 0.6
	return sb

static func panel() -> StyleBoxFlat:
	var sb := box(BG, true, 8)
	sb.shadow_size = 3; sb.shadow_offset = Vector2(2, 2)
	return sb

static func make() -> Theme:
	var t := Theme.new()
	t.default_font_size = 16
	for cls in ["Label", "Button", "CheckButton", "CheckBox", "OptionButton", "MenuButton", "LineEdit", "SpinBox", "PopupMenu", "TooltipLabel", "ProgressBar", "ItemList"]:
		t.set_color("font_color", cls, TEXT)
	for cls in ["Button", "CheckButton", "CheckBox", "OptionButton", "MenuButton"]:
		t.set_color("font_hover_color", cls, Color(0, 0, 0))
		t.set_color("font_pressed_color", cls, Color(1, 1, 1))
		t.set_color("font_hover_pressed_color", cls, Color(1, 1, 1))
		t.set_color("font_focus_color", cls, TEXT)
		t.set_color("font_disabled_color", cls, Color(0.42, 0.42, 0.42))
		t.set_color("icon_normal_color", cls, Color(1, 1, 1))
		t.set_stylebox("normal", cls, box(Color(0.72, 0.72, 0.72)))
		t.set_stylebox("hover", cls, box(Color(0.8, 0.8, 0.8)))
		t.set_stylebox("pressed", cls, box(Color(0.5, 0.5, 0.5), false))
		t.set_stylebox("disabled", cls, box(Color(0.62, 0.62, 0.62)))
		t.set_stylebox("focus", cls, StyleBoxEmpty.new())
	t.set_stylebox("panel", "PanelContainer", panel())
	t.set_stylebox("panel", "Panel", panel())
	t.set_stylebox("panel", "PopupMenu", box(Color(0.72, 0.72, 0.72)))
	t.set_stylebox("hover", "PopupMenu", box(Color(0.45, 0.5, 0.6), false, 2))
	t.set_color("font_hover_color", "PopupMenu", Color(1, 1, 1))
	t.set_stylebox("panel", "TooltipPanel", box(Color(1.0, 0.98, 0.84), true, 6))
	var le := box(Color(0.93, 0.93, 0.9), false)
	t.set_stylebox("normal", "LineEdit", le); t.set_stylebox("focus", "LineEdit", le); t.set_stylebox("read_only", "LineEdit", le)
	t.set_color("caret_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", Color(0.45, 0.45, 0.45))
	t.set_stylebox("background", "ProgressBar", box(Color(0.5, 0.5, 0.5), false, 1))
	var fill := StyleBoxFlat.new(); fill.bg_color = Color(0.2, 0.55, 0.25)
	t.set_stylebox("fill", "ProgressBar", fill)
	return t

## Colours used on the old dark panels, translated for the grey ones.
static func ink(c: Color) -> Color:
	if c.r > 0.9 and c.g > 0.9 and c.b > 0.9: return TEXT                      # white
	if absf(c.r - 0.75) < 0.06 and absf(c.g - 0.8) < 0.06 and c.b > 0.8: return DIM   # pale blue-grey notes
	if c.r > 0.9 and c.g > 0.75 and c.b < 0.5: return Color(0.55, 0.35, 0.0)   # warning yellow
	if c.r > 0.9 and c.g < 0.7 and c.b < 0.6: return Color(0.7, 0.08, 0.05)    # alert red
	if c.g > 0.85 and c.r < 0.7: return Color(0.05, 0.4, 0.1)                  # good green
	return c.darkened(0.45) if c.get_luminance() > 0.6 else c
