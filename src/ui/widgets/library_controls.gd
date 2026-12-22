extends RefCounted

const SERIF := preload("res://assets/fonts/SourceSerif4.ttf")
const SANS := preload("res://assets/fonts/Rubik-Variable.ttf")


const PATHS := {
	"grid": "M3 3h3v3H3z M10 3h3v3h-3z M17 3h3v3h-3z M3 10h3v3H3z M10 10h3v3h-3z M17 10h3v3h-3z M3 17h3v3H3z M10 17h3v3h-3z M17 17h3v3h-3z",
	"list": "M3 5h1 M3 12h1 M3 19h1 M9 5h12 M9 12h12 M9 19h12",
	"layers": "M2 7l10 -5 10 5 -10 5z M2 12l10 5 10 -5 M2 17l10 5 10 -5",
	"target": "M20 12a8 8 0 1 1 -16 0a8 8 0 1 1 16 0 M1 12h6 M17 12h6 M12 1v6 M12 17v6",
	"mod": "M2 6h5 M11 6h11 M2 12h12 M18 12h4 M2 18h5 M11 18h11 M11 6a2 2 0 1 1 -4 0a2 2 0 1 1 4 0 M18 12a2 2 0 1 1 -4 0a2 2 0 1 1 4 0 M11 18a2 2 0 1 1 -4 0a2 2 0 1 1 4 0",
	"keys": "M4 3h16q2 0 2 2v14q0 2 -2 2H4q-2 0 -2 -2V5q0 -2 2 -2 M7 3v18 M12 3v18 M17 3v18",
	"search": "M17 10a7 7 0 1 1 -14 0a7 7 0 1 1 14 0 M15 15l7 7",
	"diamond": "M12 2l10 10 -10 10 -10 -10z"
}
static var _icons: Dictionary = {}
static var _revision: int = 0


static func icon(key: String) -> Texture2D:
	if _revision != Palette.revision:
		_revision = Palette.revision
		_icons.clear()
	if not _icons.has(key):
		var fill := "#" + Palette.LAVENDER.to_html(false) if key == "diamond" else ("white" if key == "grid" else "none")
		var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="26" height="26" viewBox="0 0 24 24"><path d="%s" stroke="#f8f6ff" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" fill="%s"/></svg>' % [PATHS[key],fill]
		var img := Image.new()
		if img.load_svg_from_string(svg) == OK:
			_icons[key] = ImageTexture.create_from_image(img)
	return _icons.get(key)


static func decorate(b: Button, key: String) -> void:
	b.icon = icon(key)
	b.add_theme_constant_override("h_separation", 13)
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		var style := (b.get_theme_stylebox(state) if b.has_theme_stylebox_override(state) else UiTheme.get_theme().get_stylebox(state, "MoonAction")).duplicate() as StyleBoxFlat
		if style != null:
			style.content_margin_left = 16
			style.content_margin_right = 16
			b.add_theme_stylebox_override(state,style)


static func rule() -> ColorRect:
	var line := ColorRect.new()
	line.custom_minimum_size.y = 1
	line.color = Color(Palette.MIST, 0.62)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


static func button(caption: String, action: Callable, width: int, fs: int = 23, outline: bool = false) -> Button:
	var b := Ui.button(caption, action, "MoonAction", 56)
	b.custom_minimum_size.x = width
	b.add_theme_font_size_override("font_size", fs)
	if outline:
		b.add_theme_font_override("font", SERIF)
		for state in ["normal", "hover", "pressed"]:
			var gold := caption in ["Anteprima chart", "Record locali"] or caption.begins_with("OD") or caption.begins_with("HP")
			var frame := Palette.IVORY.darkened(0.12) if gold else Palette.tint("787899")
			var box := UiTheme.box(Palette.tint("25283ee8") if state == "normal" else Palette.tint("433957"),frame,2,9,10,0)
			box.shadow_color = Color(frame,0.17)
			box.shadow_size = 4
			b.add_theme_stylebox_override(state, box)
		b.add_theme_color_override("font_color", Palette.IVORY if caption == "Anteprima chart" else Palette.MOONLIGHT)
		b.draw.connect(_inner_rim.bind(b))
	var icons := {"Pack":"grid","Chart":"list","Mod":"mod","Skin":"layers","Pratica":"target","Anteprima chart":"keys"}
	if icons.has(caption):
		decorate(b,icons[caption])
	return b


