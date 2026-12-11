class_name Icons
extends RefCounted
## Interface icons: small vector drawings (SVG written here, specific to the
## project), rendered to a texture on demand and cached. Display only.
## The texture is rendered OVERSAMPLE times larger than its displayed size
## (set_size_override): it stays sharp when the interface is scaled up.
## Oversampling factor (main.gd raises it on large screens).
static var oversample := 2.0
static var _cache := {}

## Strokes on a 24×24 grid, stroke width 2 (colour applied on the fly).
## FILL: replaced by the colour, for filled shapes.
const SHAPES := {
	"helm": '<path d="M3 21V12a9 9 0 0 1 18 0v9h-6.5v-6h3v-3h-11v3h3v6z" fill="FILL" fill-opacity=".45"/><path d="M3 21V12a9 9 0 0 1 18 0v9h-6.5v-6h3v-3h-11v3h3v6z"/><path d="M12 3V1"/>',
	"heart": '<path d="M19 14c1.5-1.5 3-3.2 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.8 0-3 .5-4.5 2-1.5-1.5-2.7-2-4.5-2A5.5 5.5 0 0 0 2 8.5c0 2.3 1.5 4 3 5.5l7 7z" fill="FILL"/>',
	"shield": '<path d="M4 3h16v10c0 4-4 7-8 8-4-1-8-4-8-8z" fill="FILL"/>',
	"lock": '<rect x="5" y="11" width="14" height="10" rx="2"/><path d="M8 11V7a4 4 0 0 1 8 0v4"/>',
	"pin": '<path d="M9 3h6l-1 6 4 4H6l4-4zM12 13v8"/>',
	"target": '<circle cx="12" cy="12" r="8"/><circle cx="12" cy="12" r="3"/><path d="M12 1v4M12 19v4M1 12h4M19 12h4"/>',
	"heroes": '<circle cx="12" cy="7.5" r="4"/><path d="M4 21c0-4.4 3.6-7.5 8-7.5s8 3.1 8 7.5"/>',
	"journal": '<path d="M6 3h11a2 2 0 0 1 2 2v16H8a2 2 0 0 1-2-2z"/><path d="M6 19a2 2 0 0 1 2-2h11"/><path d="M10 7h6M10 11h6"/>',
	"influence": '<path d="M12 2.5l2.9 6 6.6.9-4.8 4.6 1.2 6.5L12 17.4l-5.9 3.1 1.2-6.5-4.8-4.6 6.6-.9z"/>',
	"chart": '<path d="M3 3v18h18"/><path d="M7 15l4-5 3 3 6-7"/>',
	"game": '<path d="M7 4h10v5a5 5 0 0 1-10 0z"/><path d="M7 6H4a3 3 0 0 0 3 4M17 6h3a3 3 0 0 1-3 4"/><path d="M12 14v4M8 21h8M9 18h6"/>',
	"rules": '<path d="M2 5c3-1.5 6.5-1.5 10 1v14c-3.5-2.5-7-2.5-10-1z"/><path d="M22 5c-3-1.5-6.5-1.5-10 1v14c3.5-2.5 7-2.5 10-1z"/>',
	"settings": '<circle cx="12" cy="12" r="3.2"/><path d="M12 2v3M12 19v3M2 12h3M19 12h3M4.9 4.9l2.1 2.1M17 17l2.1 2.1M4.9 19.1L7 17M17 7l2.1-2.1"/><circle cx="12" cy="12" r="7"/>',
	"hide": '<path d="M2 12s3.6-7 10-7 10 7 10 7-3.6 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/><path d="M3 3l18 18"/>',
	"eye": '<path d="M2 12s3.6-7 10-7 10 7 10 7-3.6 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/>',
	"home": '<path d="M3 11l9-8 9 8"/><path d="M5 9.5V21h5v-6h4v6h5V9.5"/>',
	"map": '<path d="M9 3L3 5.5v15.5l6-2.5 6 2.5 6-2.5V3l-6 2.5z"/><path d="M9 3v15.5M15 5.5V21"/>',
	"crown": '<path d="M3 8l4.5 4L12 5l4.5 7L21 8l-2 11H5z"/><path d="M5 22h14"/>',
	"flag_down": '<path d="M5 21V3"/><path d="M5 11h11l-2.5 3.5L16 18H5"/>',
	"orders": '<path d="M5 21V4"/><path d="M5 4h12l-2.5 4L17 12H5"/>',
	"panels": '<rect x="3" y="3" width="7.5" height="7.5" rx="1.5"/><rect x="13.5" y="3" width="7.5" height="7.5" rx="1.5"/><rect x="3" y="13.5" width="7.5" height="7.5" rx="1.5"/><rect x="13.5" y="13.5" width="7.5" height="7.5" rx="1.5"/>',
	"menu": '<path d="M4 6h16M4 12h16M4 18h16"/>',
	"help": '<circle cx="12" cy="12" r="10"/><path d="M9.2 9.2a3 3 0 1 1 4.2 2.7c-.9.4-1.4 1.1-1.4 2.1"/><circle cx="12" cy="17.5" r=".6" fill="FILL"/>',
	"tutorial": '<path d="M2 9l10-5 10 5-10 5z"/><path d="M6 11v5c3.5 2.5 8.5 2.5 12 0v-5"/><path d="M22 9v6"/>',
	"quit": '<path d="M12 2v10"/><path d="M6.3 5.8a8 8 0 1 0 11.4 0"/>',
	"exit": '<path d="M10 4H5a1 1 0 0 0-1 1v14a1 1 0 0 0 1 1h5"/><path d="M15 8l4 4-4 4M19 12H9"/>',
	"play": '<path d="M7 4l13 8-13 8z"/>',
	"trash": '<path d="M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13M10 11v6M14 11v6"/>',
	"folder": '<path d="M3 6a1 1 0 0 1 1-1h5l2 2h9a1 1 0 0 1 1 1v10a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1z"/>',
	"save": '<path d="M5 3h11l4 4v13a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1z"/><path d="M8 3v5h7V3M7 21v-7h10v7"/>',
	"move": '<path d="M4 12h14"/><path d="M13 6l6 6-6 6"/>',
	"supply": '<path d="M3 8l9-5 9 5v8l-9 5-9-5z"/><path d="M3 8l9 5 9-5M12 13v8"/>',
	"attack": '<path d="M14.5 3H21v6.5L10 20.5 3.5 14z"/><path d="M2 22l4-4M6.5 13.5l4 4"/>',
	"duel": '<path d="M3 3l11 11M3 3v4M3 3h4"/><path d="M21 3L10 14M21 3v4M21 3h-4"/><path d="M5 17l2 2M19 17l-2 2M4 21l3-3M20 21l-3-3"/>',
	"recruit": '<path d="M12 2l8 3v6c0 5-3.5 9-8 11-4.5-2-8-6-8-11V5z"/><path d="M12 8v7M8.5 11.5h7"/>',
	"quest": '<circle cx="12" cy="12" r="10"/><path d="M15.5 8.5l-2 5-5 2 2-5z"/>',
	"ether": '<path d="M12 2c.8 5 2 6.2 7 7-5 .8-6.2 2-7 7-.8-5-2-6.2-7-7 5-.8 6.2-2 7-7z"/><path d="M19 15c.3 2 .9 2.7 3 3-2.1.3-2.7.9-3 3-.3-2.1-.9-2.7-3-3 2.1-.3 2.7-1 3-3z"/>',
	"check": '<path d="M4 12.5l5 5L20 6.5"/>',
	"close": '<path d="M6 6l12 12M18 6L6 18"/>',
	"undo": '<path d="M9 14L4 9l5-5"/><path d="M4 9h10.5a5.5 5.5 0 0 1 0 11H11"/>',
	"copy": '<rect x="9" y="9" width="12" height="12" rx="2"/><path d="M5 15H4a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1h10a1 1 0 0 1 1 1v1"/>',
	"link": '<path d="M10 14a5 5 0 0 0 7 0l3-3a5 5 0 0 0-7-7l-1.5 1.5"/><path d="M14 10a5 5 0 0 0-7 0l-3 3a5 5 0 0 0 7 7l1.5-1.5"/>',
	"info": '<circle cx="12" cy="12" r="10"/><path d="M12 11v6"/><circle cx="12" cy="7.5" r=".6" fill="FILL"/>',
	"warn": '<path d="M12 3l10 18H2z"/><path d="M12 10v5"/><circle cx="12" cy="18" r=".6" fill="FILL"/>',
	"sound": '<path d="M4 9h4l5-4v14l-5-4H4z"/><path d="M16.5 8.5a5 5 0 0 1 0 7M19 6a8.5 8.5 0 0 1 0 12"/>',
	"mute": '<path d="M4 9h4l5-4v14l-5-4H4z"/><path d="M16 9l6 6M22 9l-6 6"/>',
	"music": '<path d="M9 18V5l11-2v13"/><circle cx="6" cy="18" r="3"/><circle cx="17" cy="16" r="3"/>',
	"music_off": '<path d="M9 18V5l11-2v13"/><circle cx="6" cy="18" r="3"/><circle cx="17" cy="16" r="3"/><path d="M3 3l18 18"/>',
	"next": '<path d="M9 5l7 7-7 7"/>',
	"prev": '<path d="M15 5l-7 7 7 7"/>',
	"end_arrow": '<path d="M3 12h16"/><path d="M12 4.5l8 7.5-8 7.5"/>',
	"end_turn": '<path d="M5 4l9 8-9 8z"/><path d="M18 4v16"/>',
	"chat": '<path d="M4 5h16v11H9l-5 4z"/>',
	"keys": '<rect x="2.5" y="6" width="19" height="12" rx="2"/><path d="M6 10h1M9.5 10h1M13 10h1M16.5 10h1M6 14h1M17 14h1M9.5 14h5"/>',
	"dot": '<circle cx="12" cy="12" r="4" fill="FILL"/>',
	"coin": '<ellipse cx="12" cy="6" rx="8" ry="3" fill="FILL" fill-opacity=".35"/><path d="M4 6v4c0 1.7 3.6 3 8 3s8-1.3 8-3V6M4 10v4c0 1.7 3.6 3 8 3s8-1.3 8-3v-4M4 14v4c0 1.7 3.6 3 8 3s8-1.3 8-3v-4"/>',
	"prestige": '<circle cx="12" cy="15" r="6.5"/><path d="M8 2.5h8l-2.6 7M8 2.5l2.6 7"/><path d="M12 11.6l1.1 2.2 2.4.35-1.75 1.7.4 2.4L12 17.1l-2.15 1.15.4-2.4-1.75-1.7 2.4-.35z" fill="FILL"/>',
	"influence_fill": '<path d="M12 2.5l2.9 6 6.6.9-4.8 4.6 1.2 6.5L12 17.4l-5.9 3.1 1.2-6.5-4.8-4.6 6.6-.9z" fill="FILL" fill-opacity=".45"/>',
	"player": '<circle cx="12" cy="8" r="4" fill="FILL"/><path d="M4 21c0-4.4 3.6-7.5 8-7.5s8 3.1 8 7.5z" fill="FILL"/>',
	"hourglass": '<path d="M6 3h12M6 21h12M7 3c0 5 5 6 5 9s-5 4-5 9M17 3c0 5-5 6-5 9s5 4 5 9"/>',
	"bell": '<path d="M6 10a6 6 0 0 1 12 0c0 5 2 6.5 2 6.5H4S6 15 6 10z"/><path d="M10 20a2 2 0 0 0 4 0"/>',
	"search": '<circle cx="10.5" cy="10.5" r="6.5"/><path d="M15.5 15.5L21 21"/>',
	# house shape markers (Look.EMBLEM), filled in the house colour: « em_ » + shape
	"em_circle": '<circle cx="12" cy="12" r="7" fill="FILL"/>',
	"em_square": '<rect x="5" y="5" width="14" height="14" fill="FILL"/>',
	"em_triangle": '<path d="M12 4l8 15H4z" fill="FILL"/>',
	"em_down": '<path d="M4 5h16l-8 15z" fill="FILL"/>',
	"em_diamond": '<path d="M12 3l8 9-8 9-8-9z" fill="FILL"/>',
	"em_pentagon": '<path d="M12 3.5l8.5 6.2-3.2 10H6.7l-3.2-10z" fill="FILL"/>',
	"em_hexagon": '<path d="M12 3l7.8 4.5v9L12 21l-7.8-4.5v-9z" fill="FILL"/>',
	"em_star": '<path d="M12 2.5l2.9 6 6.6.9-4.8 4.6 1.2 6.5L12 17.4l-5.9 3.1 1.2-6.5-4.8-4.6 6.6-.9z" fill="FILL"/>',
	"em_cross": '<path d="M12 4v16M4 12h16" stroke-width="5" stroke-linecap="butt"/>',
	"em_x": '<path d="M6 6l12 12M18 6L6 18" stroke-width="4"/>',
	"em_ring": '<circle cx="12" cy="12" r="6.5" stroke-width="3.5"/>',
	"em_bar": '<rect x="4" y="9" width="16" height="6" fill="FILL"/>',
	"em_dot": '<circle cx="12" cy="12" r="4" fill="FILL"/>',
	"bot":'<rect x="4.5" y="8" width="15" height="11" rx="3"/><path d="M12 4v4M9 13h.01M15 13h.01M2 13v2M22 13v2"/>',
}

