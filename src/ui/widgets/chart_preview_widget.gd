## Anteprima live della mappa nel Song Select: riusa lo STESSO renderer del gameplay
## (ManiaPlayfield o TaikoPlayfield di Agent B) in sola lettura (`preview_mode`), dentro un
## Control con `clip_contents` così le note non escono dal riquadro.
## Il Song Select lo guida con `set_time(preview_time_ms)` a ogni frame.
##
## AUTOPLAY (v0.4): un PreviewAutoplayController colpisce ogni nota al suo tempo con giudizio
## massimo; il renderer, in preview_mode con preview_effects, mostra recettori accesi, lampi,
## note che spariscono, note lunghe tenute, combo che sale e il giudizio "MAX".
## Un salto all'indietro (ripartenza del loop) o in avanti (seek) riparte da combo 0.
class_name ChartPreviewWidget
extends Control

var rate := 1.0:
	set(value):
		rate = value
		if playfield != null:
			playfield.set("rate", rate)
			playfield.queue_redraw()
var is_taiko: bool = false
var playfield: Control = null

## Salto in avanti oltre il quale non si "recuperano" i colpi saltati ma si riparte da lì.
const JUMP_MS := 250.0

var _status: Label
var _auto := PreviewAutoplayController.new()
var _has_map: bool = false
var _last_t: float = NAN
## Evento riusato per gli effetti (nessuna allocazione per colpo).
var _ev := HitEvent.new()
var _pause_badge: PanelContainer = null


func _ready() -> void:
	clip_contents = true
	resized.connect(_fit_playfield)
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
		playfield.hide()
		playfield.queue_free()
	if taiko:
		var t := TaikoPlayfield.new()
		t.preview_mode = true
		t.scroll_multiplier = Settings.taiko_scroll_multiplier
		t.aspect_lock = Settings.taiko_aspect_lock
		playfield = t
	else:
		var m := ManiaPlayfield.new()
		m.preview_mode = true
		m.scroll_speed = Settings.scroll_speed
		m.particles_enabled = false  # nel riquadro piccolo le scintille sono solo rumore
		playfield = m
	playfield.set("rate", rate)
	playfield.set("preview_effects", true)
	playfield.set("autoplay", _auto)
	playfield.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(playfield)
	move_child(playfield, 0)


func set_beatmap(b: BeatmapData, skin: SkinConfig, visual_mods: Array[int]) -> void:
	if playfield == null:
		set_mode(b != null and b.mode == BeatmapData.Mode.TAIKO)
	playfield.set("skin", skin)
	playfield.set("visual_mods", visual_mods)
	playfield.call("set_beatmap", b)
	_fit_playfield()
	_auto.bind(b)
	_has_map = b != null
	_last_t = NAN
	playfield.call("reset_effects")
	show_status("" if b != null else "Anteprima non disponibile")


func set_visual_mods(mods: Array[int]) -> void:
	if playfield != null:
		playfield.set("visual_mods", mods)
		playfield.queue_redraw()


func set_time(t_ms: float) -> void:
	if playfield == null or t_ms == _last_t:
		return
	if _has_map:
		_advance(t_ms)
	playfield.call("set_time", t_ms)


## Fa avanzare l'autoplay e ne passa il risultato al renderer.
func _advance(t: float) -> void:
	if is_nan(_last_t) or t < _last_t - 1.0 or t > _last_t + JUMP_MS:
		_auto.seek(t)
		playfield.call("reset_effects")
	else:
		_auto.step(t)
	_last_t = t
	playfield.set("combo", _auto.combo)
	var lanes: Array[bool] = playfield.get("pressed")
	if not is_taiko:
		for c in lanes.size():
			lanes[c] = _auto.lane_lit(c, t)
	for k in _auto.event_count():
		var oi: int = _auto.event_object(k)
		_ev.object_index = oi
		_ev.is_tail = _auto.event_is_tail(k)
		_ev.time_ms = t
		_ev.offset_ms = 0.0
		if is_taiko:
			_ev.judgement = Judgement.Type.GREAT
			var kat: bool = (playfield.get("beatmap") as BeatmapData).hit_objects[oi].is_kat
			_ev.lane = TaikoRuleset.Lane.KAT_LEFT if kat else TaikoRuleset.Lane.DON_LEFT
		else:
			_ev.judgement = Judgement.Type.PERFECT
			_ev.lane = _auto.event_lane(k)
		playfield.call("on_judged", _ev)


## Messaggio sopra l'anteprima ("Caricamento…"); stringa vuota per nasconderlo.
func show_status(text: String) -> void:
	_status.text = text
	_status.visible = text != ""


## Mostra il badge "PAUSA" sopra il renderer (anteprima ferma, si può ancora scorrere).
func set_paused_icon(paused: bool) -> void:
	if _pause_badge == null and not paused:
		return
	if _pause_badge == null:
		_pause_badge = Ui.badge("❚❚ PAUSA", Palette.TEXT_PRIMARY)
		_pause_badge.z_index = 3
		_pause_badge.position = Vector2(8, 8)
		add_child(_pause_badge)
	_pause_badge.visible = paused


func _fit_playfield() -> void:
	if not is_inside_tree() or playfield == null or not playfield.get("preview_mode") or size.x <= 0 or size.y <= 0:
		return
	var vs := get_viewport_rect().size
	var safe := TouchInputRouter.viewport_safe_rect(vs)
	var bounds: Rect2
	if is_taiko:
		playfield.size = safe.size * Vector2(1, 0.34)
		bounds = Rect2(Vector2.ZERO, playfield.size)
	else:
		var mania := playfield as ManiaPlayfield
		if mania.skin == null:
			return
		mania.layout_visual(safe)
		bounds = mania.stage_bounds()
	var factor := minf(size.x / maxf(1, bounds.size.x), size.y / maxf(1, bounds.size.y))
	playfield.scale = Vector2.ONE * factor
	playfield.position = size * 0.5 - bounds.get_center() * factor