static func _inner_rim(b: Button) -> void:
	var rim := UiTheme.box(Color.TRANSPARENT, Palette.tint("d3c3e238"),1,5,0,0)
	b.draw_style_box(rim,Rect2(Vector2(6,6),b.size-Vector2(12,12)))


static func song_title(fs: int) -> Label:
	var l := label(fs, true)
	var font := FontVariation.new()
	font.base_font = SERIF
	font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 700}
	l.add_theme_font_override("font", font)
	l.add_theme_color_override("font_color", Color.WHITE)
	return l


static func label(fs: int, serif: bool = false) -> Label:
	var l := Ui.label("")
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.add_theme_font_override("font", SERIF if serif else SANS)
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", Palette.IVORY if serif else Palette.MOONLIGHT)
	l.add_theme_color_override("font_shadow_color", Palette.tint("090b1fdb"))
	l.add_theme_constant_override("shadow_outline_size", 3 if serif else 2)
	return l


static func option(items: Array[String], width: int) -> OptionButton:
	var b := OptionButton.new()
	b.custom_minimum_size = Vector2(width,56)
	b.fit_to_longest_item = false
	b.clip_text = true
	b.add_theme_font_override("font", SERIF)
	b.add_theme_font_size_override("font_size", 22)
	b.add_theme_stylebox_override("normal", UiTheme.box(Palette.tint("1d2036e8"),Palette.tint("676580"),1,7,8,2))
	for item in items:
		b.add_item(item)
	return b


## La fascia supera i margini della safe area senza spostare i bersagli touch.
static func draw_footer(bar: HBoxContainer) -> void:
	bar.draw_rect(Rect2(-160,-6,bar.size.x+320,bar.size.y+120),Palette.tint("17192ef7"))
	bar.draw_line(Vector2(-160,-6),Vector2(bar.size.x+160,-6),Palette.tint("585978"),1.4,true)


static func draw_separator(b: Button) -> void:
	b.draw_line(Vector2(51,11),Vector2(51,b.size.y-11),Palette.tint("817f9c99"),1.2,true)


static func set_footer_mode(bar: HBoxContainer, rate: HBoxContainer, expanded: bool) -> void:
	for node in bar.get_children():
		if node is Play:
			node.panel_mode = expanded
			node.queue_redraw()
		elif node is Button:
			_footer_style(node, expanded, false)
		elif node == rate:
			for step: Button in rate.get_children():
				_footer_style(step, expanded or step.get_index() != 1, true)


static func _footer_style(b: Button, framed: bool, rate: bool) -> void:
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_override("font", SANS)
	b.add_theme_color_override("icon_normal_color", Palette.MIST)
	if not b.has_theme_color_override("font_color"):
		b.add_theme_color_override("font_color", Palette.MIST)
	for state: String in ["normal","hover","pressed","hover_pressed","focus"]:
		var focus := state == "focus"
		var selected := state.contains("pressed")
		var fill := Palette.OCEAN if framed else Color.TRANSPARENT
		if selected or state == "hover":
			fill = Palette.tint("40385c") if selected else Palette.tint("31344f")
		var border := Palette.IVORY if focus or selected else Color(Palette.MIST, 0.36)
		var box := UiTheme.box(Color.TRANSPARENT if focus else fill, border, 2 if focus or framed or selected else 0, 10, 0 if rate else 12, 0)
		if rate and framed and b.get_index() != 1:
			var side := 0 if b.get_index() == 2 else 1
			box.set_corner_radius(side,0)
			box.set_corner_radius(3-side,0)
		if rate and b.get_index() == 1:
			box.set_corner_radius_all(0)
			box.border_width_left = 0
			box.border_width_right = 0
		b.add_theme_stylebox_override(state,box)


