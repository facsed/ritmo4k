# Resonance · piano di redesign Ritmo4K

Ricerca statica del 13 dicembre 2026 sul checkout [facsed/ritmo4k](https://github.com/facsed/ritmo4k), main locale `5961d38`. Due commit oltre il riferimento locale origin/main, delta limitato a docs/PROMPT_DEEP_RESEARCH_V06.md. Nessun AGENTS.md trovato nel repository. Nessuna esecuzione del gioco o misura su dispositivo. A descrive il codice, B separa comportamento e destinazione, C–H sono proposte da validare. Ordine di precedenza vincolante per il piano: integrità di gameplay e dati, prestazioni mobile, usabilità, fedeltà ai mockup, decorazione.

## A · Audit

Percorsi relativi alla radice. Nelle tabelle S indica `src/ui/screens/`, W `src/ui/widgets/`, L `src/ui/logic/`, R `src/runtime/`, G `src/gameplay/`. Nomi di script senza estensione sottintendono .gd.

- `project.godot` e `gioca.bat` indicano Godot 4.8 stable, GDScript, renderer Mobile, import ETC2/ASTC abilitato. `export_presets.cfg` contiene Android e Windows Desktop. Base 1280×720, canvas_items/expand, orientamento 6, VSync 1, agile_event_flushing attivo, emulazione touch da mouse disattivata a livello progetto. Audio configurato 48 kHz, latenza richiesta 15 ms. Frequenza, driver, compressione effettiva e latenza fisica vanno rilevati sul dispositivo.
- Avvio in S/main_hub.tscn. I sette percorsi di `src/app/router.gd` usano goto_root, goto e back con gestione della notifica di ritorno. Scene Control sottili come S/song_select.tscn delegano la composizione a _build. W/ui_screen crea safe e body. W/ui, ui_safe_area, ui_drawer, ui_confirm, ui_toast, ui_choice_chips e ui_labeled_slider sono punti di riuso. `src/ui/theme/ui_theme.gd` genera il Theme con get_theme, palette.gd definisce colori oggi scuri e neutri. game_typography.gd separa cifre e giudizi MSDF dal testo menu.
- Autoload in ordine: Settings (`src/app/user_settings.gd`, user://settings.cfg), Game (`src/app/game_state.gd`, selezione, PlaySettings, skin, risultato, scores), Router, Library (R/beatmap_library), Sfx (R/audio_pool_manager), MusicService (R/music_service). R/score_storage gestisce scores_index.json, replays/*.r4k e migrazione di scores.json con backup. Conservare percorsi, chiavi, versioni e criteri di salvataggio.
- Library verifica res://songs e user://songs, riusa user://library_cache.bin v4 e legge il precedente JSON. scan_async → scan_folders → BeatmapInfo, invalidazione per percorso, mtime e dimensione. `src/core/parsers/{osu_parser,sm_parser,sm_timing,sm_offset}.gd` e `src/core/analysis/chart_density_calculator.gd` producono dati e densità (160 intervalli predefiniti). _prefer_ssc e _infos_for_sm_file gestiscono coesistenza e chart multiple. SmParser.make_chart_path conserva il suffisso virtuale #n. R/audio_loader supporta risorse importate e MP3, OGG, WAV esterni.
- S/song_select concentra filtri, record, caricamento, trasporto e avvio. _refresh_list → Library.search_all → L/song_list_logic.build_from_search → W/song_list_view.set_groups. group_by_set usa folder_path con fallback osu_path, poi NPS/versione. _request_load usa WorkerThreadPool, token e deduplica. _apply_loaded mantiene il brano fra difficoltà con audio comune e usa MusicService.take_over. _on_play chiama Game.select, Settings.make_play_settings, applica mod/rate/loop, riusa solo la BeatmapData corrispondente e ferma il clock. _exit_tree gestisce la restituzione della musica.
- G/gameplay_screen acquisisce esclusività musicale, applica G/frame_rate_policy (effective_max_fps restituisce 0 su mobile), legge R/song_clock.time_ms e separa visual_time_at dal giudizio. R/touch_input_router, finger_lane_tracker e immediate_input_mode, callback _on_lane_pressed/released, `src/core/rulesets/` e processori punteggio/vita restano fuori dal redesign. G/mania_playfield e taiko_playfield, scroll_mapper, sdf_batch, shaders/sdf_shapes.gdshader, particle_pool e globali beat_pulse/kiai_amount sono la pipeline da proteggere. Skin esterne tramite R/skin_loader, R/skin/skin_build_pipeline, skin_cache, skin_texture_binder e specifiche `src/core/skin/`. Nessun nuovo plugin richiesto.

**Rischi dedotti, ancora da misurare.** W/song_list_view disegna righe visibili ma ricostruire gruppi e ordinamenti a ogni lettera può costare sul thread principale. W/music_player_card._load_cover decodifica prima di ridurre a 256 px. _fill_stats libera e ricrea controlli. Library.load_full e le due LruCache della selezione hanno ciascuna limite 15 per numero di elementi, con costi variabili. _best_cache è un Dictionary. _process interroga lavori, seek e preview. Misurare separatamente ricerca, decode, upload, parsing, ridisegno e uscita con lavori pendenti prima di scegliere interventi profondi.

## B · Matrice di parità

| Oggi e riferimento | Destinazione e invarianti |
|---|---|
| S/main_hub._build, _build_continue, _on_player_open, W/music_player_card | Home del mockup 4. Marchio Ritmo4K in alto a sinistra, Gioca, Importa, Skin e layout, ingranaggio con accesso esplicito a calibrazione. Stato scansione e libreria vuota con importazione. Fascia inferiore con copertina, titolo apribile, avanzamento, tempi, precedente, pausa/ripresa e successivo da cronologia. Conservare continuità, focus, musica disattivabile e uscita. |
| S/song_select._select_initial, _input, _fill_best, L/song_list_logic | Libreria mockup 3. Indietro, 4K, Tamburo, accesso a Tutte, ricerca tollerante, ordini titolo/BPM/durata/NPS, preferenze salvate. Mantieni selezione, tre migliori locali, frecce su/giù, Invio e Spazio rispettando focus testo e modali. |
| W/song_list_view, BeatmapInfo.pack_name, version, warning | Aggiungere due caroselli indipendenti, griglia pack, lista raggruppata e selettore difficoltà. Mostrare avvisi e percorso per distinguere omonimi. Stato senza risultati con azzera filtri, scansione con progresso e ripristino per identità. |
| S/song_select._fill_info, _fill_stats, W/chart_density_graph | Normale con copertina, titolo, artista, versione selezionabile, BPM dominante e intervallo se variabile, durata, NPS medio e densità. Record in dettaglio apribile. Il pulsante Anteprima chart apre la vista espansa. |
| W/chart_preview_widget.set_mode/set_beatmap/set_time, `src/core/preview/preview_autoplay_controller.gd` | Espansa mockup 1. Sostituire entrambi i caroselli con campo 4K a sinistra, frecce e LN secondo skin, oppure campo Tamburo orizzontale più largo. A destra titolo, artista, difficoltà, mapper, BPM, tempo, OD, HP, NPS medio/picco, oggetti e LN solo 4K. Per SM indicare valori convenzionali del parser. Grafico con cursore, tooltip tempo/BPM/densità, livelli, speciali e kiai. Pausa al tap, Chiudi ripristina posizione e focus senza riavvio audio. |
| S/song_select._open_mods, _active_mods_for_mode, _effective_rate, _visual_mods, _on_skin, _on_play | Barra sempre presente in entrambe le viste. Mod apre drawer con conflitti, reset, acronimi e moltiplicatore. Rate −/valore/+ rispetta ModSystem e pitch. Skin apre TAB_SKIN. Pratica abilita A–B. Gioca usa il percorso esistente. Conservare Easy, No Fail, Half Time, Hard, Sudden Death, Perfect Only, Double Time, Nightcore, Daycore, Hidden, Fade In, Flashlight, Mirror, Random con seed, Hold Off, Invert, Constant Speed, Autoplay. Mantenere restrizioni per modalità e sottoinsieme visualizzato in preview. |
| S/settings_screen._build_game, _build_offset | Mockup 2, indice laterale e pannello scorrevole. Scroll 4K e Tamburo, scoring classico/moderno, pitch, hitsound e volume, SFX UI, musica e volume, menu/focus, classifica temporale/finale/nascosta e confronto, dim, HUD, errori, effetti Tamburo, pratica ridotta, mouse debug, VSync PC, FPS, prestazioni. Offset audio per profilo, visivo per Hz, mappa, MP3, dispositivo, buffer al riavvio e diagnostica. Conservare anche chiavi senza controllo visibile, incluse mines_enabled e sm_offset_compensation_ms. |
| S/calibration_wizard, L/calibration_flow, W/calibration_dispersion e calibration_error_bar | Avvia da Offset. Profilo altoparlanti/cuffie/Bluetooth/personalizzato, scelta modalità, ascolto e tap, allineamento visivo, verifica sul campo reale, correzione fine, ripeti, salva o conferma abbandono. Rilasciare audio e input anche su Back. |
| S/settings_screen._build_touch/_build_keys/_build_skin, W/touch_layout_editor, R/touch_layout | Anteprima interattiva e commit come oggi. 4K landscape/portrait in partita, altezza hitbox, larghezza, margine e spostamento. Tamburo KDDK/DDKK/KKDD/DRUM, fascia, raggi, bordo esteso e proporzioni. Rebinding PC, skin procedurale/importate, accesso .osk e taglio visivo coda LN senza cambiare judgment. |
| S/import_screen._build_pc/_build_mobile_help/_next_in_queue, R/pack_importer, OszImporter, L/import_progress | PC con dialogo e drop, cartelle e archivi .zip StepMania .sm/.ssc dance-single, .osz per .osu 4K/Tamburo, .osk per skin. Mobile con istruzioni Download se accessibile e user://import. Conservare differenze di piattaforma, coda, progressi, log errori, Importa tutti, nuova scansione e blocco uscita durante operazioni ove previsto. |
| G/game_hud, combo_text, mania_health_bar, hit_error_bar, live_leaderboard_widget, touch_overlay | Conservare campi, sfondo, vita, giudizi, combo, punteggio, accuratezza, classifica locale, effetti, diagnostica e multitouch. Ritoccare solo cromia e gerarchia periferica dopo confronto golden. |
| G/pause_menu, practice_panel, gameplay_screen | Pausa e fallimento con visibilità condizionale, ripresa con conto alla rovescia, riprova, offset mappa ±5 ms, velocità ±1, esci. Pannello pratica riducibile, trasporto, estremi A/B e rate invariati. |
| S/results_screen._build_left/_build_right/_on_apply_offset/_on_retry, W/judgement_bars e offset_scatter_plot | Grado anche argento, titolo e modalità, score, accuratezza, combo, mod/rate, fallimento/pratica/autoplay, distribuzione giudizi, dispersione temporale e finestre, applicazione scarto medio all’offset mappa con protezioni esistenti, riprova, ritorno ed esito assente. |

## C · Architettura e interazioni proposte

Mantenere Router e scene attuali. Albero logico di destinazione, nomi tra parentesi quadre proposti per nuovi elementi locali, senza nuove route o autoload obbligatorie.

~~~text
main_hub → UiSafeArea → menu + MusicPlayerCard
  ├─ import_screen
  ├─ settings_screen → indice + contenuto → calibration_wizard
  └─ song_select → UiSafeArea
       ├─ [Intestazione]
       ├─ [Corpo] normale oppure espanso
       │   ├─ [SelettorePack] + [CaroselloChart] oppure ChartPreviewWidget
       │   └─ [Dettaglio] + ChartDensityGraph condiviso
       ├─ [BarraAzioni]
       └─ UiDrawer → griglia / SongListView / difficoltà / record / mod
          Gioca → gameplay_screen → HUD + touch + pausa + pratica → results_screen
~~~

1. **Stato locale.** Estrarre da song_select una logica pura in L e mantenere il coordinamento in S. Unico snapshot con revisione libreria, modalità, query, ordine, pack, osu_path, espansione, focus, rate, mod e loop. I widget emettono intenzioni, il coordinatore pubblica una sola selezione confermata. Conservare un piccolo stato di ritorno in Game se necessario, senza serializzare nodi o cambiare settings.cfg. Back chiude prima drawer, poi anteprima, poi torna tramite Router. Ripristinare selezione anche da Skin e Risultati. Nessun focus nascosto.
2. **Identità.** Proposta per pack con nome: radice e cartella del pack risolta dal percorso reale, etichetta pack_name. Se non determinabile usare gruppo esplicito “Senza pack” per radice, più “Tutti i pack” globale. Mai dedurre un pack dal titolo. Conservare group_by_set per le difficoltà. Uno scatto chart equivale a un osu_path giocabile, anche con cover identica. Numeratore a base 1 sul risultato corrente, 0/0 se vuoto. Griglia mostra conteggi per pack dopo modalità e ricerca globale. Lista e seek usano lo stesso ordine appiattito dei gruppi. Menu Difficoltà filtra per versione o intervallo NPS, titolo lavanda cambia variante del set. Nessuna conversione arbitraria in stelle.
3. **Gesti.** Tracciare dito proprietario e asse dopo 8 unità logiche. Drag orizzontale confinato alla striscia di origine, inerzia con decadimento dipendente dal tempo, snap al centro in 120–180 ms, arresto ai bordi e interruzione immediata con nuovo tocco. Tap vicino, frecce e rotella sul controllo focalizzato. Pack confermato ripristina ultima chart valida o prima disponibile. Slider sotto artwork mappa frazione su indice arrotondato fra 0 e N−1, disabilitato con N<2. Durante il drag solo etichetta e miniature disponibili. La barra dei tempi resta distinta.
4. **Trasporto.** Conservare SongClock e Settings.apply_offsets_to, _apply_clock_settings e passaggio esclusivo MusicService. In normale aggiornare solo audio e cursore, inizializzare il playfield all’espansione. Al rientro sincronizzare set_time dal clock corrente, gestendo seek e salti con la logica della preview. Mai integrare delta per la posizione musicale. Durate mostrate via DensityGraphMath.real_time, BPM/NPS scalati una volta con rate effettivo, asse e loop in ms brano. Tap/drag per seek con flush finale, in pratica drag per intervallo minimo 1000 ms, fallback primo oggetto–fine. Reset di intervalli incompatibili al cambio mappa. Densità assente “—”, audio mancante con avviso e preview muta, skin mancante con fallback procedurale. Gioca resta disponibile se manca solo la cover.

## D · Sistema visivo e responsive

Riferimenti in ordine degli allegati. #4 guida composizione Home, #3 la libreria, #1 la preview e #2 le impostazioni. Interfaccia nativa Control, Container, testo e disegno dinamici. Nessuno screenshot o testo incorporato negli sfondi. Estendere Palette e UiTheme.get_theme con variazioni dedicate ai menu, mantenendo i valori condivisi col gioco fino ai test. Un solo Theme condiviso, StyleBox riusabili e stati espliciti anche per i controlli disegnati.

| Token proposti | Specifica a 1280×720 |
|---|---|
| Oceano / notte / velo | #101D46 / #090F2B / #081332 al 62–88% secondo contrasto. Orizzonte basso, nuvole ai bordi e riflessi verticali. Luna e monoliti a destra solo in Home. |
| Inchiostro / secondario / attivo / CTA | #F8F6FF / #C6C9E9 / #E6B9FA / #FFF3DE con testo #101C40. Filetti avorio al 45%, focus pieno 3 px. Conservare codifica Don/Kat e giudizi anche tramite forma/testo. |
| Tipi | Serif di contrasto per marchio 80, titolo 56, difficoltà 40, sezione 30 e Gioca 32. Rubik 24 navigazione, 20 testo, 17 didascalie. Numeri 20–28 tabulari con tnum verificato o Barlow già usato. Fallback per Unicode, test CJK, accenti e cifre a larghezza stabile. |
| Geometria | Scala 4/8/12/16/24/32/48, margini interni 24–32, icone lineari 24/32 con tratto 2, bordi 1–2, raggio 6. Gioca avorio con angolo superiore destro smussato. Solo artwork centrale incorniciato. Nessuna griglia di card decorative. |
| Stati | Selezione con sottolineatura e peso, hover con velo, pressione immediata, disabilitato con motivo, errore con icona e testo, caricamento con segnaposto stabile. Mirare a contrasto 4,5:1 per testo e 3:1 per icone attive. Focus tastiera visibile e descrizioni per icone. |
| Moto | Cambio pannello 140–180 ms, pressione 70 ms. Animare posizione e opacità solo durante il cambio, evitare doppi playfield. Movimento ridotto con cambio immediato. Nessuna attesa animata prima di Gioca. |

**Spazio utile dopo UiSafeArea.** Sfondo a pieno schermo con ritaglio ancorato, contenuti entro inset, ricalcolo a resize e rotazione. Obiettivo tap ≥56 unità di progetto e verifica fisica ≥48 dp Android, ampliando hitbox senza sovrapposizioni. Verificare su dispositivi ad alta densità, senza equiparare pixel logici e dp.

- 16:9: Home con menu nel 38% sinistro e player alto 88. Libreria con intestazione 64, pack 76, barra bassa 96, resto flessibile. Corpo 56/44 con gap 24, cover centrale quadrata fino a 336 e due tagli laterali. Espansa 30/70, Tamburo 45/55. Grafico alto almeno 96. Settings con indice 26% e righe separate da filetti, offset con righello, rombo, valore firmato e stepper.
- 18:9–21:9: centrare contenuto fino a 1600 unità, estendere mare e spalle del carosello. Evitare allungamento del campo. Tablet 4:3 e 16:10: usare altezza extra per grafico e metadati, conservare barra e intestazione. Sotto 1120 utili ridurre margini a 16, titolo a 40, statistiche su due righe, ricerca a icona. Se insufficiente scorrere solo il dettaglio. Titoli lunghi con ellissi ed espansione accessibile. Tastiera software senza coprire ricerca. Ripristinare landscape al ritorno dal portrait 4K.
- Impostazioni Offset con Avvia in testa, profilo, audio e visivo in primo piano. Seconda sezione per dispositivi, buffer, riepilogo Hz, conteggio e azzeramento offset mappa, diagnostica. In risultati usare due colonne, grado e dati a sinistra, barre e scatter a destra, azioni ancorate. In pausa oscurare il campo senza catturarne una texture.

## E · Inventario da produrre o riusare

| Priorità | Elemento | Sorgente → uso |
|---|---|---|
| P0 | Caratteri UI e numeri | Esistenti assets/fonts/Rubik-Variable.ttf e BarlowCondensed-Bold.ttf con OFL in assets/fonts/licenses. Conservare licenze. Serif candidata Source Serif 4, TTF 400/600 da acquisire con verifica OFL della distribuzione e inclusione avvisi. Fallback Rubik provvisorio. Verificare copertura e diritti prima di aggiungere fallback esterni. |
| P0 | Home e mare interno originali | Due master 3360×1440 con area centrale 2560×1440 protetta, export opaco WebP 2520×1080 o 1680×720 low. Riflessi e orbite già dipinti. Caricare solo il fondale attivo. |
| P0 | Comandi | SVG originali 24 e 32 di griglia, lista, back, cerca, filtri, trasporto, impostazioni, import, livelli, note, mirino, mod, chiudi, +/−. Import a 48/64 px per test nitidezza. CTA, righello, rombo e istogramma disegnati da codice. |
| P0 | Cover | Segnaposto originale 512² WebP. Miniature runtime lato lungo 128 per griglia, 256 vicine, 512 selezione, cache privata. Cover utente solo dai percorsi della libreria, nessuna redistribuzione. |
| P1 | Finitura | Marchio come testo serif con eventuale fregio SVG originale 480×96. Skin e atlas esistenti invariati. Nessun asset decorativo obbligatorio per il gameplay. |

P0 indica necessità per la resa finale. Per ogni nuovo file registrare provenienza, autore, diritti e varianti. Le immagini allegate guidano l’art direction, senza presumere diritti sui singoli artwork.

## F · Prestazioni e verifiche

**Percorso per 10.000+ chart.** Procedere per misure incrementali.

1. Alla revisione Library costruire indici di soli ID per pack, modalità, cartella e ordini stabili. Riutilizzare BeatmapInfo.search_text e la semantica fuzzy corrente. Ricerca ritardata 120 ms, risultati revisionati. Evitare nuove scansioni disco o parsing per filtro. Prima misurare search_all e raggruppamento. Se fuori budget preparare dati immutabili in batch e spostare solo calcolo puro verificato su worker, mai leggere stato autoload mutabile in parallelo. Confrontare risultati con il percorso precedente anche per accenti e refusi.
2. Pool di 5 posizioni per ciascun carosello, griglia limitata alle righe visibili più una sopra e sotto. Riutilizzare disegno e ricerca riga di W/song_list_view. Riciclare celle di statistiche e record, azzerare focus e richieste delle celle riassociate. Cache dei migliori limitata a 64 chart, invalidata dopo salvataggio. Nessun nodo o texture per voce fuori viewport.
3. Priorità alla selezione confermata. Conservare come valori iniziali LOAD_DELAY_USEC 90.000 e SEEK_DEBOUNCE_USEC 40.000. Una richiesta corrente e una successiva sostituibile per tipo, chiavi distinte chart/audio/cover, token più revisione e proprietario. Eliminare richieste in coda obsolete, scartare risultati tardivi senza interrompere forzatamente i task. Drenare e raccogliere i task anche a uscita scena con proprietario di durata adeguata. Nessuna attesa bloccante in input. Sospendere prefetch e upload prima di entrare in partita.
4. Miniature in user:// con chiave percorso, mtime, dimensione e variante, limite disco iniziale 128 MiB, eliminabili senza toccare sorgenti. Un decode alla volta con controllo preventivo dimensioni quando possibile, fallback per file enormi o corrotti. Worker solo con buffer privati e operazioni validate su 4.8. Creazione texture e binding sul main thread, massimo un upload per frame entro budget. Condividere con player Home. LRU per byte e quantità, escludere duplicati per audio comune, trattenere risorse attive, espellere prima vicini e negativi scaduti. Per stream di costo ignoto evitare cache aggiuntiva e misurare memoria nativa.
5. Ridisegnare barre densità solo a cambio dati/geometria, cursore su Control separato. Conservare scrub_started, scrubbed, scrub_ended e range_selected. Aggiornare testi solo quando cambia il valore, player Home già a 15 Hz. Disattivare processing fuori vista ed effetti a riposo, mantenere clock, input e campo visibile alla cadenza necessaria. Riutilizzare materiali e texture, raggruppare icone solo se il profiler giustifica un atlas. Un fondale opaco e un velo locale, niente blur, lettura schermo, glow continuo o nuovi SubViewport in produzione.
6. Confrontare import VRAM compresso ETC2/ASTC su export Mobile con variante non compressa per banding e costo. Verificare formato realmente scelto, mipmap solo se utili. WebP su disco non stima la VRAM. Nessuna dipendenza da funzioni Forward+. Low-end con mare statico 720p, cover centrale 256, niente prefetch laterale né transizioni sovrapposte. Prima ridurre effetti menu, mai cambiare SongClock, precisione input o FrameRatePolicy per raggiungere il budget.

**Obiettivi iniziali, nessun benchmark eseguito.** CPU e GPU sono tempi distinti, da confrontare separatamente. Frame CPU di lavoro esclusa attesa VSync. Budget UI incluso nella CPU.

| Misura in navigazione attiva | 60 Hz base | 120 Hz su dispositivo idoneo |
|---|---:|---:|
| Periodo nominale | 16,67 ms | 8,33 ms |
| CPU totale p95 / quota UI p95 | 11 / 3 ms | 5,5 / 1,5 ms |
| GPU p95 | 13 ms | 6,5 ms |
| Frame presentati oltre 1,5 periodi | <1% | <1% |
| Risultato filtro p95 dopo debounce / feedback tap p95 | ≤100 / 50 ms | ≤100 / 25 ms |

RAM incrementale menu rispetto alla stessa libreria già caricata nella baseline: obiettivo ≤64 MiB a regime, ≤96 MiB transitori. Indici ≤12 MiB, cache inattive mappe/audio ≤24 MiB complessivi, pixel miniature residenti ≤16 MiB, ≤8 low. GPU texture menu ≤32 MiB inclusi fondali. Un’immagine RGBA8 512² senza mip costa 1 MiB per copia. Contare anche copie CPU e memoria condivisa, senza sommare due volte PSS e GPU. Registrare totale di processo, picchi skin e densità della cache preesistente separatamente. Verificare plateau dopo 20 cicli. Se la baseline supera già i limiti di dispositivo, isolare quel costo prima di estendere la UI.

**Protocollo ripetibile**

- Baseline prima del refactoring e candidata sullo stesso Android economico 60 Hz, Android 120 Hz e PC Windows. Annotare modello, RAM, OS, build, renderer/driver, Hz effettivi, risoluzione, buffer, profilo audio, temperatura e batteria. Release per tempi, profiling separato per attribuzione. Cinque ripetizioni alternate con condizioni termiche simili, 30 s riscaldamento e prova sostenuta 15 min. Separare avvio freddo, caldo e scansione incrementale.
- Corpus riproducibile con manifest e hash, 0, 1, 10.000 e 20.000 chart, pack sbilanciati, SM multi-chart, Unicode, LN, SV, Tamburo, cover grandi/mancanti e skin animate. Cronometrare primo input utile, scansione, import, query con refusi, 30 s di fling, 50 cambi rapidi, cambio difficoltà su audio comune, seek, loop, back durante load, focus perso, partita densa, pausa, retry e risultati.
- Raccogliere p50/p95/p99 e massimo di frame, CPU/GPU, attesa job, upload, prima anteprima udibile, memoria, nodi, allocazioni e draw call. Usare `src/ui/perf_overlay.gd`, R/clock_diagnostics, profiler Godot, traccia Android Perfetto e contatori GPU se disponibili. Segnare N/D dove mancano contatori. Confrontare overdraw e screenshot separatamente dalle sessioni cronometrate.
- Stessa sequenza di press/release con timestamp e seed su entrambe le versioni. Richiedere identità di judgment, code LN, score, combo, vita, record e timeline dove applicabile. Con attuatore o riferimento fisico e registrazione esterna sincronizzata misurare almeno 100 tocchi per profilo, contatto→feedback e scarto audio/video. Registrare risoluzione strumentale, jitter e dropout. Il test simulato non prova la latenza reale. Bloccare il rilascio per input persi, nuovi dropout, deriva, peggioramento ripetibile di p95/p99 o frame pacing oltre l’incertezza misurata. Se la precisione è insufficiente, esito inconclusivo.

## G · Roadmap e criteri di uscita

Comandi esistenti dalla radice con Godot 4.8 disponibile come godot, da usare nelle fasi future su profilo di test isolato.

~~~text
godot --headless --path . --script res://tests/run_tests.gd
godot --headless --path . res://tests/smoke/smoke_test.tscn
~~~

Lo smoke copre anche 1280×720 e 1024×768. Aggiungere casi 1680×720, tablet 16:10, inset asimmetrici, font lunghi e ritorno dal portrait. Ogni fase dipende dalla precedente, inizia con verifica delle modifiche locali e finisce con diff circoscritto, unitari e smoke senza nuove regressioni. Un commit separabile per fase se si usa Git per la consegna. Per rollback ripristinare il solo strato UI coinvolto, mai cancellare dati utente.

| Fase | File e obiettivo | Rischio, test e accettazione |
|---|---|---|
| 0 | tests/unit, tests/smoke, perf_overlay e clock_diagnostics come strumenti di osservazione. Baseline A/B/F. | Differenze pregresse confuse con regressioni. Registrare test, screenshot, prestazioni e copie di prova di impostazioni, cache legacy, score e replay. Nessuna modifica runtime. |
| 1 | src/ui/theme, W/ui, ui_screen, ui_safe_area, hub_backdrop, S/main_hub, W/music_player_card, assets/fonts. Applicare D–E. | Propagazione del Theme. Verificare Home, cronologia e focus, confrontare HUD invariato, nessun clipping o asset senza licenza. |
| 2 | L/song_list_logic, lru_cache, S/song_select, W/music_player_card, R/beatmap_library solo se necessario. Estrarre stato e pipeline F mantenendo la lista corrente. | Identità SM e concorrenza. Test library_incremental, perf_library e casi nuovi per #n, token, coda e ritorno. Stessi risultati e nessun caricamento tardivo applicato. |
| 3 | S/song_select, W/song_list_view, ui_drawer e nuovi controlli locali C. Montare vista normale, selettori e barra. | Gesti e contatori. Test con 0/1/10k, drag interrotto, tastiera, ricerca e cambio pack. Numero celle limitato, parità mod e percorso Gioca. |
| 4 | S/song_select, W/chart_preview_widget, chart_density_graph, L/density_graph_math. Vista espansa e pratica. | Desync e doppio audio. Test density, preview_autoplay, song_clock_offsets, ruleset_seek e ritorno da Skin. Nessun riavvio indesiderato, entrambi i campi e loop corretti. |
| 5 | S/settings_screen, calibration_wizard, import_screen, W/touch_layout_editor, ui_labeled_slider. | Perdita dati o tocchi. Test calibration_flow, wizard_input, touch, sm_pack_import, skin_pipeline, import_progress. Riapertura con valori identici, errori recuperabili e profili indipendenti. |
| 6 | G/pause_menu, practice_panel, game_hud, S/results_screen, W/judgement_bars e offset_scatter_plot. | Interferenza con input e score. Test golden, scoring, leaderboard, results_offset, score_storage e flusso reale 4K/Tamburo. Stessa geometria attiva, salvataggi e risultati. |
| 7 | tests/unit, tests/smoke e soli componenti con costo dimostrato. Qualifica F. | Throttling e memoria. Pubblicare confronto prima/dopo, anomalie e decisione per dispositivo. Nessun via libera senza prove di timing e dati. |

**Decisioni aperte.** Nessun blocco per la ricerca. Prima della fase 3 convalidare raggruppamento dei pack senza metadati e conteggio per variante con esempi reali. Default in C. Per completare la resa finale servono artwork originali e licenze verificate. Per certificare 60/120 Hz occorrono dispositivi rappresentativi e strumentazione. Le soglie F restano obiettivi fino alla baseline. Nessuna migrazione di schema prevista.

## H · Prompt indipendenti per Codex

Eseguire uno alla volta in sessioni successive. Ogni prompt richiama le condizioni comuni di G, inclusi test, limiti di intervento e criteri di uscita.

**0 — Baseline**  
Leggi docs/RESONANCE_PLAN.md, applica solo G0 con A, B e F. Identifica revisione e profilo isolato, raccogli baseline e casi mancanti senza cambiare runtime. Riporta comandi, dati osservati e lacune di misura. Fermati prima di G1.

**1 — Fondazioni e Home**  
Leggi docs/RESONANCE_PLAN.md e attua solo G1 secondo B, D, E e condizioni comuni G. Verifica G0, riusa il Theme e mantieni invariato il gameplay. Usa segnaposto dichiarati per materiale non disponibile. Consegna verifiche responsive e diff.

**2 — Dati e caricamenti**  
Leggi docs/RESONANCE_PLAN.md, verifica G1 e realizza solo G2 secondo A, C, F e condizioni comuni G. Mantieni la UI attuale durante l’estrazione. Dimostra parità su ricerca, identità, cache e richieste obsolete con test ripetibili.

**3 — Libreria normale**  
Leggi docs/RESONANCE_PLAN.md, verifica G2 e implementa solo G3 secondo B–D, F e condizioni comuni G. Applica le convenzioni di C salvo decisioni aggiornate. Verifica gesto, focus, limiti del pool e avvio in entrambe le modalità. Mantieni raggiungibile la preview esistente.

**4 — Anteprima e pratica**  
Leggi docs/RESONANCE_PLAN.md, verifica G3 e attua solo G4 secondo B–D, F e condizioni comuni G. Riusare il trasporto esistente è prioritario. Documenta prove di seek, A–B, rate e passaggi fra menu e gioco.

**5 — Configurazione e import**  
Leggi docs/RESONANCE_PLAN.md, verifica G4 e implementa solo G5 seguendo B, D e condizioni comuni G. Confronta impostazioni prima e dopo riavvio su copie di prova. Riporta esiti separati per PC e mobile, inclusi annullamento ed errori.

**6 — Partita e risultati**  
Leggi docs/RESONANCE_PLAN.md, verifica G5 e limita il lavoro a G6 secondo A, B, D, F e condizioni comuni G. Preserva logica, clock, skin e hitbox. Confronta rendering, input e risultati con la baseline e segnala ogni divergenza.

**7 — Qualifica**  
Leggi docs/RESONANCE_PLAN.md, verifica G6 ed esegui solo G7 con protocollo F e condizioni comuni G. Ottimizza esclusivamente costi misurati, ripeti il confronto e presenta verdetto per piattaforma. Se mancano dati fisici, esplicita quali criteri restano senza verifica.