## Game resources in a text: icon and colour of each (amounts spotted by rich()).
const RES := {"R": ["coin", UITheme.RICHES], "Prestige": ["prestige", UITheme.PRESTIGE], "palier": ["influence_fill", UITheme.INFLUENCE]}
static var _res_re: RegEx


## Texture of icon `name`, square, `px` pixels displayed, drawn in `col`.
static func tex(name: String, px := 20, col := UITheme.TEXT) -> Texture2D:
	var key := "%s|%d|%s|%.2f" % [name, px, col.to_html(), oversample]
	if _cache.has(key):
		return _cache[key]
	var hex := col.to_html(false)
	var body: String = SHAPES.get(name, SHAPES.dot).replace("FILL", "#" + hex)
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#%s" stroke-opacity="%.3f" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">%s</svg>' % [hex, col.a, body]
	var image := Image.new()
	if image.load_svg_from_string(svg, px * oversample / 24.0) != OK:
		image = Image.create(px, px, false, Image.FORMAT_RGBA8)
	image.generate_mipmaps()
	var t := ImageTexture.create_from_image(image)
	t.set_size_override(Vector2i(px, px))
	_cache[key] = t
	return t


## The icon as BBCode for a RichTextLabel: the texture takes a fictitious res:// path
## (take_over_path) that [img] finds in the resource cache.
static func img(name: String, px := 16, col := UITheme.TEXT) -> String:
	var t := tex(name, px, col)
	var path := "res://__icones/%s.png" % ("%s|%d|%s|%.2f" % [name, px, col.to_html(), oversample]).md5_text()
	if t.resource_path != path:
		t.take_over_path(path)
	return "[img=%dx%d]%s[/img]" % [px, px, path]