class Play extends Button:
	var panel_mode: bool = false

	func _ready() -> void:
		theme_type_variation = "MoonPlay"
		accessibility_name = "Gioca"
		custom_minimum_size = Vector2(214, 62)
		focus_mode = Control.FOCUS_ALL

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var bevel := 17.0 if panel_mode else 0.0
		var skew := 0.0 if panel_mode else 20.0
		var points := PackedVector2Array([Vector2(4+bevel+skew,4), Vector2(w-4,4),
			Vector2(w-4,h-4-bevel) if panel_mode else Vector2(w-4-skew,h-4),
			Vector2(w-4-bevel,h-4) if panel_mode else Vector2(4,h-4),
			Vector2(4,h-4) if panel_mode else Vector2(4+skew,4),
			Vector2(4,4+bevel) if panel_mode else Vector2(4+skew,4)])
		if not panel_mode:
			points.resize(4)
		var loop := points.duplicate()
		loop.append(points[0])
		var fill := Palette.LAVENDER if is_pressed() else (Color.WHITE if is_hovered() else Palette.IVORY)
		if disabled:
			fill = fill.darkened(0.42)
		for width: int in [18,10,5]:
			draw_polyline(loop,Color(fill,0.07),width,true)
		draw_colored_polygon(points,fill)
		draw_polyline(loop,Palette.IVORY.lightened(0.4),2,true)
		var p := size * 0.5
		var trace := Color(Palette.OCEAN, 0.22)
		for side: int in [-1,1]:
			for i in 3:
				var a := p + Vector2(side*(w*0.5-40),side*(23-i*5))
				var bend := a + Vector2(side*11,0)
				var end := bend + Vector2(10*side,-10*side)
				draw_polyline(PackedVector2Array([a,bend,end]),trace,1.3,true)
				draw_circle(a,2,trace)
		draw_string(SERIF, p + Vector2(-60,11), "Gioca", HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Palette.OCEAN)
		p.x += 56
		draw_colored_polygon(PackedVector2Array([p+Vector2(-6,-10),p+Vector2(10,0),p+Vector2(-6,10)]), Palette.OCEAN)


class PackGrid extends Control:
	signal chosen(index: int)
	const ROW := 86
	var scroll: ScrollContainer
	var layout: RefCounted
	var columns := 1
	var selected := 0
	var _pressed_at := Vector2.ZERO

	func _ready() -> void:
		scroll = get_parent()
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_PASS
		focus_mode = Control.FOCUS_ALL
		scroll.get_v_scroll_bar().value_changed.connect(func(_value: float) -> void: queue_redraw())
		scroll.resized.connect(refresh)
		resized.connect(refresh)

	func refresh() -> void:
		if layout == null:
			return
		columns = maxi(1, int(size.x / 280))
		custom_minimum_size.y = ROW * ceili(float(layout.pack_names.size()) / columns)
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if layout == null:
			return
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_pressed_at = event.position
				return
			if _pressed_at.distance_to(event.position) > 8:
				return
			var i := floori(event.position.y / ROW) * columns + floori(event.position.x * columns / size.x)
			if i >= 0 and i < layout.pack_keys.size():
				chosen.emit(i)
				accept_event()
		if event is InputEventKey and event.pressed:
			var steps := {KEY_LEFT:-1, KEY_RIGHT:1, KEY_DOWN:columns, KEY_UP:-columns}
			if steps.has(event.keycode):
				selected = clampi(selected + int(steps[event.keycode]), 0, layout.pack_keys.size() - 1)
				scroll.scroll_vertical = maxi(0, int(selected / columns) * ROW - ROW)
				queue_redraw()
				accept_event()
			elif event.keycode == KEY_ENTER:
				chosen.emit(selected)
				accept_event()

	func _draw() -> void:
		if layout == null:
			return
		var first := maxi(0, floori(float(scroll.scroll_vertical) / ROW) - 1)
		var last := first + ceili(scroll.size.y / ROW) + 3
		var width := size.x / columns
		for i in range(first * columns, mini(last * columns, layout.pack_keys.size())):
			var p := Vector2((i % columns) * width, int(i / columns) * ROW)
			var color := Palette.LAVENDER if i == selected else Palette.MOONLIGHT
			var key: String = layout.pack_keys[i]
			var count: int = layout.view(key).charts.size()
			draw_string(SERIF, p+Vector2(12,32), layout.pack_names[i], HORIZONTAL_ALIGNMENT_LEFT, width-24, 23, color)
			draw_string(SANS, p+Vector2(12,60), "%d chart" % count if key.is_empty() else "%d chart  ·  %s" % [count,key], HORIZONTAL_ALIGNMENT_LEFT,width-24,15,Palette.MIST)
			draw_line(p+Vector2(12,78),p+Vector2(width-12,78),Color(color,0.9 if i == selected else 0.35),2)
