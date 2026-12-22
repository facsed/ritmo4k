## Composizione della home su ogni formato: comandi dentro lo schermo, senza sovrapposizioni, volto
## libero dal menu e nessuna zona scoperta dalla tavola.
extends TestCase

## Dimensioni logiche (viewport) dei formati reali: lato corto o lungo secondo lo stretch "expand".
const WINDOWS: Array[Vector2] = [
	Vector2(1280, 720), Vector2(1366, 768), Vector2(1920, 1080), Vector2(3840, 2160),
	Vector2(1280, 800), Vector2(1024, 768), Vector2(2048, 1536), Vector2(1280, 1024), Vector2(800, 800),
	Vector2(1600, 720), Vector2(2340, 1080), Vector2(2400, 1080), Vector2(2560, 1080), Vector2(3440, 1440),
	Vector2(5120, 1440), Vector2(3840, 1080), Vector2(2208, 1768), Vector2(640, 360),
	Vector2(720, 1280), Vector2(1080, 1920), Vector2(1080, 2340), Vector2(1080, 2400), Vector2(768, 1024),
	Vector2(1200, 1920), Vector2(900, 1000), Vector2(1440, 3440),
]
const NOTCH := Vector4(70, 0, 40, 24)


static func logical(window: Vector2) -> Vector2:
	return window / minf(window.x / 1280.0, window.y / 720.0)


func test_comandi_dentro_lo_schermo_e_separati() -> void:
	for window in WINDOWS:
		for insets: Vector4 in [Vector4.ZERO, NOTCH]:
			var size: Vector2 = logical(window)
			var c := HomeComposition.compute(size, insets)
			var usable := Rect2(insets.x, insets.y, size.x - insets.x - insets.z, size.y - insets.y - insets.w).grow(0.5)
			var name: String = "%s %s" % [window, insets]
			assert_true(usable.encloses(c.menu), "menu fuori: " + name)
			assert_true(usable.encloses(c.player), "lettore fuori: " + name)
			assert_false(c.menu.intersects(c.player), "menu sul lettore: " + name)
			assert_true(c.unit >= 0.9, "comandi troppo piccoli (%.2f): %s" % [c.unit, name])


func test_volto_visibile_e_libero_dal_menu() -> void:
	for window in WINDOWS:
		var size: Vector2 = logical(window)
		var c := HomeComposition.compute(size)
		var k: float = c.art.size.x / HomeComposition.ART.x
		# occhi e bocca nella tavola: x 690..930, y 320..480
		var face := Rect2(c.art.position + Vector2(690, 320) * k, Vector2(240, 160) * k)
		assert_true(Rect2(Vector2.ZERO, size).encloses(face), "volto tagliato: %s" % window)
		assert_false(face.intersects(c.menu), "menu sul volto: %s" % window)
		assert_false(face.intersects(c.player), "lettore sul volto: %s" % window)


func test_la_tavola_copre_lo_schermo() -> void:
	for window in WINDOWS:
		var size: Vector2 = logical(window)
		var c := HomeComposition.compute(size)
		assert_almost(c.art.size.x / c.art.size.y, HomeComposition.ART.aspect(), 0.001, "proporzioni")
		assert_true(c.art.position.y <= 0.0, "fascia scoperta in alto: %s" % window)
		if c.portrait:
			assert_true(c.fade.y <= c.art.end.y, "la sfumatura finisce prima della tavola: %s" % window)
			assert_true(c.art.position.x <= 0.5 and c.art.end.x >= size.x - 0.5, "lati scoperti: %s" % window)
		else:
			assert_true(c.art.end.y >= size.y - 0.5, "fascia scoperta in basso: %s" % window)
			# Solo i formati larghissimi lasciano fasce ai lati, uguali tra loro (specchio nel buio).
			if c.art.size.x < size.x - 0.5:
				assert_true(size.aspect() > 2.2, "fasce laterali inattese: %s" % window)
				assert_almost(c.art.position.x, size.x - c.art.end.x, 0.5, "fasce diverse: %s" % window)


func test_lettore_su_due_righe_solo_se_stretto() -> void:
	assert_true(HomeComposition.compute(logical(Vector2(1080, 2400))).stacked, "telefono verticale")
	for window: Vector2 in [Vector2(768, 1024), Vector2(900, 1000), Vector2(1280, 720)]:
		assert_false(HomeComposition.compute(logical(window)).stacked, "una riga: %s" % window)


func test_dimensione_nulla() -> void:
	assert_false(HomeComposition.compute(Vector2.ZERO).player.has_area())


## Cambiare tema aggiorna i colori e butta gli stili costruiti con quelli vecchi.
func test_attivazione() -> void:
	HubTheme.activate(HubTheme.AMETISTA)
	var before: Theme = UiTheme.get_theme()
	assert_false(HubTheme.activate("inesistente"), "già sul primo tema")
	assert_true(HubTheme.activate(HubTheme.CREMISI))
	assert_true(UiTheme.get_theme() != before, "tema dei controlli non ricostruito")
	assert_true(Palette.LAVENDER.r > Palette.LAVENDER.b, "accento caldo")
	assert_true(Palette.tint("25283e").r > Palette.tint("25283e").b, "sfumature calde")
	assert_true(HubTheme.activate(HubTheme.AMETISTA))
	assert_eq(Palette.NIGHT, Color("#0D1023"))
	assert_eq(Palette.tint("25283e"), Color("25283e"))


static func _contrast(a: String, b: String) -> float:
	var la: float = Color(a).srgb_to_linear().get_luminance()
	var lb: float = Color(b).srgb_to_linear().get_luminance()
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


func test_temi() -> void:
	var ids: Dictionary = {}
	for t in HubTheme.all():
		ids[t.id] = true
		assert_true(ResourceLoader.exists(t.art_path), "manca la tavola di " + t.title)
		if t.layers != "":
			for file: String in ["fondo", "dettagli", "capelli", "corpo", "mani", "palpebre"]:
				assert_true(ResourceLoader.exists(t.layers + file + ".webp"), "manca il livello %s di %s" % [file, t.title])
		assert_true(t.title.length() > 3)
	assert_eq(ids.size(), HubTheme.all().size(), "id ripetuti")
	for t in HubTheme.all():
		assert_eq(t.menu.size(), 10, "colori dei menu di " + t.title)
		# Contrasto WCAG: testi leggibili sui pannelli, testo scuro leggibile sull'azione principale.
		for ink: String in ["IVORY", "LAVENDER", "MOONLIGHT", "MIST", "MUTED"]:
			for ground: String in ["NIGHT", "OCEAN", "VEIL_RAISED"]:
				assert_true(_contrast(t.menu[ink], t.menu[ground]) >= 4.5, "%s: %s su %s" % [t.title, ink, ground])
	assert_eq(HubTheme.by_id("cremisi").title, "Eclissi Cremisi")
	assert_eq(HubTheme.by_id("inesistente").id, HubTheme.AMETISTA, "profilo con un tema sconosciuto")


func test_colori_dei_giudizi() -> void:
	assert_eq(Palette.judgement_color(Judgement.Type.PERFECT), Color.WHITE)
	assert_eq(Palette.judgement_color(Judgement.Type.GREAT), Palette.ACCENT_GOLD)
