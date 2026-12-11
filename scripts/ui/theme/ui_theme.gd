class_name UITheme
extends RefCounted
## Interface theme: colour tokens, text sizes, control styles.
## Display only. Target contrasts (WCAG 2.x, also used by game accessibility
## guidelines): 4.5:1 for text, 3:1 for large text and
## inactive elements. `tools/` does not depend on it; checked by main.gd --shot.

# --- Colour tokens ---------------------------------------------------------
# Two palettes (setting « Thème »): « parchemin », warm, bronze frame around the
# map (default); « sombre », the old one, neutral. use_palette() sets them before
# build(). Contrasts checked for both: text ≥ 4.5:1 on SURFACE, CARD, RAISED.
const PALETTES := {
	"parchemin": {"BG": "#14110d", "SURFACE": "#1d1a16", "CARD": "#27221b", "RAISED": "#352d23",
		"RAISED_HI": "#463a2b", "SUNKEN": "#15120e", "BORDER": "#5e4d33", "TEXT": "#f3ead8",
		"MUTED": "#cdbfa2", "FAINT": "#b3a588", "DISABLED": "#9a8d74", "DANGER": "#f2907a",
		"SUCCESS": "#8fd39a", "ETHER": "#c9a6f0"},
	"sombre": {"BG": "#0f1219", "SURFACE": "#171b24", "CARD": "#1f2430", "RAISED": "#2a3040",
		"RAISED_HI": "#36405a", "SUNKEN": "#12151c", "BORDER": "#3b4357", "TEXT": "#eef0f4",
		"MUTED": "#b3bbcb", "FAINT": "#9aa3b5", "DISABLED": "#8b93a5", "DANGER": "#ef7f6b",
		"SUCCESS": "#7ad39b", "ETHER": "#c09af2"},
}
const PALETTE_NAMES := {"parchemin": "Parchemin (chaud)", "sombre": "Sombre neutre"}
static var palette := "sombre"
static var BG := Color("#0f1219")        # application background, setup screen
static var SURFACE := Color("#171b24")   # side panel
static var CARD := Color("#1f2430")      # cards, active tabs
static var RAISED := Color("#2a3040")    # buttons
static var RAISED_HI := Color("#36405a") # hovered buttons
static var SUNKEN := Color("#12151c")    # log, empty bars
static var BORDER := Color("#3b4357")
static var TEXT := Color("#eef0f4")
static var MUTED := Color("#b3bbcb")     # secondary text
static var FAINT := Color("#9aa3b5")     # tertiary text (never under 4.5:1 on CARD)
static var DISABLED := Color("#8b93a5")  # text of inactive buttons (3:1 at least)
static var DANGER := Color("#ef7f6b")
static var SUCCESS := Color("#7ad39b")
static var ETHER := Color("#c09af2")
# common to both palettes
const GOLD := Color("#e3ad4e")      # accent: titles, main action
const GOLD_HI := Color("#f0c26c")
const GOLD_INK := Color("#1b1407")  # text placed on gold
const DANGER_TEXT := Color("#ffd9d1")  # text on a danger button
static var FRAME := GOLD.darkened(0.55)   # bronze: docked panel edges, bar dividers
const INK := Color("#1d1208")       # map ink
const IVORY := Color("#f7f0de")     # light names on dark provinces
const PARCHMENT := Color("#e9dcc0") # long-reading cards (events, rules)
const PARCHMENT_INK := Color("#2a1d10")
# game resources, recognisable everywhere (icons and amounts: icons.gd, rich())
const RICHES := Color("#f5c84c")     # Resources (R): gold of the coins
const PRESTIGE := Color("#8ec5ff")   # Prestige: blue of the medals
const INFLUENCE := Color("#f29ccf")  # Influence tiers: pink of the star


## Sets a palette (PALETTES); call before build().
static func use_palette(name: String) -> void:
	if not PALETTES.has(name):
		name = "parchemin"
	palette = name
	var p: Dictionary = PALETTES[name]
	BG = Color(p.BG)
	SURFACE = Color(p.SURFACE)
	CARD = Color(p.CARD)
	RAISED = Color(p.RAISED)
	RAISED_HI = Color(p.RAISED_HI)
	SUNKEN = Color(p.SUNKEN)
	BORDER = Color(p.BORDER)
	TEXT = Color(p.TEXT)
	MUTED = Color(p.MUTED)
	FAINT = Color(p.FAINT)
	DISABLED = Color(p.DISABLED)
	DANGER = Color(p.DANGER)
	SUCCESS = Color(p.SUCCESS)
	ETHER = Color(p.ETHER)


