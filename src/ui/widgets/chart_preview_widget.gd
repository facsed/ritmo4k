## Anteprima live della mappa nel Song Select: riusa lo STESSO renderer del gameplay
## (ManiaPlayfield o TaikoPlayfield di Agent B) in sola lettura (`preview_mode`), dentro un
## Control con `clip_contents` così le note non escono dal riquadro.
## Il Song Select lo guida con `set_time(preview_time_ms)` a ogni frame.
class_name ChartPreviewWidget
extends Control

var is_taiko: bool = false
var playfield: Control = null

var _status: Label
var _pause_badge: PanelContainer = null


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_PASS
	_status = Ui.label("", "MutedLabel", HORIZONTAL_ALIGNMENT_CENTER)
	_status.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.z_index = 2
	add_child(_status)


## Crea (o riusa) il renderer giusto per la modalità della mappa.
func set_mode(taiko: bool) -> void:
	if playfield != null and taiko == is_taiko:
		return
	is_taiko = taiko
	if playfield != null:
		playfield.queue_free()
	if taiko:
		var t := TaikoPlayfield.new()
		t.preview_mode = true
		t.scroll_multiplier = Settings.taiko_scroll_multiplier
		t.aspect_lock = "full"  # nell'anteprima usiamo tutto il riquadro disponibile
		playfield = t
	else:
		var m := ManiaPlayfield.new()
		m.preview_mode = true
		m.scroll_speed = Settings.scroll_speed
		playfield = m
	playfield.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	playfield.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(playfield)
	move_child(playfield, 0)


func set_beatmap(b: BeatmapData, skin: SkinConfig, visual_mods: Array[int]) -> void:
	if playfield == null:
		set_mode(b != null and b.mode == BeatmapData.Mode.TAIKO)
	playfield.set("skin", skin)
	playfield.set("visual_mods", visual_mods)
	playfield.call("set_beatmap", b)
	show_status("" if b != null else "Anteprima non disponibile")


func set_visual_mods(mods: Array[int]) -> void:
	if playfield != null:
		playfield.set("visual_mods", mods)
		playfield.queue_redraw()


func set_time(t_ms: float) -> void:
	if playfield != null:
		playfield.call("set_time", t_ms)


## Messaggio sopra l'anteprima ("Caricamento…"); stringa vuota per nasconderlo.
func show_status(text: String) -> void:
	_status.text = text
	_status.visible = text != ""


## Mostra il badge "PAUSA" sopra il renderer (anteprima ferma, si può ancora scorrere).
func set_paused_icon(paused: bool) -> void:
	if _pause_badge == null:
		_pause_badge = Ui.badge("❚❚ PAUSA", Palette.TEXT_PRIMARY)
		_pause_badge.z_index = 3
		_pause_badge.position = Vector2(8, 8)
		add_child(_pause_badge)
	_pause_badge.visible = paused
