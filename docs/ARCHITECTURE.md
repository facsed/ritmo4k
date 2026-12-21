# Architettura

Le sezioni distinguono lo **stato attuale**, verificato nel codice il 2026-12-21 sul branch `wave3/iterazioni`, dal **piano**: lacune note e direzione proposta, da approvare dal Director.
I percorsi sono relativi a `src/` salvo diversa indicazione. Gli autoload sono definiti in project.godot: Settings, Game, Router, Library, Imports, Sfx e MusicService.

## Percorsi di esecuzione

| Flusso | Componenti da seguire |
|---|---|
| Importazione | Imports (runtime/import_queue.gd) → OszImporter o PackImporter → Library (runtime/beatmap_library.gd) → BeatmapInfo |
| Selezione | ui/logic/song_catalog.gd → SongListLogic.set_key → SongListView e LibraryStrip → ui/screens/song_select.gd. Il percorso completo identifica una difficoltà |
| Home | MainHub → MusicPlayerCard → MusicService. Game.library_request indica apertura esplicita, Game.library_return lo stato da ripristinare |
| Partita | Game.select → gameplay/gameplay_screen.gd → ModSystem, SongClock, TouchInputRouter, ruleset e ScoreProcessor |
| Skin | SkinLoader → SkinBuildPipeline e cache → ManiaPlayfield o TaikoPlayfield. ChartPreviewWidget riusa i campi. TouchLayout alimenta router ed editor |
| Storico | Game.save_result → GuestProfile.stamp → ScoreStorage. Game.best_scores legge l'indice, Game.load_events il singolo replay su richiesta |

Core conserva logica e modelli puri. Runtime adatta I/O, clock e periferiche. UI e gameplay presentano i dati. Per modificare un contratto controllare anche [CONTRATTI.md](CONTRATTI.md).

## Core headless

**Stato attuale**

- Sottocartelle di `core/`: analysis, audio (calibrazione e OffsetConfig), leaderboard, models, parsers, preview, rulesets e skin.
- Tutte le classi estendono RefCounted, tranne SkinConfig, che è una Resource.
- Il core non usa Node, Input, AudioServer, SceneTree, Engine né autoload. SmParser riceve le impostazioni tramite un `Callable` iniettato (`settings_provider`).
- Eccezioni al principio di purezza:
  - accesso ai file in OsuParser.parse_file, SmParser (che legge anche la cartella) e OszImporter;
  - orologio di sistema in GuestProfile, per l'ora automatica;
  - texture in SkinConfig e immagini in SkinImageOps.
- RANDOM (mod Caso) usa RandomNumberGenerator con seed fisso.

**Piano**

- Spostare la lettura dei file dietro un'interfaccia di runtime, così i parser accettano solo testo o byte.
- Passare l'ora a GuestProfile come parametro.
- Non introdurre nuove dipendenze dall'engine nel core.

## Clock e input

**Stato attuale**

- SongClock (runtime/song_clock.gd, Node con `process_priority` −100) campiona l'audio a ogni frame, a partire da 40 ms dopo l'avvio:
  - `audio_ms = (posizione + (since_last_mix − latenza) × rate) × 1000`;
  - la latenza è quella di output, più quella della FFT del pitch shift quando è attivo «Mantieni l'intonazione».
- ClockSmoother (runtime/clock_smoother.gd) è un filtro alfa-beta:
  - costante di fase 1200 ms, errore limitato a ±8 ms × rate (±40 ms in acquisizione), frequenza entro ±2000 ppm;
  - risincronizzazione dopo tre campioni oltre 100 ms;
  - uscita monotona.
- Formule del tempo:
  - `tempo_giudizio = tempo_filtrato − offset_dispositivo × rate − offset_mappa − offset_mp3`;
  - `tempo_visivo = tempo_giudizio − offset_visivo × rate`;
  - offset del dispositivo e offset visivo sono ms reali, offset della mappa e mp3 sono ms di mappa.
- Il rate va da 0,5 a 2,0 in ModSystem; SongClock accetta da 0,05 a 4,0.
- Pausa, seek e lead-in:
  - in pausa il filtro viene congelato;
  - il seek azzera il filtro;
  - il lead-in è di almeno 1500 ms × rate;
  - dopo la fine dello stream il clock prosegue sul tempo di sistema.
- TouchInputRouter (runtime/touch_input_router.gd) gestisce tocco, tasti e mouse come dito in `_unhandled_input`:
  - il tempo dell'evento è `_clock.time_ms()` nel momento della gestione;
  - `use_accumulated_input = false` e `agile_event_flushing` riducono il ritardo di consegna;
  - i segnali `lane_pressed` e `lane_released` arrivano a GameplayScreen, che chiama il ruleset;
  - `ruleset.update(t)` gira dopo gli input del frame.
- Gli scarti in HitEvent sono divisi per il rate.

**Piano**

- Godot non fornisce il timestamp hardware dell'evento. La latenza tra evento e gestione è compensata solo dal profilo del dispositivo: va misurata separatamente (QA-02).
- MusicService.get_playback_time_ms non compensa né latenza né rate. Oggi serve solo ai menu.

## Rulesets e punteggio

**Stato attuale**

