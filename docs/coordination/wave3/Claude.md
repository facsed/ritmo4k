# Revisione tecnica Wave 3 — Ritmo4K

Analisi statica, senza eseguire codice, dei sette file allegati: `song_select.gd` intero, `main_hub.gd`, `music_player_card.gd`, `library_controls.gd`, `hub_backdrop.gd`, `void_stage.gdshader` e `corrections_probe.gd`. Quattro rilievi ordinati per gravità; in fondo, le verifiche che il probe non copre.

---

## 1. Alta: rate e mod si perdono quando si apre la libreria dalla card del player

**File / funzione:** `song_select.gd` → `_restore_skin_view()`

Quando si tocca la card nell'hub, `_on_player_open` imposta `Game.library_request`. In `_build`, `_requested_path` non è vuoto e `_restore_skin_view` azzera tutto `Game.library_return`, comprese le voci `rate` e `mods`. Il rate torna quindi a `Game.play_settings.custom_rate`, cioè all'ultima partita, oppure a 1,00× se in questa sessione non si è ancora giocato. Il commento dice che la richiesta del lettore deve vincere sul filtro, non sulle impostazioni di gioco.

**Passaggi:**
1. Avvia una sessione nuova, premi Gioca, alza il rate a 1,25× con «+» e attiva DT.
2. Premi Indietro per tornare all'hub. `_leave_preview` salva uno snapshot con rate 1,25.
3. Tocca la card del player, sul titolo e non sui pulsanti.

**Atteso:** rate 1,25× e DT attivi.
**Osservato:** 1,00× e nessuna mod. Se invece si rientra con «Gioca», il rate resta 1,25×.

```diff
 func _restore_skin_view() -> void:
 	if not _requested_path.is_empty():
+		# La richiesta del lettore sostituisce la selezione, non mod e rate.
+		if not Game.library_return.is_empty():
+			_mods = Game.library_return.mods.duplicate()
+			_custom_rate = Game.library_return.rate
 		Game.library_return = {}
```

Alla fine di `_build` ci sono già `_update_rate_ui()` e `_update_mods_ui()`, quindi non serve altro. Per il probe: imposta `_custom_rate = 1.25`, chiama `handle_back()`, poi imposta `Game.library_request = path`, crea un nuovo `SongSelectScreen` e verifica `_custom_rate == 1.25`.

---

## 2. Media: nello spettro della card la parte «suonata» non coincide con il cursore

**File / funzione:** `music_player_card.gd` → `_draw_spectrum()`

Quando `_time` è visibile (`size.x >= 720`), la larghezza dello spettro include anche la separazione e l'etichetta del tempo, circa 14 + 96 px. Il cambio colore oro→lavanda avviene a `t = ratio` su questa larghezza estesa, mentre il cursore è a `ratio * _track.size.x`. Lo scarto è `ratio × (sep + time.x)`: circa 55 px a metà brano, circa 110 px alla fine. Nel seek in pausa l'utente vede due posizioni diverse.

**Passaggi:** con una card larga almeno 720 px metti in pausa e trascina fino al 50%.
**Atteso:** il colore cambia sotto il cerchio bianco.
**Osservato:** il colore cambia circa 55 px più a destra.

```diff
 	var count := maxi(1, int(width / 6))
+	var played := ratio * _track.size.x / maxf(1.0, width)
 	var phase := ratio * 600.0 if HubBackdrop.motion else 0.0
@@
-		var col := Color("ffdb9c").lerp(Color("c3a6ef"), smoothstep(ratio-0.06,ratio+0.06,t))
+		var col := Color("ffdb9c").lerp(Color("c3a6ef"), smoothstep(played-0.06,played+0.06,t))
```

---

## 3. Media (costo): `_art()` crea uno shader nuovo per ogni pezzo del menu

**File / funzione:** `main_hub.gd` → `_art()`

Ogni chiamata crea un nuovo `Shader` e un nuovo `ShaderMaterial` con lo stesso codice. Le chiamate sono quattro (titolo, Gioca, Importa, Skin): a ogni ingresso nell'hub ci sono quattro compilazioni, e quattro materiali diversi sullo stesso atlante impediscono di raggruppare quei disegni in un'unica chiamata. Lo shader usa solo valori incorporati (`UV`, `TEXTURE_PIXEL_SIZE`, `SCREEN_PIXEL_SIZE`) e nessun uniform, quindi si può condividere senza effetti visivi.