# --- Spacing and radii (single scale) ------------------------------------------
const SP_1 := 4
const SP_2 := 8
const SP_3 := 12
const SP_4 := 16
const SP_5 := 24
const SP_6 := 32
const R_CTRL := 4    # buttons, fields, chips
const R_CARD := 8    # cards, panels, windows

# --- Text sizes (1600×900 canvas) ----------------------------------------------
# ratio ~1.25 between levels; 14 px stays the minimum text size
const FS_SMALL := 14
const FS_BODY := 16
const FS_H3 := 18
const FS_H2 := 22
const FS_H1 := 28
const FS_HERO := 44

static var serif: Font
static var serif_bold: Font
static var serif_italic: Font   # lore text
static var sans: Font          # font of regular text (Godot's own, set here)
## Text rendering (setting « Rendu du texte »): "net", "lisse", "lcd" or "msdf".
static var text_mode := "net"


## Serif shipped with the game (Alegreya, OFL licence: assets/fonts/OFL.txt): same rendering
## on every system; otherwise the system serif.
const SERIF_FILE := "res://assets/fonts/Alegreya-Variable.ttf"
const SERIF_ITALIC_FILE := "res://assets/fonts/Alegreya-Italic-Variable.ttf"


## Separate font file (its rendering settings are its own), or null.
static func _font_file(path: String) -> FontFile:
	var f = load(path) if ResourceLoader.exists(path) else null
	return (f as FontFile).duplicate() if f is FontFile else null


## Weight of a variable font (axis « wght »), on the same file.
static func _weight(base: Font, w: int) -> FontVariation:
	var v := FontVariation.new()
	v.base_font = base
	v.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): w}
	return v


static func _system_serif(bold: bool, italic := false) -> SystemFont:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Georgia", "Cambria", "Times New Roman", "serif"])
	if bold:
		f.font_weight = 700
	f.font_italic = italic
	return f


static func _fonts() -> void:
	if serif:
		return
	var file := _font_file(SERIF_FILE)
	if file:
		serif = file
		serif_bold = _weight(file, 700)   # follows the serif rendering settings
	else:
		serif = _system_serif(false)
		serif_bold = _system_serif(true)
	var it := _font_file(SERIF_ITALIC_FILE)
	serif_italic = it if it else _system_serif(false, true)
	sans = ThemeDB.fallback_font.duplicate()
	apply_text(text_mode)


## Text rendering of the whole interface, on the fonts themselves (the theme follows):
## net: outlines snapped to pixels, no sub-pixel position (the sharpest);
## lisse: Godot's original settings; lcd: sub-pixel smoothing for LCD screens;
## msdf: vector glyphs, sharp at every size (a bit softer when small).
static func apply_text(mode: String) -> void:
	text_mode = mode
	if serif == null:
		return
	for f in [sans, serif, serif_bold, serif_italic]:
		f.set("multichannel_signed_distance_field", mode == "msdf")
		f.set("msdf_pixel_range", 8)
		f.set("generate_mipmaps", mode == "msdf")
		f.set("antialiasing", TextServer.FONT_ANTIALIASING_LCD if mode == "lcd" else TextServer.FONT_ANTIALIASING_GRAY)
		f.set("hinting", TextServer.HINTING_NORMAL if mode in ["net", "lcd"] else TextServer.HINTING_LIGHT)
		f.set("subpixel_positioning", TextServer.SUBPIXEL_POSITIONING_DISABLED if mode in ["net", "lcd"] else TextServer.SUBPIXEL_POSITIONING_AUTO)
		f.set("force_autohinter", false)