- Le finestre sono semilarghezze in ms di mappa, con confronto inclusivo:
  - **4K**: scalate per il rate, quindi costanti in tempo reale;
  - **Tamburo**: non scalate, quindi si restringono in tempo reale a rate alto. **Decisione aperta**: comportamento voluto o da allineare al 4K.
- Note-lock 4K: l'input va alla nota pendente più vecchia della colonna, ma una nota smette di accettare input quando inizia la successiva. Colpire una nota manda in MISS le precedenti.
- Note lunghe:
  - in modalità Moderna testa e coda hanno giudizi separati, con finestra della coda × 1,5;
  - in modalità Classica il giudizio è unico, combinato dagli errori di testa e coda;
  - il re-grab è consentito finché la coda è giudicabile.
- I dettagli numerici sono raccolti in [GDD.md](GDD.md).
- Tamburo:
  - i colpi in coda vengono ordinati per tempo in `update()`;
  - le note grandi richiedono un secondo colpo entro 30 ms;
  - la girandola richiede colori alternati.

## Timeline e renderer

**Stato attuale**

- ScrollMapper (gameplay/scroll_mapper.gd):
  - 4K: integra lo SV a tratti; un punto rosso riporta lo SV a 1; Velocità costante ignora lo SV;
  - Tamburo: velocità per oggetto calcolata in anticipo.
- ManiaPlayfield calcola in anticipo le posizioni di teste, code e stanghette. A ogni frame:
  - la posizione è `p(t) = position_at(tempo_visivo)`;
  - la y dipende solo dal tempo;
  - le note visibili si trovano per ricerca binaria.
- Il delta dei frame serve solo agli effetti: particelle, rampa del kiai e classifica.
- Unico accumulo in virgola mobile: le stanghette sommano `t += passo` all'interno di ogni sezione rossa.
- Il disegno avviene in `_draw` su quattro livelli. Le forme procedurali passano da un batch SDF (MultiMesh, una draw call). Le particelle usano un pool fisso. `warm_up()` precompila gli shader.
- ChartPreviewWidget istanzia gli stessi campi in `preview_mode`, con PreviewAutoplayController deterministico.
- Pipeline delle skin: `.osk` → SkinSpec → SkinResolver → decodifica parallela (taglio Percy delle LN) → AtlasPacker → pagine in cache in `user://skin_cache`. Il caricamento sulla GPU avviene sul thread principale.

**Piano**

- BeatmapData.red_point_at, bpm_at e sv_at scorrono tutti i punti di timing a ogni chiamata. Va bene per le chiamate occasionali, non va usato per frame.

## UI

**Stato attuale**

- Schermate (app/router.gd): hub, selezione, partita, risultati, impostazioni, calibrazione e importazione. Ogni scena contiene un solo nodo radice e i figli sono creati da codice.
- Tema procedurale in ui/theme/ui_theme.gd e palette in ui/theme/palette.gd, con due set di colori: il primo per il gioco, il secondo «Resonance» per i menu.
- Area touch minima 48 px.
- Home Void: illustrazione con shader in ui/widgets/void_*.gdshader e assets/resonance/.
- Le copertine sostitutive provengono dall'atlante Resonance tramite ui/logic/cover_placeholder.gd, condiviso da libreria e partita.

## Replay e storico

**Stato attuale**

- ScoreStorage (runtime/score_storage.gd) salva:
  - un indice JSON Lines;
  - un file `replays/<id>.r4k` per tentativo, compresso Zstd e scritto in modo atomico;
  - eventi di 19 byte: indice dell'oggetto, giudizio, scarto, tempo, corsia e flag; MD5 di controllo.
- Questi file **non sono replay di input**: contengono i giudizi, non le pressioni. Non permettono di risimulare la partita.

**Piano: fixture di replay deterministiche**

- Ruolo: le fixture `tests/fixtures/**/*.replay.json` diventano il riferimento di regressione del giudizio. Sono protette dall'hook PreToolUse.
- Proprietà: crearle o aggiornarle richiede l'autorizzazione del Director.
- Contenuto proposto per ogni fixture (unità esplicite):

| Campo | Contenuto |
|---|---|
| `id`, `descrizione` | ID stabile (es. `RP-4K-LN-001`) e scopo in italiano |
| `chart` | percorso `res://` della mappa sintetica oppure testo `.osu` incluso |
| `ruleset` | `mania` o `taiko`, `scoring_mode`, OD, HP |
| `seed` | seed di RandomNumberGenerator per Caso |
| `rate`, `mods` | rate effettivo e ID delle mod |
| `offset_ms` | offset di giudizio già applicato (ms di mappa) |
| `cadenza_hz` | frequenze di `update()` da provare, es. `[30, 60, 144]` |
| `input` | eventi `[t_ms_mappa, corsia, premuto]` ordinati |
| `atteso` | giudizi per oggetto, scarti in ms reali con tolleranza, combo massima, accuratezza, punteggio, HP finale, esito |

- Casi minimi:
  - finestre ai bordi esatti;
  - note-lock con due note ravvicinate;
  - LN con rilascio anticipato, re-grab e tenuta oltre la coda;
  - cambi di BPM e SV con posizioni attese;
  - rate 0,75 e 1,5;
  - Tamburo con nota grande e girandola.
- Il runner userà tests/unit/core/core_helpers.gd (`start`, `run_frames`), che già alimenta i ruleset con input temporizzati. test_giudizi_indipendenti_dalla_cadenza fa da modello.