## Colour of a resource (RES key: « R », « Prestige », « palier »).
static func res_col(key: String) -> Color:
	return RES[key][1]


## Formatted resource amount: icon, then the text in bold, in its colour.
static func res(key: String, text: String, px := 16) -> String:
	var c := res_col(key)
	return "%s[color=#%s][b]%s[/b][/color]" % [img(RES[key][0], px, c), c.to_html(false), text.replace(" ", "\u00a0")]   # « 2 R » never splits


## Spots amounts in a text (already escaped for BBCode): « 3 R », « −1 R »,
## « +2 Prestige », « 2 paliers », « un palier d'Influence ». Display only.
static func rich(t: String, px := 16) -> String:
	if _res_re == null:
		_res_re = RegEx.create_from_string("(?<![\\w/#=])((?:[+−-]?\\d+)\\s?R\\b|(?:[+−-]?\\d+|un)\\s+Prestige\\b|(?:[+−-]?\\d+|un)\\s+paliers?(?: d'Influence)?\\b)")
	var out := ""
	var at := 0
	for m in _res_re.search_all(t):
		var s := m.get_string(1)
		var key := "R" if s.ends_with("R") else ("Prestige" if s.contains("Prestige") else "palier")
		out += t.substr(at, m.get_start(1) - at) + res(key, s, px)
		at = m.get_end(1)
	return out + t.substr(at)