```diff
+static var _fade: ShaderMaterial
+
 func _art(rect: Rect2) -> TextureRect:
 	...
 	artwork.mouse_filter = Control.MOUSE_FILTER_IGNORE
-	var shader := Shader.new()
-	shader.code = """
+	if _fade == null:
+		var shader := Shader.new()
+		shader.code = """
 ...
 """
-	var fade := ShaderMaterial.new()
-	fade.shader = shader
-
-	artwork.material = fade
+		_fade = ShaderMaterial.new()
+		_fade.shader = shader
+	artwork.material = _fade
 	return artwork
```

**Come verificarlo:** confronta `Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME` e l'eventuale scatto all'ingresso nell'hub, prima e dopo la modifica.

---

## 4. Bassa / da confermare: la scala verticale del menu non ha un limite minimo

**File / funzione:** `main_hub.gd` → `_fit_menu()`

- **Certo:** la prima chiamata da `_build` avviene con `content.size == 0`, quindi `menu.scale.y = min(..., 0/540) = 0`. Fino al primo `resized` la trasformazione non è invertibile.
- **Condizionale:** `scale_x` è limitato a 0,8 o più, mentre `scale.y` non ha un minimo. Importa (65 px nell'atlante) scende sotto i 44 px quando `scale.y < 0,677`, cioè con altezza di `content` sotto circa 366 px. Prima ancora tocca al MenuButton «TEMA» (35 px), che può finire sotto la card.

```diff
 func _fit_menu(menu: Control, content: Control) -> void:
+	if content.size.y <= 0.0:
+		return
 	var scale_x := clampf((content.size.x + 68.0) / 1349.0, 0.8, 1.2)
```

**Come verificarlo:** `project.godot` e `UiScreen` (dove dovrebbe essere gestita la safe area) non sono allegati.
- Se lo stretch è `canvas_items` con aspetto `expand` e base 698 px di altezza, l'altezza di `content` resta intorno a 570 e il problema non si presenta.
- Altrimenti, lancia il probe con `--resolution 1349x480` e su un dispositivo con notch; controlla `get_global_rect().size.y >= 44` per i tre pulsanti e l'assenza di sovrapposizione con la card.

Alzare il minimo da solo non basta: con `content` sotto circa 290 px il menu finirebbe sopra la card. Serve una decisione di layout, fuori dalla portata di una modifica minima.

---

## Verifiche che il probe non copre

- **Commutazione libreria/anteprima:** nessuna regressione trovata. `_toggle_preview` → `_page(0)` → `_bind_preview` mantengono `_current`, e il probe verifica selezione e limiti della barra. Non verifica il focus da tastiera dopo una chiusura col mouse, né il caso in cui `_clear_selection` (dopo una nuova scansione) chiude l'anteprima con «Record locali» aperto: `closed` dà il focus a `_close_preview`, che è nascosto. Verifica: apri i record, chiama `Library.scan_now()` dopo aver rimosso la mappa e controlla `gui_get_focus_owner()`.
- **Seek in pausa (anteprima):** il probe copre solo la card. Per `_flush_seek` in pausa va verificato che `SongClock.time_ms()` restituisca subito la nuova posizione, altrimenti il playhead torna indietro per un frame: controlla `_graph.playhead_ms` subito dopo `_on_scrub_ended(t)` con `_clock.is_paused()`.
- **Touch reale sulla card:** con `emulate_mouse_from_touch` attivo l'evento mouse emulato arriva prima del touch e imposta `_pointer = -1`; il touch successivo viene ignorato, quindi il comportamento è corretto, ma il probe usa `push_input`, che non emula nulla. Va verificato su dispositivo trascinando il dito.
- **Guest:** il probe copre login, ripristino e logout. Non copre il nickname di soli spazi: `valid_name` riceve il testo non ripulito, ma si salva `strip_edges()`; va controllato se `GuestProfile.valid_name` toglie gli spazi da sé (codice non allegato). Non copre nemmeno l'uscita dall'hub durante `_load_photo`: `_exit_tree` chiama `collect()` ma non azzera `_photo_job`, e la coroutine riprende su un'istanza liberata.
- **Animazioni:** `Stardust` ridisegna a 24 Hz e ogni ridisegno fa rieseguire il frammento di `void_stage` su tutto lo schermo. Misurabile con `--print-fps` e `Performance.TIME_PROCESS`, con «Animazioni» attivo e disattivato. Inoltre `HubBackdrop.motion` è statico e non viene salvato: al riavvio torna attivo.