## Vector font (MSDF) for text placed on the map, which is scaled up and
## down by zoom: pixel rendering would look blurry there.
static func map_font(bold: bool, italic := false) -> Font:
	var f: Font = _font_file(SERIF_ITALIC_FILE if italic else SERIF_FILE)
	if f == null:
		f = _system_serif(bold, italic)
	f.set("multichannel_signed_distance_field", true)
	f.set("msdf_pixel_range", 16)
	f.set("msdf_size", 64)
	f.set("generate_mipmaps", true)
	if f is FontFile and (bold or italic):
		return _weight(f, 700 if bold else 600)   # italic at 600: the regular weight reads too thin on the terrain
	return f


# --- Contrast -------------------------------------------------------------------

static func _lin(x: float) -> float:
	return x / 12.92 if x <= 0.04045 else pow((x + 0.055) / 1.055, 2.4)


static func luminance(c: Color) -> float:
	return 0.2126 * _lin(c.r) + 0.7152 * _lin(c.g) + 0.0722 * _lin(c.b)


static func contrast(a: Color, b: Color) -> float:
	var la := luminance(a)
	var lb := luminance(b)
	return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)


## The colour closest to c that reads on bg (lightened or darkened).
static func readable(c: Color, bg: Color, ratio := 4.5) -> Color:
	var out := c
	var lighten := luminance(bg) < 0.2
	for i in 24:
		if contrast(out, bg) >= ratio:
			break
		out = out.lightened(0.07) if lighten else out.darkened(0.07)
	return out


## Colour of a house for text on the panels (CARD, the lightest).
static func fac_text(c: Color) -> Color:
	if c.s < 0.15:
		return TEXT   # a grey house would read as muted, disabled text
	return readable(c, CARD)


## Readable ink on a flat colour c (badge, coloured button).
static func ink_on(c: Color) -> Color:
	return INK if contrast(INK, c) >= contrast(IVORY, c) else IVORY


# --- Boxes ----------------------------------------------------------------------

