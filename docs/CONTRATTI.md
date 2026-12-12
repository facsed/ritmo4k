# Contratti, perimetri e punti di integrazione

Documento dell'Orchestrator. Le firme pubbliche elencate qui sono **congelate**: puoi
cambiare l'implementazione, non la firma. Se una firma va cambiata, scrivilo nel rapporto.

## Adattamenti rispetto a docs/SPEC.md
- Target di questa consegna: **eseguibile Windows**. Tutto il codice mobile (multitouch, safe area,
  layout touch, orientamento, tasto Indietro, latenza Android) va comunque scritto e reso
  provabile su PC (tastiera + mouse; `TouchInputRouter` deve accettare anche il mouse come dito 0
  quando un'opzione di debug è attiva).
- Test headless senza addon (framework minimo in `tests/framework/`), runner `scripts/run_tests.ps1`.
- Nomi originali: mod in italiano (vedi `ModSystem.definitions()`), modalità "4K" e "Tamburo".
- App in **orizzontale** (1280×720 di riferimento, stretch `canvas_items`/`expand`). Il layout 4K
  "portrait" ruota lo schermo durante la partita sui dispositivi mobili.
- Mappe incluse nel gioco: `res://songs/<cartella>/`. Importate dall'utente: `user://songs/`.
  Skin: `user://skins/<nome>/`. Cache libreria: `user://library_cache.bin`. Punteggi: `user://scores_index.json` + `user://replays/<id>.r4k`.

## Modelli congelati (`src/core/models/`, proprietario Orchestrator)
| Classe | Ruolo |
|---|---|
| `BeatmapData` | mappa completa (metadati, difficoltà, eventi, timing point, oggetti) + helper (`sv_at`, `bpm_at`, `is_kiai_at`, `dominant_bpm`, `duplicate_beatmap`, `sort_and_reindex`) |
| `HitObjectData` | oggetto: `kind` (NOTE, HOLD, TAIKO_HIT, DRUMROLL, SWELL), `time_ms`, `end_time_ms`, `column`, `is_kat`, `is_big`, `ticks_ms`, `required_hits`, `hitsound`, `index` |
| `TimingPointData` | rosso/verde, `beat_length`, `sv`, `kiai`, `meter` |
| `Judgement` | enum `Type` comune (PERFECT=MAX, GREAT=300, GOOD=200, OK=100, MEH=50, MISS, TICK_HIT, TICK_MISS) |
| `HitEvent` | giudizio emesso dal ruleset (`object_index`, `judgement`, `offset_ms` diviso per il rate, `time_ms`, `lane`, `is_tail`, `is_strong`) |
| `ModId` | enum delle mod |
| `PlaySettings` | mod, rate, keep_pitch, scroll speed, scoring mode, offset, pratica A-B |
| `PlayResult` | risultato (punteggio, accuracy 0..1, conteggi, eventi, UR, scarto medio, grado) + JSON |
| `ChartDensityData` | grafico densità a strati + JSON |
| `BeatmapInfo` | voce leggera della libreria + JSON + `safe_preview_time_ms()` |
| `SkinConfig` | valori skin.ini 4K/Tamburo + `textures` per chiave |

## Agent A — Core & Rulesets (worktree `wt\core`, branch `feat/core-rulesets`)
Perimetro: `src/core/parsers/*`, `src/core/rulesets/*`, `src/core/analysis/*`, `src/runtime/beatmap_library.gd`,
`tests/unit/core/*` (tranne `test_models.gd`), `tests/data/*`, `tools/*`, `songs/*`.
API congelate (esistono già come versione base):
- `OsuParser.parse_file(path, headers_only=false) -> BeatmapData`, `parse_text(text, folder="", headers_only=false)`, `static var last_error`
- `OszImporter.import_osz(zip_path, songs_root="user://songs") -> String`, `extract_zip(zip, dest) -> bool`, `sanitize_name(n)`
- `HitWindows.create(b, s) -> HitWindows` con `window(j)`, `miss_window()`, `judge(abs_offset) -> Judgement.Type`; sottoclassi `ManiaHitWindows`, `TaikoHitWindows`
- `Ruleset.create(b, s) -> Ruleset`; `signal judged(event)`; `states: PackedByteArray` (ObjectState);
  `lane_count()`, `press(lane, t)`, `release(lane, t)`, `update(t)`, `is_finished()`, `judgeable_count()`,
  `autoplay_frames() -> Array[[t, lane, pressed]]`; `TaikoRuleset.Lane` (KAT_LEFT, DON_LEFT, DON_RIGHT, KAT_RIGHT)
  — `ManiaRuleset` espone anche `holding_count() -> int` (note lunghe tenute ora) da aggiungere.
- `ScoreProcessor.create(b, s, judgeable) -> ScoreProcessor`; `apply(e)`, `score`, `combo`, `max_combo`, `counts`,
  `accuracy() -> float (0..1)`, `grade() -> String`, `judged_count()`, `build_result(health) -> PlayResult`, `signal changed`
- `HealthProcessor.create(b, s, judgeable)`; `apply(e)`, `update(t, holding)`, `hp` (0..1), `failed`, `passed()`, `signal failed_now`
- `ModSystem.definitions()`, `definition(id)`, `is_compatible(active, id)`, `effective_rate(s)`, `changes_pitch(s)`,
  `score_multiplier(mode, s)`, `apply_to_beatmap(b, s) -> BeatmapData` (copia)
- `ChartDensityCalculator.compute(b, buckets=160) -> ChartDensityData`
- Autoload `Library`: `get_all()`, `scan_async()`, `is_scanning()`, `load_full(info)`, `import_osz(path) -> int`,
  `static build_info(path)`, segnali `scan_started`, `scan_progress(done,total)`, `scan_finished(count)`, `library_changed`.

## Agent B — Gameplay, Skin & Mobile (worktree `wt\gameplay`, branch `feat/gameplay-mobile`)
Perimetro: `src/runtime/*` (tranne `beatmap_library.gd`), `src/gameplay/*`, `tests/unit/runtime/*`, `tests/unit/gameplay/*`, `tests/data/skins/*`.
API congelate (stub già presenti, da implementare):
- `SongClock` (Node): `load_stream`, `load_path(path) -> bool`, `set_rate(rate, keep_pitch)`, `get_rate()`, `set_volume_linear(v)`,
  `start(from_ms=0, with_lead_in=true)`, `play(from_ms)`, `pause()`, `resume()`, `seek(ms)`, `stop()`, `is_playing()`, `is_paused()`,
  `time_ms() -> float`, `length_ms()`, `lead_in_ms`, `audio_offset_ms`, `signal finished`
- `AudioLoader.load_audio(path) -> AudioStream`
- Autoload `Sfx`: `play(name, volume=1.0)`, `set_enabled(b)`; nomi: don, kat, don_big, kat_big, hit, click, ui_tap, ui_back, combo_break
- `SkinLoader`: `builtin()`, `load_by_name(name)`, `load_skin_dir(folder)`, `list_skins()`, `import_osk(path) -> String`
- `TouchInputRouter` (Node): `signal lane_pressed(lane, time_ms)`, `lane_released(lane, time_ms)`;
  static `compute_mania_zones(viewport_size) -> Array[Rect2]`, `compute_taiko_zones(viewport_size) -> Array[Dictionary]`
  (leggono `Settings`).
- `ManiaPlayfield` / `TaikoPlayfield` (Control): `beatmap`, `skin`, `scroll_speed` / `scroll_multiplier`, `time_ms`,
  `states`, `preview_mode`, `visual_mods`, `set_beatmap(b)`, `set_time(ms)`; ManiaPlayfield ha anche `pressed`.
  In `preview_mode` devono funzionare dentro un rettangolo qualsiasi (anteprima del Song Select).
- Scena `res://src/gameplay/gameplay_screen.tscn`: legge `Game.selected_info`, `Game.load_selected_beatmap()`,
  `Game.play_settings`, `Game.skin`; a fine partita `Game.save_result(result)` e `Router.goto(Router.RESULTS)`.
  Pausa con Riprendi (conto alla rovescia 2 s), Riprova, Offset rapido ±5 ms (salva `Settings.set_map_offset`),
  Velocità ±1, Esci (`Router.goto(Router.SONG_SELECT)`). Pratica: loop A–B se `play_settings.practice`.
  Esc / tasto Indietro = pausa (`handle_back() -> bool`).

## Agent C — UI, Song Select & Preview (worktree `wt\ui`, branch `feat/ui-preview`)
Perimetro: `src/ui/*` (tranne `src/ui/theme/palette.gd`), `assets/themes/*`, `assets/fonts/*`, `tests/unit/ui/*`.
Scene da creare ai percorsi del `Router`: main_hub, song_select, results_screen, settings_screen,
calibration_wizard, import_screen. Usa le API di A e B elencate sopra (non modificarle);
in sviluppo le versioni base bastano per lavorare.

## Agent D — QA & Review (worktree `wt\qa`, branch `feat/qa-suite`)
Perimetro: `tests/*` (escluse le cartelle unit degli altri agenti se non concordato), `scripts/*`.
Revisione incrociata, controllo dei livelli (nessun Node in `src/core`), smoke test esteso.

## Convenzioni chiarite dopo l'integrazione
- `audio_offset_ms` / offset per mappa: positivo = l'audio è in ritardo rispetto al clock, quindi
  il tempo di gioco viene spostato indietro (un giocatore che tocca sistematicamente tardi, scarto
  medio positivo, si corregge AUMENTANDO l'offset di quel valore).
- `visual_offset_ms`: positivo = le note vengono disegnate più tardi (più in alto/a destra).
  La calibrazione visiva salva −mediana degli scarti (ragionamento in `src/ui/logic/calibration_math.gd`).
- Gli offset sono in ms REALI: SongClock e il playfield li convertono in tempo mappa moltiplicandoli per il rate.
- `compute_mania_zones(size)` in layout verticale riceve la dimensione del viewport ruotato
  (es. 720×1280). I raggi del tamburo DRUM sono frazioni dell'altezza del viewport.
- Voci DRUM di `compute_taiko_zones`: `inner`..`outer` = intervallo di distanza dal centro della voce.
- `Router.goto_root(path)`: va a una schermata svuotando la cronologia. Il tema globale è
  assegnato da `Router` a `get_tree().root.theme`.

## Autoload (proprietario Orchestrator, `project.godot`)
`Settings` (src/app/user_settings.gd), `Game` (src/app/game_state.gd), `Router` (src/app/router.gd),
`Library` (src/runtime/beatmap_library.gd, implementazione Agent A), `Sfx` (src/runtime/audio_pool_manager.gd, Agent B).

## Wave 1 – Audio (Agente Audio & Offset, branch `v03/audio`)
API per la schermata di calibrazione della Wave 2 e per chi tocca orologio e offset.
Convenzione di segno invariata: **offset positivo = giudizi/note più tardi**.

### Orologio: `SongClock` (src/runtime/song_clock.gd), aggiunte compatibili
- Formule (documentate in testa al file):
  `judge = audio_filtrato − audio_offset_ms × rate − map_offset_ms − (is_mp3 ? mp3_offset_ms : 0)`,
  `visual = judge − visual_offset_ms × rate`.
- `raw_time_ms() -> float`: audio filtrato SENZA offset (fase "ascolto" della calibrazione).
- `judge_time_ms() -> float` (= `time_ms()`, che resta il punto da ridefinire nei clock finti),
  `visual_time_ms() -> float`, `visual_time_at(judge_ms) -> float` (stesso istante senza seconda lettura).
- Campi: `audio_offset_ms` (profilo dispositivo, ms reali), `visual_offset_ms` (ms reali),
  `map_offset_ms` (ms di brano), `mp3_offset_ms` (ms di brano), `is_mp3` (da `load_stream`),
  `diagnostics: ClockDiagnostics`. `configure_offsets(device, visual, map, mp3)`, `judge_offset_ms()`.
- `signal device_changed(device_name: String, output_latency_ms: float)`: controllo ogni 0,5 s
  di `AudioServer.output_device` e della latenza; scatta se il nome cambia o la latenza si sposta
  di oltre 10 ms. Il gameplay va in pausa e chiama `Settings.refresh_audio_profile()`.
- Diagnostica filtro: `filter_frequency_ppm()`, `filter_last_error_ms()`, `filter_resync_count()`.
- Per la calibrazione: `clock.load_stream(CalibrationTrack.generate())`, `clock.configure_offsets(...)`
  con gli offset da provare, `clock.start(0.0, true)`; i tocchi si leggono con `raw_time_ms()`
  (fase audio) o `judge_time_ms()` (verifica), il playfield si disegna con `visual_time_ms()`.

### Filtro: `ClockSmoother` (src/runtime/clock_smoother.gd)
Stessa API (`reset`, `set_rate`, `freeze`, `unfreeze`, `predicted_at`, `time_at`, `feed_audio`).
Filtro alfa-beta simmetrico con clipping di Huber (±8 ms), aggancio 1/n, integratore di frequenza
limitato a ±2000 ppm, resync oltre 100 ms × max(rate,1) confermato da 3 campioni, monotonia solo
in uscita. `feed_audio` restituisce false solo in pausa (nessun campione scartato).

### Offset a 3 livelli: `OffsetConfig` (src/core/audio/offset_config.gd, puro)
- Profili `PROFILE_SPEAKERS | PROFILE_WIRED | PROFILE_BLUETOOTH | PROFILE_CUSTOM` (`PROFILE_IDS`,
  `profile_label(id)` in italiano), `audio_offset_ms(profile="")`, `set_audio_offset_ms(ms, profile="")`,
  `set_active_profile(id)`, `profile_for_device(name)`, `assign_device(name, id)`, `select_for_device(name)`,
  `guess_profile(name)`.
- Visivo per frequenza: `refresh_bucket(hz)`, `visual_offset_ms(hz)` (frequenza esatta, altrimenti
  la più vicina salvata, altrimenti 0), `set_visual_offset_ms(ms, hz)`, `has_visual_offset_for(hz)`.
- Formule statiche: `judge_time_ms(...)`, `visual_time_ms(...)`, `judge_offset_song_ms(...)`,
  `map_offset_after_mean(current_map_ms, mean_real_ms, rate)` (per "applica scarto medio").
- `to_dict()`, `from_dict(d)`, `migrated_from_legacy(audio, visual, hz, profile)`.

### Settings (chiavi nuove, solo offset/audio)
`audio_profile`, `audio_profile_offsets`, `audio_device_profiles`, `visual_offsets_by_hz`,
`mp3_offset_ms`, `offset_model_version`, `audio_output_device`, `debug_clock_overlay`.
`audio_offset_ms` / `visual_offset_ms` restano come copie del profilo attivo / della frequenza
attuale; `set_value()` su queste due chiavi scrive nel modello (compatibilità col vecchio wizard).
Funzioni: `offset_config()`, `store_offset_config(c, key="offsets")`, `device_audio_offset_ms()`,
`visual_offset_now_ms()`, `set_device_audio_offset(ms, profile="")`, `set_visual_offset(ms, hz=0)`,
`set_active_audio_profile(id)` (su PC memorizza anche dispositivo → profilo),
`refresh_audio_profile()` (PC: profilo dal dispositivo; Android: manuale), `current_refresh_hz()`,
`apply_offsets_to(clock, osu_path)`. Migrazione automatica dei vecchi valori al primo avvio.
`PlaySettings.mp3_offset_ms` aggiunto; `audio_offset_ms` ora è l'offset del profilo attivo.

### Calibrazione (solo logica e audio)
- `CalibrationStats` (src/core/audio/calibration_stats.gd): `compute(deltas_ms) -> CalibrationStats.Estimate`
  con `offset_ms` (media troncata 10% degli inlier: il valore da salvare), `median_ms`,
  `mad_sigma_ms` (1,4826×MAD), `ci95_half_ms` (Tukey–McLaughlin, t di Student), `sample_count`,
  `inlier_count`, `outlier_count`, `inliers`, `is_reliable` (inlier ≥ 12, σ_MAD ≤ 18, IC ≤ 10),
  `reason` (italiano). Outlier oltre max(2,5 σ_MAD, 15 ms).
  `taps_to_deltas(taps_ms, beats_ms, discard_beats=4)`: battito più vicino in (−250, +250], un tocco per battito.
- `CalibrationChart` (src/core/audio/calibration_chart.gd): `BPM`, `BEAT_INTERVAL_MS` (500),
  `FIRST_BEAT_MS` (1000), `DURATION_MS` (60000), `beat_times_ms(...)`,
  `make_beatmap(mode, duration_ms, interval_ms, first_ms, lanes=4, column=-1) -> BeatmapData`
  (4K: colonne a giro o fissa; Tamburo: colpi al centro).
- `CalibrationTrack` (src/runtime/calibration_track.gd): `generate(...) -> AudioStreamWAV` mono 16 bit
  48 kHz, 120 BPM, accento (1200 Hz) ogni 4 battiti, 880 Hz sugli altri, 60 s senza loop; click
  a fase 0 esattamente sui battiti di `CalibrationChart.beat_times_ms()`.
- Segni per il wizard: fase audio → `Settings.set_device_audio_offset(estimate.offset_ms)` (tocchi in
  ritardo = offset positivo); il visivo resta "positivo = note più tardi".

### Diagnostica e input
- `ClockDiagnostics` (src/runtime/clock_diagnostics.gd, Node): `attach_if_requested(clock, parent)`
  (argomento `--diag-clock` o `Settings.debug_clock_overlay`), `record(...)` (chiamata da SongClock),
  `stats(window_s) -> {count, err_mean, err_std, err_p99, freq_ppm, latency_ms, rate_hz}`,
  `export_csv(path="") -> String` (default `user://diagnostica/orologio_*.csv`, anche con F8 e
  all'uscita), riquadro in sovraimpressione.
- `ImmediateInputMode` (src/runtime/immediate_input_mode.gd): `engage()`/`release()` di
  `Input.use_accumulated_input = false`; `TouchInputRouter` lo usa in `_enter_tree`/`_exit_tree`.
## Wave 1 – Skin (agente Skin, branch `v03/skin`)

Perimetro: `src/runtime/skin_loader.gd`, `src/core/skin/`, `src/runtime/skin/`, campi AGGIUNTI a
`src/core/models/skin_config.gd`, `tests/unit/skin/`. I campi storici di `SkinConfig` (column_width,
hit_position, `raw["_ln_meta"]`, `raw["_hd"]`, `texture(key)`, …) restano validi per i playfield attuali.

### API pubblica di SkinLoader (invariata + aggiunte)
- Invariate: `builtin()`, `load_by_name(name)`, `load_skin_dir(dir)`, `list_skins()`, `import_osk(path)`.
  `load_by_name`/`load_skin_dir` passano dalla cache su disco.
- Nuove: `import_osk_async(path, root = SKINS_ROOT) -> SkinJob`, `load_by_name_async(name)`,
  `load_skin_dir_async(dir)`. `SkinJob` ha i segnali `progress(done, total, phase)`,
  `completed(skin_name, ok)`, `loaded(skin: SkinConfig)`; lavora su un Thread, carica sulla GPU una
  pagina per frame sul thread principale; `wait()` lo completa in modo sincrono (test, strumenti).
- `SkinLoader.build_options: SkinBuildOptions` (null = `SkinBuildOptions.for_platform()`):
  `compression` (AUTO/NONE/ETC2/ASTC; AUTO = nessuna su PC, ETC2 su mobile), `high_fidelity`
  (forza non compresso), `mipmaps`, `page_size` 2048, `extrude` 2, `max_ln_height` 2048,
  `vram_budget_mb`. `SkinLoader.last_stats` riporta i tempi dell'ultima apertura.

### Struttura per il rendering (Wave 2)
- `SkinConfig.spec: SkinSpec` — skin.ini interpretato con i default per versione:
  `spec.version`, `spec.colours`, `spec.combo_colours`, `spec.mania: ManiaSkinSpec` (tutte le chiavi
  [Mania] Keys: 4), `spec.taiko: TaikoSkinSpec` (colori Don/Kat, posizioni del tamburo, tinta rullo).
- `SkinConfig.manifest: SkinManifest`, `SkinConfig.pages: Array[Texture2D]` (pagine atlas, gruppi
  "mania" e "taiko" separati), `SkinConfig.frames` (chiave -> Array di AtlasTexture).
- `SkinConfig.element(key) -> SkinElement`: `frames: Array[SkinFrame]`, `frame_ms`, `mode`
  (STATIC, LOOP, ONCE, HOLD_LOOP, BEAT, VARIANTS), `frame_index_at(elapsed_ms)`,
  `frame_for_step(step)` (BEAT/VARIANTS), `is_finished(ms)`, `source_name`, `fallback_level`.
- `SkinFrame`: `page`, `region` (Rect2i nella pagina), `offset` (pixel trasparenti tolti in alto a
  sinistra), `source_size` (dimensione del file originale), `texel_scale` (0,5 per @2x),
  `logical_size()` (dimensione in pixel SD), `percy` ({cut_px, orig_w, orig_h, y_scale} per i corpi LN).
- Comodità: `texture(key)` (AtlasTexture con margin = stessa dimensione dell'originale),
  `frame_texture(key, i)`, `animated_texture(key, elapsed_ms)`, `frame_region(key, i)` →
  {texture, region, frame} per `draw_texture_rect_region`, `resolve_key([chiavi])` (catena di ripiego;
  "" = disegno procedurale), `frame_count(key)`. Elenco delle chiavi nel commento di `skin_config.gd`.
- Layout puri (in `src/core/skin/`): `ManiaLayout.compute(spec, size, manifest.sd_sizes(), center,
  width_scale, upscroll_mode)` → colonne, quote (hit/light/score/combo), `px_per_sd` e `items:
  Array[SkinDrawItem]` statici ordinati per z, più `note_item`, `tail_item`, `body_item`,
  `body_style`, `body_tile_height`, `key_item`. `TaikoLayout.compute(spec, lane_rect, sizes)` →
  `note_items` (base tinta + overlay bianco), `roll_items`, `barline_item`, `explosion_item`,
  `overlay_frame(combo, t, beat_ms)`.
- Spazi: skin.ini in unità 480 (`px_per_unit = altezza/480`); sprite in pixel SD per schermo alto 768
  (`px_per_sd = altezza/768`); texel @2x = 0,5 SD. Tamburo: corsia = 200 unità SD.

### Cache
`user://skin_cache/<nome>_<md5 8>_v1/`: `manifest.json` (schema 1, firma = nomi dei file + skin.ini,
date di modifica delle immagini usate, opzioni) + `page_N.bin` ("R4KA": formato, mipmap, dati zstd).
Cambiare schema, opzioni o file della skin ricompila; una cache rovinata viene ricompilata.
## Wave 1 – Prestazioni (stream D, branch `v03/perf`)
Aggiunte compatibili: nessuna firma congelata è cambiata. Numeri misurati in `tests/unit/perf/*` (stampano `[bench]`).

### Finestre attive dei ruleset (per i playfield della Wave 2)
Gli oggetti di `beatmap.hit_objects` sono ordinati per `time_ms`; il ruleset tiene due indici compatti
(inizi, e massimo prefisso delle fini) costruiti in `setup()`.
- `Ruleset.get_visible_range(t_from_ms, t_to_ms) -> Vector2i`: `range(r.x, r.y)` sugli indici di
  `hit_objects` di tutti gli oggetti che iniziano entro `t_to` e finiscono da `t_from` in poi.
  Intervallo **conservativo**: dopo una nota lunga può includere qualche oggetto breve già finito
  (il playfield lo salta guardando `max(time_ms, end_time_ms) < t_from`). Due `bsearch`, zero allocazioni:
  si chiama a ogni frame con i tempi della finestra visibile (scala della mappa, come `states`).
- `Ruleset.first_index_at(t_ms) -> int`: primo oggetto con `time_ms >= t` (`hit_objects.size()` se nessuno).
- `Ruleset.on_seek(t_ms)`: riparte da `t` senza ricreare il ruleset (pratica A-B): oggetti con inizio `< t`
  saltati (stato `HIT`, nessun evento, contano come conclusi), gli altri tornano `PENDING`; cursori per
  colonna/tipo riposizionati con `bsearch`; note tenute e input in attesa azzerati; `events` non viene
  svuotato (ScoreProcessor/HealthProcessor nuovi se servono statistiche nuove). Costo O(N): solo al seek.
  Il playfield dopo un seek deve riposizionare anche i SUOI cursori (oggi `ManiaPlayfield._first` avanza soltanto).
- `is_finished()` ora è O(1) (contatore); prima scorreva tutti gli stati a ogni frame.

### Punteggi (`src/runtime/score_storage.gd`, usato da `Game`)
- File: `user://scores_index.json` (JSON Lines: intestazione + una riga leggera per partita) e
  `user://replays/<id>.r4k` (eventi in colonne, `open_compressed` ZSTD, MD5 in coda). Scrittura atomica
  `.tmp` + rinomina; il vecchio `user://scores.json` si migra da solo e diventa `scores.json.bak`.
- `Game.save_result(r)` e `Game.best_scores(path, limit)` invariati. I `PlayResult` di `best_scores`
  hanno `hit_events` **vuoto** e il meta `"score_id"`: gli eventi si chiedono con
  **`Game.load_events(r) -> Array[HitEvent]`** (in memoria se ci sono, altrimenti dal replay).
- `Game.scores: ScoreStorage` (indice caricato in background in `Game._ready`, file scritti in background).

### Libreria
- Cache ora binaria: `user://library_cache.bin` (la vecchia `library_cache.json` viene letta una volta).
- Scansione incrementale: cache del contenuto delle cartelle + confronto `modified_time` e dimensione
  (dimensione nel meta `"file_size"` di `BeatmapInfo`, `Library.SIZE_META`).
- `Library.search_all(query, keep_order=true) -> Array[BeatmapInfo]` e statica
  `BeatmapLibrary.search(infos, query, keep_order, targets)`: ricerca esatta per parole e, se non trova
  nulla, `FuzzySearch` di Godot 4.8 (tollera i refusi). Song Select oggi usa ancora `SongListLogic.matches`.
- `Library.last_cache_load_ms`: tempo di lettura della cache all'avvio (per l'overlay prestazioni).

### HUD
- `GameHud.set_values()` va chiamata a ogni frame come prima: confronta valori quantizzati e non fa
  nulla se non cambia niente di visibile. `HitErrorBar` si ridisegna solo mentre le tacche sfumano.

## Versione 0.6 – contratti nuovi

### Skin: stato degli asset (`ManiaSkinSpec.SkinAssetState`)
- `PRESENT` / `ABSENT` / `SUPPRESSED`: una chiave del `skin.ini` che punta a un'immagine vuota o
  inesistente (es. `_blank`) è SOPPRESSA. Per luci, hint, lampi e giudizi (`explicit_only`) niente
  ripiego procedurale: un elemento soppresso non si disegna. Manifest skin: schema 4.

### Palette dei giudizi (`src/ui/theme/palette.gd`)
- `judgement_color(j)`, `judgement_color_taiko(j)`, `judgement_glow_color(j)`: unica fonte dei colori
  per popup, barra degli scarti, grafico e risultati. Costanti `JUDGE_*`.

### Salta (`src/core/gameplay/skip_controller.gd`, puro)
- `configure(objects, rate, approach_ms, practice)`, `evaluate(t_ms) -> SkipState` (kind INTRO/BREAK,
  `target_ms`). Intro se la prima nota è a ≥ 3 s, pause se lo spazio è ≥ 8 s. UI: `SkipButton`.

### Importazione globale
- `ImportQueue` (src/core/import/, puro): tipo dei file, doppioni (percorso+dimensione+data, poi sha256),
  riepilogo, falliti in JSON.
- Autoload `ImportService` (src/app/): `enqueue_paths(paths)`, `retry_failed()`, segnali `batch_started`,
  `job_started`, `job_progress`, `job_finished`, `beatmap_imported`, `skin_imported`, `batch_finished`,
  `deferred_for_gameplay`. Ascolta `files_dropped` della finestra principale; in partita accoda soltanto
  (`Router.is_in_gameplay()`). `show_toasts=false` dove c'è già un'altra lista (schermata Importa).

### Diagnostica
- `CrashLogger` (src/runtime/): errori e stack GDScript in `user://logs/crash_trace.log`.

## Versione 0.7 – contratti nuovi

### Modelli (aggiunte compatibili)
- `PlaySettings.od_override`, `hp_override` (float, -1 = valore della mappa): sostituiscono il valore
  BASE della mappa sulla copia di `ModSystem.apply_to_beatmap` (via `DifficultyResolver.apply_overrides`);
  FACILE/DURO agiscono sopra. OD 0–15 nel 4K, 0–10 nel Tamburo; HP 0–10.
- `PlayResult.od_used`, `od_custom`, `hp_used` (default -1 / false / -1 = punteggio della v0.6).
  Tag "OD 8,5" solo se `od_custom`; l'HP non ha tag e non entra nei filtri.

### Musica dei menu (`src/core/music/`, `src/runtime/music_service.gd`)
- `MusicIntent` (factory `hub()`, `song_select()`, `results()`, `settings()`, `keep(id)`, `silent(id)`):
  ogni schermata lo dichiara con `MusicService.apply_intent(i)`. Niente più acquire/release_exclusive.
- `MusicService.record_started_chart(info, from_ms=-1)` prima di giocare (lo usano i Risultati),
  `take_over(audio_path) -> float` (Song Select), `release_from_clock(info, ms)` (Song Select verso
  un menu, da chiamare PRIMA di fermare l'orologio), `next_track()`, `previous_track()`,
  `rebuild_playlist()`, `mark_playlist_dirty()`, `playing_audio_path()`.
- `MusicLoadState`: audio richiesto e audio sul deck separati, biglietti di generazione.
- `MusicPlaylist`: tutta la libreria, dedup per audio, recenti (`Game.last_played_map()`) in testa.

### Punteggi e classifica
- `ScoreStorage.last_played_map()` / `Game.last_played_map()`: osu_path -> timestamp (s) dell'ultima
  partita salvata.
- `LeaderboardProvider.matches_scope(..., od, want_od, map_od)` (parametri facoltativi) e chiavi
  `"od"`, `"map_od"` del filtro di `fetch_entries`. `DifficultyResolver` in `src/core/gameplay/`.

### Lista brani (`src/ui/logic/`)
- `SongGroup` (SET / PACK / FLAT) e `SongRow`; `SongListLogic.build_from_search(...)` restituisce
  `Array[SongGroup]`; `flatten()` produce le righe. Raggruppamento per `pack_name` (Etterna) o
  cartella (osu); euristica PACK per i set osu con canzoni diverse. `Settings.song_group_mode`
  ("pack" | "flat"); `Settings.song_sort` accetta recent, nps, creator, title, bpm, duration.

### Import dei pack
- `PackLayoutPlanner` (src/core/import/, puro): rilevamento "dal basso" (il pack è il genitore delle
  cartelle-canzone), contenitori generici ignorati, asset del pack nella sua radice, collisioni " (2)".
  `PackImporter.plan_layout` resta l'involucro con la stessa forma del risultato.
