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