static func box(bg: Color, radius := 6, pad := Vector4(12, 8, 12, 8), border := Color(0, 0, 0, 0), bw := 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad.x
	sb.content_margin_top = pad.y
	sb.content_margin_right = pad.z
	sb.content_margin_bottom = pad.w
	if bw > 0:
		sb.border_color = border
		sb.set_border_width_all(bw)
	return sb


## Keeps a floating sheet (a PanelContainer placed outside a container) at the size of its
## content. Outside a container, a Control grows with its minimum but never shrinks;
## and a wrapping Label only knows its real height once its width is
## given, at the next sort (before that, one word per line: very tall). Without this callback, the sheet
## keeps the height of that first computation. `placed` is called back after each adjustment.
static func keep_fitted(c: Control, placed := Callable()) -> void:
	var fit := func():
		if not is_instance_valid(c):
			return
		c.reset_size()
		if placed.is_valid():
			placed.call()
	c.minimum_size_changed.connect(fit, CONNECT_DEFERRED)


## Check (--shot modes): "" if floating sheet `c` has the size of its content and
## fits in `vp`, otherwise what is wrong.
static func fit_issue(c: Control, vp: Rect2) -> String:
	var m := c.get_combined_minimum_size()
	if absf(c.size.y - m.y) > 1.0 or c.size.x > m.x + 1.0:   # size: without the scale of an animation in progress
		return "taille %s au lieu de %s" % [c.size.round(), m.round()]
	var r := Rect2(c.global_position, c.size)
	if not vp.encloses(r.grow(-1)):
		return "hors de l'écran %s" % r
	return ""


static func _button(th: Theme, type: String, bg: Color, hi: Color, fg: Color, fg_hi: Color, border: Color) -> void:
	var pad := Vector4(12, 7, 12, 7)
	th.set_stylebox("normal", type, box(bg, R_CTRL, pad, border, 1))
	th.set_stylebox("hover", type, box(hi, R_CTRL, pad, border.lightened(0.2), 1))
	th.set_stylebox("pressed", type, box(hi.darkened(0.15), R_CTRL, pad, GOLD, 1))
	th.set_stylebox("hover_pressed", type, box(hi, R_CTRL, pad, GOLD, 1))
	th.set_stylebox("disabled", type, box(Color(RAISED, 0.45), 6, pad, Color(BORDER, 0.5), 1))
	var focus := box(Color(0, 0, 0, 0), 6, pad, GOLD_HI, 2)
	focus.draw_center = false
	th.set_stylebox("focus", type, focus)
	th.set_color("font_color", type, fg)
	th.set_color("font_hover_color", type, fg_hi)
	th.set_color("font_pressed_color", type, fg_hi)
	th.set_color("font_hover_pressed_color", type, fg_hi)
	th.set_color("font_focus_color", type, fg)
	th.set_color("font_disabled_color", type, DISABLED)


## The theme of the whole application, set on the root window.
static func build() -> Theme:
	_fonts()
	var th := Theme.new()
	th.default_font = sans
	th.default_font_size = FS_BODY

	th.set_color("font_color", "Label", TEXT)
	th.set_stylebox("panel", "PanelContainer", box(SURFACE, 0, Vector4(0, 0, 0, 0)))
	th.set_stylebox("panel", "Panel", box(SURFACE, 0))

	# buttons: standard, primary (gold), danger (attack), discreet (links)
	_button(th, "Button", RAISED, RAISED_HI, TEXT, Color.WHITE, BORDER)
	th.set_type_variation("PrimaryButton", "Button")
	_button(th, "PrimaryButton", GOLD, GOLD_HI, GOLD_INK, GOLD_INK, GOLD.darkened(0.25))
	th.set_font("font", "PrimaryButton", serif_bold)
	th.set_font_size("font_size", "PrimaryButton", FS_H3)
	th.set_color("font_disabled_color", "PrimaryButton", DISABLED)
	# icon-only primary button (End turn): white icon tinted to the button's ink
	th.set_type_variation("PrimaryIconButton", "PrimaryButton")
	for st in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color", "icon_focus_color"]:
		th.set_color(st, "PrimaryIconButton", GOLD_INK)
	th.set_color("icon_disabled_color", "PrimaryIconButton", DISABLED)
	th.set_type_variation("DangerButton", "Button")
	_button(th, "DangerButton", Color("#4a2621"), Color("#61302a"), DANGER_TEXT, Color.WHITE, Color("#8a4a40"))
	th.set_type_variation("FlatButton", "Button")
	_button(th, "FlatButton", Color(0, 0, 0, 0), Color(RAISED, 0.7), MUTED, TEXT, Color(0, 0, 0, 0))
	th.set_type_variation("ChipButton", "Button")
	_button(th, "ChipButton", RAISED, RAISED_HI, TEXT, Color.WHITE, BORDER)
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var sb: StyleBoxFlat = th.get_stylebox(st, "ChipButton").duplicate()
		sb.content_margin_left = 6
		sb.content_margin_right = 6
		sb.content_margin_top = 4
		sb.content_margin_bottom = 4
		th.set_stylebox(st, "ChipButton", sb)
	th.set_stylebox("pressed", "ChipButton", box(CARD, R_CTRL, Vector4(6, 4, 6, 4), GOLD, 3))
	th.set_stylebox("hover_pressed", "ChipButton", box(CARD, R_CTRL, Vector4(6, 4, 6, 4), GOLD_HI, 3))

	# checkboxes: discreet hover, light text
	for t in ["CheckBox", "CheckButton"]:
		var clear := box(Color(0, 0, 0, 0), 4, Vector4(4, 4, 4, 4))
		th.set_stylebox("normal", t, clear)
		th.set_stylebox("pressed", t, clear)
		th.set_stylebox("hover", t, box(Color(RAISED, 0.6), 4, Vector4(4, 4, 4, 4)))
		th.set_stylebox("hover_pressed", t, box(Color(RAISED, 0.6), 4, Vector4(4, 4, 4, 4)))
		th.set_stylebox("disabled", t, clear)
		th.set_color("font_color", t, TEXT)
		th.set_color("font_hover_color", t, Color.WHITE)
		th.set_color("font_pressed_color", t, TEXT)
		th.set_color("font_hover_pressed_color", t, Color.WHITE)
		th.set_color("font_disabled_color", t, DISABLED)
	# checkboxes drawn here: those of the default theme get lost on CARD
	th.set_icon("unchecked", "CheckBox", _check_icon(false, MUTED))
	th.set_icon("checked", "CheckBox", _check_icon(true, GOLD))
	th.set_icon("unchecked_disabled", "CheckBox", _check_icon(false, Color(DISABLED, 0.7)))
	th.set_icon("checked_disabled", "CheckBox", _check_icon(true, Color(DISABLED, 0.8)))
	# radio choices (a ButtonGroup): drawn too, the default ones vanish on CARD and SURFACE
	th.set_icon("radio_unchecked", "CheckBox", _radio_icon(false, MUTED))
	th.set_icon("radio_checked", "CheckBox", _radio_icon(true, GOLD))
	th.set_icon("radio_unchecked_disabled", "CheckBox", _radio_icon(false, Color(DISABLED, 0.7)))
	th.set_icon("radio_checked_disabled", "CheckBox", _radio_icon(true, Color(DISABLED, 0.8)))

	# tabs
	th.set_stylebox("panel", "TabContainer", box(CARD, R_CARD, Vector4(12, 12, 12, 12)))
	th.set_stylebox("tab_selected", "TabContainer", box(CARD, R_CTRL, Vector4(14, 7, 14, 7), GOLD, 0))
	var sel: StyleBoxFlat = th.get_stylebox("tab_selected", "TabContainer")
	sel.border_width_top = 3
	sel.border_color = GOLD
	sel.corner_radius_bottom_left = 0
	sel.corner_radius_bottom_right = 0
	th.set_stylebox("tab_unselected", "TabContainer", box(Color(0, 0, 0, 0), 6, Vector4(14, 7, 14, 7)))
	th.set_stylebox("tab_hovered", "TabContainer", box(Color(RAISED, 0.6), 6, Vector4(14, 7, 14, 7)))
	th.set_stylebox("tab_focus", "TabContainer", box(Color(0, 0, 0, 0), 6, Vector4(14, 7, 14, 7), GOLD_HI, 2))
	th.set_color("font_selected_color", "TabContainer", GOLD_HI)
	th.set_color("font_unselected_color", "TabContainer", MUTED)
	th.set_color("font_hovered_color", "TabContainer", TEXT)
	th.set_font("font", "TabContainer", serif_bold)
	th.set_font_size("font_size", "TabContainer", FS_BODY)

	# thin scrollbars: a 4 px line, with a 4 px clear gap on the content side so nothing
	# seems to run under it; the groove stays visible: the player sees at once that a panel scrolls
	for t in ["VScrollBar", "HScrollBar"]:
		th.set_stylebox("scroll", t, _bar_box(Color(0, 0, 0, 0.3), t == "VScrollBar"))
		th.set_stylebox("grabber", t, _bar_box(GOLD.darkened(0.45), t == "VScrollBar"))
		th.set_stylebox("grabber_highlight", t, _bar_box(BORDER.lightened(0.25), t == "VScrollBar"))
		th.set_stylebox("grabber_pressed", t, _bar_box(GOLD, t == "VScrollBar"))

	# rich text (header, log)
	th.set_color("default_color", "RichTextLabel", TEXT)
	th.set_stylebox("normal", "RichTextLabel", box(Color(0, 0, 0, 0), 0, Vector4(0, 0, 0, 0)))
	th.set_font("bold_font", "RichTextLabel", serif_bold)
	th.set_font("italics_font", "RichTextLabel", serif_italic)

	# input field (search in the rules)
	th.set_stylebox("normal", "LineEdit", box(SUNKEN, R_CTRL, Vector4(10, 6, 10, 6), BORDER, 1))
	th.set_stylebox("focus", "LineEdit", box(Color(0, 0, 0, 0), 6, Vector4(10, 6, 10, 6), GOLD, 1))
	th.set_color("font_color", "LineEdit", TEXT)
	th.set_color("font_placeholder_color", "LineEdit", FAINT)
	th.set_color("caret_color", "LineEdit", GOLD_HI)
	th.set_color("selection_color", "LineEdit", Color(GOLD, 0.35))

	# Influence gauges
	th.set_stylebox("background", "ProgressBar", box(SUNKEN, R_CTRL, Vector4(0, 0, 0, 0), BORDER, 1))
	th.set_stylebox("fill", "ProgressBar", box(GOLD, R_CTRL, Vector4(0, 0, 0, 0)))
	th.set_color("font_color", "ProgressBar", TEXT)

	# windows (embedded dialogs) and tooltips
	var win := box(CARD, R_CARD, Vector4(16, 36, 16, 16), GOLD, 1)
	win.expand_margin_top = 30
	th.set_stylebox("embedded_border", "Window", win)
	th.set_stylebox("embedded_unfocused_border", "Window", win)
	th.set_color("title_color", "Window", GOLD)   # as the windows' TitleLabel
	th.set_font("title_font", "Window", serif_bold)
	th.set_font_size("title_font_size", "Window", FS_H3)
	th.set_stylebox("panel", "AcceptDialog", box(CARD, 0, Vector4(8, 8, 8, 8)))
	th.set_stylebox("panel", "TooltipPanel", box(BG.darkened(0.3), R_CTRL, Vector4(10, 8, 10, 8), BORDER, 1))
	th.set_color("font_color", "TooltipLabel", TEXT)
	th.set_font_size("font_size", "TooltipLabel", FS_SMALL)

	# default box separation: SP_2 (other separations are stated in place)
	for t in ["BoxContainer", "VBoxContainer", "HBoxContainer"]:
		th.set_constant("separation", t, SP_2)
	# rich text of the cards: small, secondary (underlined clickable terms)
	th.set_type_variation("NoteRich", "RichTextLabel")
	th.set_font_size("normal_font_size", "NoteRich", FS_SMALL)
	th.set_font_size("italics_font_size", "NoteRich", FS_SMALL)
	th.set_color("default_color", "NoteRich", MUTED)

	# label variations
	_label_var(th, "TitleLabel", GOLD, FS_H1, serif_bold)
	_label_var(th, "HeadingLabel", TEXT, FS_H3, serif_bold)
	_label_var(th, "SectionLabel", FAINT, FS_SMALL, null)  # section labels, sentence case (14 px: minimum text size)
	_label_var(th, "MutedLabel", MUTED, FS_SMALL, null)
	_label_var(th, "BodyLabel", TEXT, FS_BODY, null)

	# cards
	th.set_type_variation("Card", "PanelContainer")
	th.set_stylebox("panel", "Card", box(CARD, R_CARD, Vector4(14, 12, 14, 12), BORDER, 1))
	th.set_type_variation("Sunken", "PanelContainer")
	th.set_stylebox("panel", "Sunken", box(SUNKEN, R_CARD, Vector4(10, 8, 10, 8), BORDER, 1))
	th.set_type_variation("Overlay", "PanelContainer")
	th.set_stylebox("panel", "Overlay", box(Color(BG, 0.9), R_CARD, Vector4(14, 6, 14, 6), GOLD, 1))
	# reading card: light parchment, brown ink (Premiers pas, events)
	th.set_type_variation("ParchmentCard", "PanelContainer")
	th.set_stylebox("panel", "ParchmentCard", box(PARCHMENT, R_CARD, Vector4(16, 12, 16, 12), GOLD.darkened(0.35), 1))
	_label_var(th, "ParchmentLabel", PARCHMENT_INK, FS_BODY, null)
	_label_var(th, "ParchmentHeading", PARCHMENT_INK, FS_H3, serif_bold)
	th.set_type_variation("ParchmentButton", "Button")
	_button(th, "ParchmentButton", Color(0, 0, 0, 0), Color(PARCHMENT_INK, 0.1), PARCHMENT_INK, PARCHMENT_INK, Color(0, 0, 0, 0))

	# components
	_label_var(th, "StatValue", TEXT, FS_H2, serif_bold)   # figure of the top bar
	th.set_type_variation("Badge", "Label")                 # badge: counters, « 1 act. »
	th.set_color("font_color", "Badge", GOLD_INK)
	th.set_font_size("font_size", "Badge", FS_SMALL)
	th.set_stylebox("normal", "Badge", box(GOLD, R_CTRL, Vector4(6, 0, 6, 0)))
	# bar dividers: bronze, as the docked panels' edges
	for sep in ["VSeparator", "HSeparator"]:
		var line := StyleBoxLine.new()
		line.color = FRAME
		line.thickness = 1
		line.vertical = sep == "VSeparator"
		th.set_type_variation("Bar" + sep, sep)
		th.set_stylebox("separator", "Bar" + sep, line)
	# icon button (bottom bar, setup, sounds): discreet background, tinted icon
	th.set_type_variation("IconButton", "Button")
	_button(th, "IconButton", Color(RAISED, 0.55), RAISED_HI, TEXT, Color.WHITE, Color(BORDER, 0.6))
	th.set_color("icon_normal_color", "IconButton", MUTED)
	th.set_color("icon_hover_color", "IconButton", Color.WHITE)
	th.set_color("icon_pressed_color", "IconButton", GOLD_HI)
	th.set_color("icon_hover_pressed_color", "IconButton", GOLD_HI)
	th.set_color("icon_focus_color", "IconButton", TEXT)
	# alert badge (strip under the top bar): round, gold icon
	th.set_type_variation("AlertButton", "Button")
	_button(th, "AlertButton", Color(SURFACE, 0.94), RAISED_HI, TEXT, Color.WHITE, GOLD.darkened(0.2))
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var sb: StyleBoxFlat = th.get_stylebox(st, "AlertButton").duplicate()
		sb.set_corner_radius_all(20)
		sb.content_margin_left = 8
		sb.content_margin_right = 10
		sb.content_margin_top = 4
		sb.content_margin_bottom = 4
		th.set_stylebox(st, "AlertButton", sb)
	th.set_color("icon_normal_color", "AlertButton", GOLD_HI)
	th.set_color("icon_hover_color", "AlertButton", Color.WHITE)
	th.set_font_size("font_size", "AlertButton", FS_SMALL)
	return th


## 20×20 checkbox: 2 px frame, or a flat fill with an ink check mark.
static func _check_icon(on: bool, col: Color) -> ImageTexture:
	var n := 20
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	if on:
		img.fill_rect(Rect2i(1, 1, n - 2, n - 2), col)
		# check mark: two thick segments
		var pts := [Vector2(5, 10), Vector2(8.5, 13.5), Vector2(15, 6)]
		for s in 2:
			var a: Vector2 = pts[s]
			var b: Vector2 = pts[s + 1]
			for i in 40:
				var q := a.lerp(b, i / 39.0)
				img.fill_rect(Rect2i(int(q.x) - 1, int(q.y) - 1, 3, 3), GOLD_INK)
	else:
		img.fill_rect(Rect2i(1, 1, n - 2, 2), col)
		img.fill_rect(Rect2i(1, n - 3, n - 2, 2), col)
		img.fill_rect(Rect2i(1, 1, 2, n - 2), col)
		img.fill_rect(Rect2i(n - 3, 1, 2, n - 2), col)
	return ImageTexture.create_from_image(img)


## Scrollbar part: 4 px of colour, after 4 transparent px on the content side
## (left of a vertical bar, above a horizontal one).
static func _bar_box(col: Color, vertical: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(2)
	sb.border_color = Color(0, 0, 0, 0)
	if vertical:
		sb.border_width_left = 4
		sb.content_margin_left = 4
		sb.content_margin_right = 4
		sb.content_margin_top = 2
		sb.content_margin_bottom = 2
	else:
		sb.border_width_top = 4
		sb.content_margin_top = 4
		sb.content_margin_bottom = 4
		sb.content_margin_left = 2
		sb.content_margin_right = 2
	return sb


## Radio icon: a 2 px ring, with a dot when chosen (anti-aliased by distance).
static func _radio_icon(on: bool, col: Color) -> ImageTexture:
	var n := 20
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var c := Vector2(n, n) / 2.0
	for y in n:
		for x in n:
			var d := (Vector2(x, y) + Vector2(0.5, 0.5)).distance_to(c)
			var a := clampf(1.0 - absf(d - 8.0) + 0.5, 0.0, 1.0)   # ring of radius 8, about 2 px wide
			if on:
				a = maxf(a, clampf(4.5 - d, 0.0, 1.0))   # dot of radius 4
			img.set_pixel(x, y, Color(col, col.a * a))
	return ImageTexture.create_from_image(img)


static func _label_var(th: Theme, name: String, col: Color, fs: int, font: Font) -> void:
	th.set_type_variation(name, "Label")
	th.set_color("font_color", name, col)
	th.set_font_size("font_size", name, fs)
	if font:
		th.set_font("font", name, font)
