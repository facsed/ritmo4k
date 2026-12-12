## Toast dell'importazione globale (v0.6, piano 3.3): avanzamento ("Importazione 3/12…"),
## riepilogo finale ("10 importati · 1 duplicato · 1 errore") e azioni contestuali:
## "Attiva skin" dopo una .osk, "Apri in selezione" dopo una mappa (se non si è già nel
## Song Select, dove la mappa viene selezionata da sola).
## È un CanvasLayer sopra tutto (layer 100) e NON blocca il gioco: la radice ignora il mouse,
## solo il pannello e i suoi pulsanti lo ricevono. Lo crea e lo pilota ImportService.
class_name ImportToastOverlay
extends CanvasLayer

const TOAST_AUTO_DISMISS_SEC := 5.0
const TOAST_SKIN_DISMISS_SEC := 8.0
const WIDTH := 420.0

var _root: Control
var _panel: PanelContainer
var _label: Label
var _bar: ProgressBar
var _actions: HBoxContainer
var _hide_at_msec: int = 0
var _last_skin: String = ""
var _last_map: String = ""


func _ready() -> void:
	layer = 100
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.theme = UiTheme.get_theme()
	add_child(_root)
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UiTheme.box(Palette.SURFACE_ELEVATED, Palette.ACCENT_MANIA, 1, 12, 16, 10))
	_panel.visible = false
	_root.add_child(_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	_panel.add_child(col)
	_label = UiTextPolicy.multiline(Label.new())
	col.add_child(_label)
	_bar = ProgressBar.new()
	_bar.min_value = 0.0
	_bar.max_value = 1.0
	_bar.show_percentage = false
	_bar.custom_minimum_size.y = 6
	col.add_child(_bar)
	_actions = HBoxContainer.new()
	_actions.add_theme_constant_override("separation", 8)
	_actions.alignment = BoxContainer.ALIGNMENT_END
	col.add_child(_actions)
	var svc: Node = get_parent()
	svc.connect("batch_started", _on_batch_started)
	svc.connect("job_progress", _on_progress)
	svc.connect("batch_finished", _on_batch_finished)
	svc.connect("skin_imported", func(n: String) -> void: _last_skin = n)
	svc.connect("beatmap_imported", _on_beatmap_imported)
	svc.connect("deferred_for_gameplay", _on_deferred)
	get_viewport().size_changed.connect(_place)


func _enabled() -> bool:
	return bool(get_parent().get("show_toasts"))


func _on_batch_started(_total: int) -> void:
	_last_skin = ""
	_last_map = ""
	_show("Importazione…", true, [])


func _on_progress(done: int, total: int, fraction: float, _phase: String) -> void:
	if not _panel.visible or total <= 0:
		return
	if done >= total:
		return
	_label.text = "Importazione %d/%d…" % [mini(done + 1, total), total]
	_bar.value = ImportProgress.overall(done, total, fraction)
	_hide_at_msec = 0


func _on_deferred(count: int) -> void:
	_show("%d file in attesa: si importano a fine partita" % count, false, [])
	_hide_at_msec = Time.get_ticks_msec() + int(TOAST_AUTO_DISMISS_SEC * 1000.0)


func _on_beatmap_imported(osu_path: String) -> void:
	_last_map = osu_path
	var scene: Node = get_tree().current_scene
	if scene != null and scene.has_method("select_imported"):
		scene.call("select_imported", osu_path)  # già nel Song Select: selezione automatica


func _on_batch_finished(summary: ImportQueue.ImportBatchSummary) -> void:
	var actions: Array = []
	if _last_skin != "":
		var skin: String = _last_skin
		actions.append(["Attiva skin", func() -> void:
			get_parent().call("activate_skin", skin)
			_show("Skin attiva: " + skin, false, [])
			_hide_at_msec = Time.get_ticks_msec() + 2500])
	var scene: Node = get_tree().current_scene
	if _last_map != "" and not (scene != null and scene.has_method("select_imported")) and not Router.is_in_gameplay():
		var map: String = _last_map
		actions.append(["Apri in selezione", func() -> void:
			get_parent().call("open_in_song_select", map)
			_panel.visible = false])
	_show(summary.text(), false, actions)
	_bar.value = 1.0
	var secs: float = TOAST_SKIN_DISMISS_SEC if _last_skin != "" else TOAST_AUTO_DISMISS_SEC
	_hide_at_msec = Time.get_ticks_msec() + int(secs * 1000.0)


func _show(text: String, with_bar: bool, actions: Array) -> void:
	if not _enabled():
		return
	_label.text = text
	_bar.visible = with_bar
	for c in _actions.get_children():
		_actions.remove_child(c)
		c.queue_free()
	for a in actions:
		var b := Button.new()
		b.text = str(a[0])
		b.custom_minimum_size = Vector2(0, UiTheme.TOUCH_MIN)
		b.pressed.connect(a[1])
		_actions.add_child(b)
	_actions.visible = not actions.is_empty()
	_panel.visible = true
	_place()


func _place() -> void:
	if _panel == null:
		return
	var vs: Vector2 = get_viewport().get_visible_rect().size
	var safe: Rect2 = TouchInputRouter.viewport_safe_rect(vs)
	_panel.reset_size()
	var w: float = minf(WIDTH, safe.size.x - 32.0)
	_panel.custom_minimum_size.x = w
	_panel.size = Vector2(w, _panel.get_combined_minimum_size().y)
	# in alto al centro: lontano dalle colonne e dal pulsante "Salta"
	_panel.position = Vector2(safe.get_center().x - w * 0.5, safe.position.y + 12.0)


func _process(_delta: float) -> void:
	if _hide_at_msec > 0 and Time.get_ticks_msec() >= _hide_at_msec:
		_hide_at_msec = 0
		_panel.visible = false
