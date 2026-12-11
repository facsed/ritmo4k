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
  Skin: `user://skins/<nome>/`. Cache libreria: `user://library_cache.json`. Punteggi: `user://scores.json`.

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
