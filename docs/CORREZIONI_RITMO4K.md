# Correzioni Ritmo4K · verifica Godot 4.8

Ambiente Windows, Godot 4.8 stable, Forward Mobile Vulkan su Radeon RX 7600, profili APPDATA di prova. Nessuna riscrittura delle librerie o dei risultati personali. I percorsi sotto sono relativi a src/ salvo diversa indicazione.

## 1 · Libreria

Il catalogo avanzava per singola difficoltà osu! e per brano Etterna. Ora SongListLogic.set_key, SongCatalog.Layout, SongListView, LibraryStrip e SongSelectScreen condividono una posizione per gruppo, con selezione per percorso. File in ui/logic/{song_list_logic,song_catalog}.gd, ui/widgets/{song_list_view,library_strip}.gd e ui/screens/song_select.gd.

| Origine | Importazione e identità |
|---|---|
| osu! | OszImporter.import_osz estrae in una cartella univoca. OsuParser legge BeatmapSetID. BeatmapLibrary.build_info e la cache conservano beatmap_set_id, folder_path e osu_path. Chiave per modalità, tasti, radice o pack e ID positivo a 32 bit. Per ID locale, mancante o fuori intervallo vale la cartella, oppure il percorso se direttamente nella radice songs. La difficoltà è il file .osu. |
| Etterna | PackImporter e BeatmapLibrary indicizzano .sm e .ssc. source_format o estensione identificano l'origine. pack_name è il testo, la cartella padre identifica il pack. Brano per cartella e audio, ripiego sul file. Il suffisso #n identifica la difficoltà. |

Il filtro conserva la radice come ID, con etichetta osu per le mappe utente senza pack e Brani inclusi per res. La copertina è il primo percorso non vuoto in ordine lessicografico del set completo. Anche la lista virtuale usa la cache limitata del carosello. _sync_browser e _on_item_selected aggiornano varianti e caricamento. _on_play passa a Game.select il percorso selezionato e salva _snapshot. export_presets.cfg include anche .sm e .ssc, prima assenti dal pacchetto.

Prove in tests/unit/ui/test_song_catalog.gd, tests/smoke/etterna_probe.gd e corrections_probe.gd. Set di cinque difficoltà, omonimo, due pack, ordinamento, ricerca per variante e separazione per modalità. In Godot due importazioni dello stesso OSZ hanno dato una posizione e 5 poi 10 file raggiungibili senza movimento della lista. L'importatore crea una copia, non deduplica i file o i relativi score. Un ID positivo falsificato identico nello stesso ambito può ancora riunire mappe diverse. Prova separata su 20.000 chart, 50 spostamenti, annullamento e snap senza errori.

## 2 · LN e anteprima

Bestfast Skin 2.0 - Short LN, colonna sinistra 4K. skin.ini dichiara due volte la coda. ManiaSkinSpec e SkinResolver risolvono l'ultima dichiarazione, poi SkinBuildPipeline, SkinCache e ManiaPlayfield usano questi dati. Nessun fallback necessario per gli elementi indicati. Unità in pixel a 720 di altezza, colonna larga 109,5. Percorsi relativi a mania/arrows/.

| Elemento | File, sorgente e margini sinistra/alto/destra/basso | Destinazione in discesa |
|---|---|---|
| Nota e testa | left@2x.png, 150×150, scala 0,5, regione 138², 6/6/6/6 | 109,5², centro sulla quota della nota, contenuto circa 100,7² |
| Corpo | percy/notel.png, 256×40000, scala 1, atlas 256×2048 senza ritaglio laterale della regione, attacco con tratto trasparente interno | x della colonna, larghezza 109,5, dalla coda meno 56,94 alla testa meno 54,75. Attacco a proporzione nativa e fascia uniforme stirata, senza ripetere la punta |
| Coda | mania-note1h.png, 150×78, scala 1, 0/0/0/0. Sostituisce la precedente indicazione percy/noteT trasparente | 109,5×56,94, ribaltata verticalmente sopra la quota di rilascio |
| Recettore | k_left@2x.png, 150×286, scala 0,5, regione 148×211, 1/2/1/73 | x 421 a 1280, 621 a 1680, y 585,94, 109,5×134,06. Linea a 694,5 |