## House crest: shield in col, the house's emblem (assets/houses/<f>.png) inked on it;
## plain shield for a house without one.
static func crest(f: String, px := 20, col := UITheme.TEXT) -> Texture2D:
	var path := "res://assets/houses/%s.png" % f
	if not Look.has_crest(f):
		return tex("shield", px, col)
	var key := "crest|%s|%d|%s|%.2f" % [f, px, col.to_html(), oversample]
	if _cache.has(key):
		return _cache[key]
	var ink := UITheme.ink_on(col)
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"><path d="M4 3h16v10c0 4-4 7-8 8-4-1-8-4-8-8z" fill="#%s" stroke="#%s" stroke-width="1.2" stroke-linejoin="round"/></svg>' % [col.to_html(false), ink.to_html(false)]
	var image := Image.new()
	var s := px * oversample / 24.0
	if image.load_svg_from_string(svg, s) != OK:
		image = Image.create(px, px, false, Image.FORMAT_RGBA8)
	image.convert(Image.FORMAT_RGBA8)
	var mark: Image = (load(path) as Texture2D).get_image()
	if mark.is_compressed():
		mark.decompress()
	mark.convert(Image.FORMAT_RGBA8)
	var side := maxi(1, roundi(15.0 * s))
	mark.resize(side, side, Image.INTERPOLATE_LANCZOS)
	for y in side:
		for x in side:
			mark.set_pixel(x, y, Color(ink, mark.get_pixel(x, y).a))
	image.blend_rect(mark, Rect2i(0, 0, side, side), Vector2i(roundi(12.0 * s - side / 2.0), roundi(11.5 * s - side / 2.0)))
	image.generate_mipmaps()
	var t := ImageTexture.create_from_image(image)
	t.set_size_override(Vector2i(px, px))
	_cache[key] = t
	return t


## The crest as BBCode for a RichTextLabel (see img()).
static func crest_img(f: String, px := 16, col := UITheme.TEXT) -> String:
	var t := crest(f, px, col)
	var path := "res://__icones/%s.png" % ("crest|%s|%d|%s|%.2f" % [f, px, col.to_html(), oversample]).md5_text()
	if t.resource_path != path:
		t.take_over_path(path)
	return "[img=%dx%d]%s[/img]" % [px, px, path]


## Clears the cache (after an oversampling change).
static func clear() -> void:
	_cache.clear()