Il corpo iniziava a metà coda, lasciando uno spazio visibile. gameplay/mania_playfield.gd sovrappone l'attacco alla coda intera per corpi con estremità uniforme e coda separata visibile. La punta incorporata con coda vuota resta distinta. ui/widgets/chart_preview_widget.gd adotta la geometria di gioco, comprese le zone touch quando previste. Prima le colonne in anteprima misuravano 96 o 126 e il recettore restava alto 128,7. Ora la scena virtuale conserva 109,5 e 134,06 prima della scala uniforme. Tamburo conserva l'aspect lock.

**Confronti** in build/Confronti-LN.zip, cartelle before e final, 48 PNG e log. tests/smoke/ln_compare.gd affianca il renderer in modalità gioco a sinistra e anteprima a destra, senza HUD di partita. 1280×720 e 1680×720 simulato. Istanti 980, 1330, 2030, 2740 ms per singole, LN breve, lunga attiva e dopo rilascio. La cattura finale centra anche il riferimento integrato e adatta Tamburo alla fascia di gioco. Cache fredda e calda concordano su elementi, regioni e geometria. A 980 ms PNG Bestfast identici, gli altri fotogrammi con effetti non sono identici byte per byte. Golden Vulkan senza modificare i riferimenti, zero problemi.

## 3 · Trasporto

ui/widgets/music_player_card.gd sostituisce la barra passiva con una zona di 48 px, blocca gli aggiornamenti durante il gesto e annulla al cambio dei metadati. runtime/music_service.gd verifica identità e durata prima di cercare sul deck attivo. Verificati trascinamento mouse in pausa e tocco sintetico in riproduzione.

gameplay/{gameplay_screen,playfield_math}.gd mostrano Salta fuori pratica per intro di almeno 4 s reali con almeno 3,5 s residui. SongClock.seek riceve il tempo obiettivo più l'offset di giudizio. Restano 2,2 s reali, nessuna nota attraversata. Zona esclusa dal router anche per 350 ms dopo il gesto. Prova con LN a 9000 ms e rate 1,5×, lettura al frame successivo circa 5706 ms, zero eventi e combo, pausa e retry riusciti. Test unitari da 0,75× a 2× e intro assente.

## 4 · Storico

ui/screens/{song_select,results_screen}.gd aprono ogni record in sola lettura sopra la lista. Game.best_scores usa l'indice con conteggi e parametri, Game.load_events legge solo il replay richiesto tramite score_id. Niente retry o modifica offset. Replay assente o corrotto lascia visibile il riepilogo. core/rulesets/score_processor.gd registra il target dei Miss, runtime/score_storage.gd lo conserva solo nell'intestazione del replay. ui/widgets/offset_scatter_plot.gd distingue code con cerchi e Miss con linee senza inventare scarti. Nessun giudizio aggiunto per i tick. Per replay vecchi privi di target è segnalato il tempo di emissione disponibile. Senza OD storico le bande sono omesse.

## 5 · Guest

ui/screens/main_hub.gd, app/game_state.gd e core/models/guest_profile.gd gestiscono accesso, immagine ridotta locale, nickname da 1 a 24 caratteri e orologio automatico o manuale con riferimento persistente. core/models/play_result.gd fotografa i dati al salvataggio. I nuovi anonimi omettono nome, data e timestamp anche nell'intestazione. ID progressivo con suffisso casuale. ScoreStorage, core/leaderboard/local_leaderboard_provider.gd e MusicService rispettano l'ordine dei tentativi, mantenendo compatibilità con i vecchi timestamp. Il tempo manuale avanza con i secondi di sistema trascorsi e risente di eventuali correzioni dell'orologio del dispositivo.

## Esiti e limiti

- tests/run_tests.gd prima 401/401, dopo 404/404. Nuovi casi anche in tests/unit/core/test_score_storage.gd e tests/unit/gameplay/test_playfield_geometry.gd. Verificati mezzanotte bisestile, due tentativi nello stesso secondo, cambio nome, ora arretrata, anonimato, ricostruzione e dati replay. Smoke completo zero problemi.
- Due avvii di corrections_probe con profilo isolato hanno verificato avatar, nickname, riapertura di uno score sintetico con Great e Miss, logout e ritorno alla selezione senza duplicati. Mouse e touch iniettati via viewport su PC. Restano da verificare su hardware touch latenza, multitocco e selettore file. Non provate manualmente tutte le combinazioni di cambio brano durante il gesto, file immagine illeggibile e cambio filtro durante reimportazione.
- ZIP Windows estratto e PCK avviato con Godot 4.8 per 100 frame senza errori. Application Control di Windows ha bloccato l'avvio diretto dell'EXE esportato. Nessuna modifica alle protezioni di sistema.
