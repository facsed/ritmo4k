# ASTRA · Piano incrementale per Ritmo4K

Piano originale dopo Resonance G7 e registro delle implementazioni. I blocchi A0–A9 descrivono la situazione iniziale e gli obiettivi. Per lo stato attuale consultare il registro. Percorsi relativi a src/ salvo tests/ e docs/.

## Come procedere con poco contesto

Un turno per fase, in ordine A0–A9. A3–A4 condividono il modello di selezione. A5–A6 condividono lo stato di importazione. A8 può avanzare su Faxxed anche senza Andrea. Prima di ogni fase leggere solo questa sezione, la riga della fase precedente nel registro e il blocco richiesto. Cercare i simboli citati, aprire solo le funzioni coinvolte. Evitare dump, ricostruzioni integrali della UI e ripetizioni dell’audit G7.

**Prompt riutilizzabile** — «Esegui solo A<n> di docs/ASTRA_PLAN.md. Riproduci il caso, aggiungi il test minimo, modifica solo il percorso interessato, verifica i criteri e aggiorna il registro. Riporta in massimo 8 righe modifiche, prove, limiti e prossima fase. Fermati.»

Usare Godot 4.8, APPDATA di prova e copie dei dati. Non riscrivere mappe, skin, record o golden originali. Una modifica reversibile per problema. Se manca un campione registrare il limite e proseguire con le prove indipendenti. Nessuna modifica globale a SongClock, input, scoring o parser per compensare un difetto visivo. I valori proposti sotto sono ipotesi di prodotto, non misure.

## A0 · Riproduzioni e dati di controllo

- Preparare due brani A e B con audio diverso, B con due difficoltà e audio condiviso, un secondo set C nello stesso pack, un omonimo in altro pack, una mappa senza copertina e una con audio assente. Coprire .osu, .sm, .ssc con suffisso #indice, 4K e Tamburo. .osz contiene mappe, .osk contiene skin. Verificare anche la copia esportata, perché il preset Windows usato in G7 richiedeva l’inclusione esplicita di .ssc.
- Raccogliere solo in debug le transizioni con motivo, scena, proprietario audio, ID chart e audio, rate richiesto/effettivo, revisione libreria, ID richiesta e posizione. Registrare nello stesso modo inizio/fine delle fasi import. Nessun log per nota o frame.
- Prima prova obbligatoria di A1 e A2 — giocare A a 1,00×, selezionare B a 1,25×, andare in Skin e tornare. Ripetere durante caricamento, con preview espansa e con importazione da Skin. Annotare il primo punto in cui cambia il valore. Salvare tempi di A6 sullo stesso corpus prima di toccare la coda.

**Uscita** — tabella compatta caso, atteso, osservato, riproducibilità. Usare «non riprodotto» se opportuno.

## A1 · Una selezione affidabile tra Libreria e Skin

In ui/screens/song_select.gd esistono già `_on_skin`, `_restore_skin_view`, `_publish`, `_on_item_selected`. Il ritorno dipende da `preselect_path`, consumato da _publish, e _build parte da `Game.play_settings`. Verificare ordine dei segnali, selezione automatica della lista e ripubblicazione dopo scansione. Non attribuire il bug al rate senza traccia.

1. Distinguere ultima partita, selezione confermata in libreria e candidato sotto il dito. Usare `osu_path` completo come ID chart, `folder_path` per il set e `audio_path` per il trasporto. Nessun indice di lista come identità duratura.
2. Consolidare il ritorno esistente in una sola istantanea di sessione con destinazione e generazione. Conservare pack, set aperti, chart, filtri, ricerca, ordinamento, scroll, focus, rate, mod, pratica, A/B, posizione, pausa e preview. Aggiornare solo la skin. Mantenere lo stato anche nel percorso Skin → Importa → Skin.
3. Applicare dopo la pubblicazione corretta, prima delle selezioni automatiche. Consumare dopo conferma della chart. Ignorare risposte obsolete. Un cambio mtime invalida posizione e loop se incompatibili. Se il file sparisce mostrare avviso e scegliere un set valido senza applicare il loop alla nuova chart. Distinguere l’apertura esplicita dal player Home.

**Uscita** — B resta B a 1,25× in 10 cicli, anche dopo scansione. Gioca usa i valori mostrati. L’ultima partita A e i suoi record non cambiano. Estendere tests/smoke/smoke_test.gd con questo caso specifico.

## A2 · Musica Home e passaggi tra schermate

In runtime/music_service.gd `_on_finished` riavvia lo stesso deck a zero. `rebuild_history` parte da ultima chart e punteggi, `enter_hub` avvia dalla cronologia solo se current è nullo. In gameplay/gameplay_screen.gd il rilascio GAMEPLAY non passa la chart. In Song Select `_exit_tree` ricava la posizione dopo che alcuni percorsi hanno già fermato il clock. Non emerge un filtro esplicito solo osu! nella cronologia. Verificare `_infos_for_sm_file` in runtime/beatmap_library.gd e risoluzione dei percorsi con #.

| Evento | Comportamento proposto |
|---|---|
| Home a freddo | Ultimo audio valido, altrimenti primo della coda. Cronologia e libreria completa selezionabili. |
| Fine naturale in Home | Avanza senza ripetizioni immediate tra audio distinti. Ripeti uno solo se esplicito o se esiste un unico audio valido. Precedente segue la storia reale, Successivo riprende la coda. |
| Home → Libreria | Stesso audio continua dalla posizione corrente. Cambio difficoltà aggiorna metadati senza doppia riproduzione. |
| Libreria → Home | Acquisire posizione prima dello stop. Passare solo una coppia chart/stream confermata. Se B è in caricamento, richiedere B dal suo PreviewTime senza riusare i millisecondi di A. |
| Skin, Impostazioni, Importa | Mantenere il brano del menu di provenienza e la pausa manuale. Un aggiornamento libreria non deve avviare un brano diverso. |
| Calibrazione, gameplay, pausa, retry | Esclusiva audio. Nessun ritorno temporaneo del player tra due scene esclusive. |
| Fine partita → Risultati → Home | Consegnare la chart realmente giocata, anche pratica o autoplay senza record. Ripartire dal PreviewTime valido a 1×, altrimenti zero. In Risultati mantenere il brano giocato. Ritorno alla selezione ripristina il rate di gioco. |
| Abbandono prima della fine | Tornare alla selezione della sessione senza registrare una partita completata. |

Riutilizzare `Owner`, `take_over`, `release_exclusive`, i due deck e la preferenza musica menu. Separare causa di transizione, pausa utente, sospensione per focus, modalità coda e ripetizione. Proposta iniziale di coda mista con recenti per primi e resto della libreria mescolato senza duplicati per percorso audio risolto. Ricostruire solo a revisione cambiata. Saltare file illeggibili al massimo una volta per giro, poi fermare con messaggio. Scartare callback di deck e richieste superate. Mostrare nel player origine e modalità, senza nuovi pannelli.

**Uscita** — coprire 0/1/N audio, sole Etterna, mix con difficoltà condivise, corrotto, Next rapido, fine naturale, focus, pausa manuale e musica disabilitata. Dopo B deve sentirsi B e il titolo deve coincidere. Mai due sorgenti udibili oltre la dissolvenza prevista.

## A3 · Pack → brano → difficoltà

`SongCatalog.Layout` in ui/logic/song_catalog.gd ha gruppi, by_folder e pack_views. ui/widgets/song_list_view.gd disegna header e difficoltà. `_sync_browser` usa solo _view.by_folder per il selettore. Separare navigazione e ordinamento.

- Per Etterna una riga principale per set, chiusa per default anche quando selezionata. Mostrare titolo, artista, numero di difficoltà e indicatore di apertura. Tap sulla freccia apre/chiude, tap sul titolo seleziona l’ultima difficoltà valida o la prima secondo l’ordine attuale. Solo Gioca avvia la partita. Consentire chiusura mantenendo evidenziata la riga padre.
- Proiettare le righe visibili senza mutare il layout condiviso. Mantenere ancoraggio, ricerca binaria delle righe, tastiera e touch. Ordinare i set secondo il criterio attivo e le difficoltà per NPS/versione con spareggio deterministico. Filtrare prima di contare. Verificare cartelle con più file SM/SSC e audio diversi, separare i brani distinti senza fondere omonimi.
- Nel menu difficoltà sopra BPM/grafico, aggiungere «‹ Brani del pack» per Etterna. Elenco virtualizzato con set corrente centrato, precedente/successivo, apertura delle difficoltà e ritorno al livello superiore. Riutilizzare la stessa selezione di lista e carosello. Indietro chiude prima il livello interno. Conservare il percorso rapido osu! e distinguere i set Etterna nei pack misti.
- Per Etterna far avanzare carosello e barra per brano, con contatori separati brano e difficoltà. Conservare il totale chart nel riepilogo. Memoria per pack e set nella sessione A1.

**Uscita** — pack con 100 brani × 8 difficoltà mostra 100 righe iniziali. Espandere B, scegliere B2, passare a C e tornare a B2 da entrambi i percorsi. Nessun salto o cambio audio su semplice espansione. Parità per osu!, filtri e prestazioni su 20k.

## A4 · Scorrimento riconoscibile anche senza artwork

In `_seek_chart` durante il drag cambiano contatore e cursore, senza confermare la chart. Seguire il binding di _art e ui/logic/cover_job.gd.

- Aggiornare subito il candidato con titolo, artista, difficoltà e indice. Usare la miniatura in cache oppure un segnaposto stabile per set con iniziali e colore leggibile. Evitare che la vecchia cover appaia sotto il nuovo titolo.
- Caricare solo l’ultima cover richiesta dopo una breve sosta, con generazione verificata, cache limitata e priorità al centro. Durante il drag sospendere caricamento completo e cambio audio. Rilascio conferma una volta, annullamento ripristina la selezione. Allineare anche tap, tastiera e carosello.
- **Uscita** — 50 spostamenti rapidi e inversioni, immagini assenti, corrotte e lente. Nome leggibile a ogni indice, nessun risultato tardivo sovrascritto, un solo cambio audio finale se necessario.

## A5 · Importazione osservabile tra schermate

ui/screens/import_screen.gd mantiene coda, task OSZ e log nella scena, blocca Back mentre occupata e attende il task in _exit_tree. La scansione di Library può continuare oltre la coda. Distinguere l’uscita dalla schermata dalla chiusura del processo.

- Trasferire la proprietà della coda e dei callback a un coordinatore di applicazione. La UI si iscrive e rilegge subito lo stato corrente. Conservare la scansione in Library. Nessun riferimento del worker a controlli liberati. Tornare alla Home lascia attivo il lavoro e mostra un indicatore riapribile.
- Fasi visibili — attesa, verifica archivio, estrazione, lettura chart, indicizzazione, salvataggio cache, completato/con errori. Mostrare archivio i/N, file corrente, quantità e byte quando disponibili, tempo trascorso, ultimo avanzamento, esiti e tentativi. Con totale ignoto usare indicatore indeterminato. Distinguere attività del timer e progresso reale. Riepilogo finale solo dopo scan_finished.
- Registro circolare proposto di 200 eventi, aggiornamento UI fino a 5 Hz, errori sempre conservati nel riepilogo. Evitare un nodo per file. Annullamento cooperativo ai confini sicuri, conservare import completati, riprovare solo falliti. Dopo riavvio mostrare eventuale interruzione, senza promettere ripresa a metà archivio.

**Uscita** — uscire e rientrare durante OSZ, ZIP Etterna, OSK e scansione. Verificare file corrotto, spazio insufficiente simulato, coda aggiunta, annulla e nuovo tentativo. Nessuna doppia estrazione o percentuale finale prematura.

## A6 · Ridurre i blocchi di importazione misurati

Profilare separatamente enumerazione, decompressione, scrittura, parsing, densità, cache e pubblicazione. Punti reali — runtime/pack_importer.gd `import_async`, core/parsers/osz_importer.gd, runtime/beatmap_library.gd `_scan_worker`, `_finish_scan_from_thread`, UI `_refresh_folder_list` e `_log_line`. Alcuni percorsi usano già worker. Misurare prima di spostarli.

1. Ripetere su copie identiche piccole e grandi, import pulito, duplicato e incrementale. Misurare tempo totale, file/s, attesa massima main thread, frame p95/p99/max, RAM e numero di scansioni.
2. Correggere il costo dominante per iterazione. Candidati — aggregare notifiche, evitare scansioni ripetute, differire lavoro disco pesante in partita, pubblicare in batch con tempo limitato, riusare cache valida. Un estrattore iniziale, aumentare concorrenza solo se migliora anche il frame pacing. Evitare attese sincrone uscendo dal menu.
3. **Uscita** — confronto prima/dopo su stesso hardware e corpus con almeno cinque coppie. Stessi ID e conteggi, cache rileggibile, nessuna perdita di file o record. Riportare i blocchi residui. Usare docs/RESONANCE_G7.md solo come confronto catalogo, non come baseline import.

## A7 · Scroll indipendente da rate e BPM

Prima misurare gli spostamenti in pixel per secondo reale, a geometria e velocità utente fisse. In gameplay/mania_playfield.gd la finestra moltiplica già per rate. In gameplay/gameplay_screen.gd si assegna _mania.rate. In `_update_rate_ui` si aggiornano grafico, lista e clock. Verificare il passaggio al playfield di ui/widgets/chart_preview_widget.gd sia alla creazione sia al cambio live. In gameplay/scroll_mapper.gd `taiko_velocity` usa durata beat e SV. Non applicare due volte la compensazione.

- Obiettivo proposto per entrambe le modalità — velocità di base costante al variare di rate e BPM, conservando variazioni SV esplicite del mapper. Distinguere anche le SV generate dal parser. Non alterare BPM sorgente, tempo musicale, hit windows o precisione. Mostrare BPM originale separato dall’eventuale BPM effettivo. Il rate cambia la distanza temporale fra le note e quindi la spaziatura visiva a velocità costante.
- Condividere il calcolo visivo tra preview, partita e pratica. Se necessario distinguere in Tamburo la velocità costante dal comportamento storico con un’opzione compatibile. Provare 0,75/1/1,25/1,5×, 90/180 BPM, cambi BPM, SV, LN, seek, pausa e cambio live. Misurare nello stesso tratto senza SV con orologio sintetico.
- **Uscita** — scarto di velocità proposto ≤1% a parità di geometria, passaggio sulla linea al tempo previsto e risultati invariati per input equivalenti. Se si vuole eliminare anche la SV artistica, trattarla come scelta distinta.

## A8 · Fedeltà skin 4K

Campioni locali visti — Downloads/faxxed skin.zip e skin installata «faxxed skin 4k&7k». Nel suo Skin.ini compaiono LightingN/L con _blank e null, KeyImage0D e sezioni 4K/7K. Verificare quale definizione prevale. Altri controlli disponibili in Downloads — Bestfast Skin 2.0 - Short LN.osk, Lorak_skin.osk e angela.osk. **Andrea non identificata** nelle cartelle controllate. Angela non è una sostituzione. Serve l’archivio esatto di Andrea per chiudere il suo caso. Usare copie private senza redistribuire gli asset.

- Faxxed — riprodurre tap e LN a riposo, pressione, giudizio e rilascio. Isolare tasto premuto, illuminazione, fallback e overlay touch. Tracciare skin_build_pipeline, skin_texture_binder e `_draw_fx_skinned` in gameplay/mania_playfield.gd. Distinguere asset assente, trasparente e disattivato. Correggere la regola responsabile senza eccezioni per nome skin.
- Andrea — confrontare testa, corpo e coda con riferimento della skin. Verificare scala @2x, ancoraggio, ritaglio, ripetizione o allungamento del corpo, orientamento, offset, tenuta e rilascio anticipato. Controllare `PlayfieldMath.ln_body_span` e il rendering legacy. Fixture sintetiche per ogni difetto riprodotto.
- **Uscita** — catture prima/dopo a istanti fissi in preview e partita, LN corte/lunghe, upscroll/downscroll. Eseguire tests/unit/render/golden_render.gd senza aggiornare automaticamente i riferimenti. Nessun quadrato aggiuntivo se l’effetto è escluso, nessun vuoto o sovrapposizione indebita nelle LN. Stato separato per ciascuna skin.

## A9 · OD e HP prima della partita

- Trasformare i valori di `_fill_stats` nella preview espansa in controlli accessibili con ±, valore numerico e ripristino originale. Proposta 0–10, passo 0,1 per la modifica manuale, senza alterare valori originali fuori intervallo. Rendere espliciti i valori convenzionali Etterna. Modifica valida per chart nella sessione, preservata da Skin e Riprova. Nuova chart parte dai propri valori.
- Aggiungere override opzionali a core/models/play_settings.gd, distinguendo zero da assente. Applicare a una copia di partita prima dei modificatori in core/rulesets/mod_system.gd. Verificare eventuali aggiustamenti OD separati nei ruleset e uso HP nei processori vita. Mostrare base ed effettivo se differiscono. Stessi valori in anteprima, giudizio, vita e bande di ui/screens/results_screen.gd. Mai mutare la beatmap condivisa in cache.
- In core/models/play_result.gd e runtime/score_storage.gd conservare i dati necessari per ricostruire l’esito storico. Mostrare accanto al rate solo il tag OD personalizzato quando diverso dall’originale. Nessun tag HP. Non dedurre OD dei record vecchi dalla selezione odierna. Preservare file e replay esistenti. Proposta da convalidare prima di cambiare il ranking — mantenere tutti i record visibili e confrontare separatamente i migliori per OD personalizzato, senza riclassificare i precedenti.
- **Uscita** — prove OD solo, HP solo, entrambi, reset, mod difficoltà, rate, retry, riavvio e lettura score precedenti. HP da solo non genera badge OD. Senza override punteggi e finestre identici alla baseline. Verificare separatamente 4K, Tamburo ed Etterna.

## Chiusura e registro

Alla fine rieseguire tests/run_tests.gd, smoke, golden, flussi A→B→Skin→Gioca→Risultati e import in background. Verificare pacchetto estratto con .osu e .ssc. Separare risultati PC e Android fisico, riportare N/D dove manca una prova. Generare un nuovo ZIP solo dopo richiesta di confezionamento.

| Fase | Stato | Evidenza e prossimo passo |
|---|---|---|
| Piano | Pronto | Ispezione statica. Avviare A0. |
| A0 | Eseguita | Diagnostica sotto. Prossima A1, verificare anche con catalogo asincrono sopra 256 chart e selezione da pack filtrato. |
| A1 | Eseguita | Rientro rapido corretto, 10 cicli superati. Prossima A2, musica Home e fine partita. |
| A2 | Eseguita | Completamento, rotazione e passaggi verificati su PC. Prossima A3, navigazione per brano e difficoltà. |
| A3 | Eseguita | Lista Etterna richiudibile, ritorno dal menu difficoltà, scorrimento per brano. Prossima A4, riconoscibilità durante il trascinamento. |
| A4 | Eseguita | Scorrimento con dati e copertina del candidato, conferma al rilascio. Prossima A5, importazione osservabile tra schermate. |
| A5 | Eseguita su PC | Autoload Imports in runtime/import_queue.gd. Coda persistente tra scene, Home, registro di 200 eventi, arresto tra archivi e riprova errori. Dopo chiusura del processo resta solo l’avviso di interruzione. |
| A6 | Misurata su PC | Una scansione per lotto, avvisi Etterna dalla stessa lettura dell’indice, confronto byte per byte dei duplicati ZIP fino a 2 MiB per file, cache e indice per percorso sul worker. |
| A7 | Eseguita su PC | ChartPreviewWidget propaga il rate. ManiaPlayfield compensa una volta. Tamburo usa 375 ms di riferimento (demo 160 BPM), SV e SliderMultiplier restano attivi. BPM originale in lista, dettaglio e grafico. |
| A8 | Faxxed e Angela verificate | Niente luce sostitutiva per null o _blank. SkinImageOps.uniform_body_end controlla le righe identiche dei corpi molto alti. Il renderer conserva il bordo a piena risoluzione e prolunga la zona uniforme. Schema atlas 4. Andrea in attesa dell’archivio. |
| A9 | Eseguita su PC | In anteprima premere OD o HP, poi ± o Reset. Valori per percorso chart in Game.chart_overrides per la sessione. ModSystem modifica la copia prima delle mod. PlayResult e ScoreStorage conservano i valori, HitWindows.bands_for ricostruisce le bande. Badge solo OD, ranking invariato. |

### A5–A9 · Verifica del 14 dicembre 2026

Windows, Godot 4.8 stabile. Test in profili isolati. 401 unitari superati, smoke senza problemi funzionali, 10 golden Vulkan Mobile su RX 7600 con RMSE 0 senza aggiornare i riferimenti.

**Verifica memoria successiva.** Con `--verbose` lo smoke lasciava un RefCounted e astra_probe ne lasciava 5–6. Il solo flusso musicale ha riprodotto il problema. In runtime/music_service.gd le risorse Godot ora passano da load_threaded_request e vengono raccolte anche a cambio brano o uscita. I file esterni restano sul worker. Dopo la modifica, smoke e quattro esecuzioni complete di astra_probe senza segnalazioni ObjectDB, inclusa la prova di rimozione del servizio durante una richiesta. Anche skin_preview_probe con Angela installata e Faxxed termina senza segnalazioni. Log locali in resonanceQA/mem-smoke-fixed.log, a0-fix1.log–a0-fix3.log, a0-exit2.log e gui8-memory.log. Queste prove riguardano la chiusura su PC.

**Importazione.** tests/smoke/import_bench.tscn, headless con limite 240 fps, cinque coppie alternate tra copia precedente ad A5 e versione finale. Tre ZIP da 100 SSC sintetici senza audio, stessi ZIP di nuovo, poi 12 brani nuovi. Mediane prima → dopo. Gli intervalli tra frame includono attese e scheduling. Picco della memoria statica Godot cumulativo nel processo, non RAM totale.

| Operazione | Tempo ms | File/s | p95 ms | p99 ms | Max per prova ms | Picco MiB | Scansioni |
|---|---:|---:|---:|---:|---:|---:|---:|
| Pulita | 2840 → 2117 | 106 → 142 | 7,07 → 6,91 | 12,63 → 6,93 | 46,60 → 7,26 | 80,1 → 71,4 | 3 → 1 |
| Duplicati | 2270 → 1344 | 132 → 223 | 7,07 → 6,92 | 21,37 → 7,18 | 60,60 → 7,66 | 93,2 → 75,4 | 2 → 1 |
| Incrementale | 322 → 276 | 37 → 43 | 7,23 → 7,25 | 21,61 → 15,08 | 21,61 → 15,08 | 93,5 → 75,7 | 1 → 1 |

Peggior intervallo tra tutte le prove 64,37 → 16,46 ms. Stesso SHA-256 dei percorsi ordinati per ciascuna operazione e stessa cardinalità riletta dalla cache (307, 307, 319). Log locali esterni al repository in resonanceQA/full-*.log. import_resume verifica rientro OSZ, OSK, ZIP e scansione, coda estesa, duplicato, annullamento, riprova, ZIP corrotto e destinazione cache non scrivibile. Disco pieno reale, costi separati delle singole operazioni, grandi pack con audio e concorrenza durante il gioco restano da misurare.

**Gioco.** test_scroll_mapper verifica 90/180 BPM, 0,75–1,50×, passaggio sulla linea e SV. skin_return_probe verifica dieci rientri, rate e OD/HP. difficulty_probe controlla modifica, reset, partita, indice riletto dal disco e Riprova per osu!mania, SSC e Tamburo. test_astra copre zero, HP solo, OD solo, entrambi, HARD e record precedenti. Nessuna migrazione o separazione delle classifiche. Per il 4K si mostra la finestra GREAT effettiva perché le mod agiscono sulle finestre.

**Skin.** Confronti privati in resonanceQA/a8, tap a 2050 ms e LN a 910 ms. Faxxed prima mostrava una fascia azzurra sotto la freccia, ora resta la freccia. Angela usa un corpo 128×40000 con bordo a punta e coda trasparente. skin_preview_probe controlla entrambe le direzioni, con catture a 910 e 1420 ms. Le skin rimangono esterne. Da verificare Andrea, rilascio manuale anticipato e prestazioni su Android fisico, non disponibile in questa sessione.

### A4 · Verifica del 14 dicembre 2026

Barra e carosello mostrano indice, modalità, titolo, artista, difficoltà ricordata, BPM, durata e NPS. Miniatura dalla cache oppure richiesta centrale dopo 65 ms di sosta. In assenza di artwork, illustrazione e tinta stabili per set con iniziali centrali. La selezione audio resta separata fino alla conferma. Indietro o perdita di focus annullano lo scorrimento.

Su PC Godot 4.8 headless e Vulkan 1280×720, tests/smoke/etterna_probe.tscn su profilo A3. Pressione e rilascio sul controllo, 50 variazioni sintetiche di valore, miniatura valida, assente, PNG con dimensioni non valide, richiesta superata, annullamento, conferma singola e ritorno a B2. Zero errori. Superati anche i 10 cicli di skin_return_probe. Cattura in resonanceQA/astra-a3/a4.png. Touch Android e latenza fisica non verificati.

### A3 · Verifica del 14 dicembre 2026

SM/SSC raggruppati per cartella e percorso audio, file sorgente se l’audio non è indicato. Singole chart osu! conservate nel carosello. Freccia o Invio sulla lista apre/chiude, tocco sul titolo richiama la difficoltà ricordata. Indietro richiude prima un gruppo, Chiudi esce dalla lista. Le righe aggiuntive si calcolano solo per i gruppi aperti. Memoria di sessione inclusa nel ritorno da Skin.

Windows Godot 4.8, 397 test unitari superati, smoke senza problemi rilevati con avviso ObjectDB preesistente, 10 cicli A1 superati. Test 100 × 8, pack misto e gruppi simultanei. Con APPDATA in una cartella di prova chiamata astra-a3 eseguire `godot --path . res://tests/smoke/etterna_probe.tscn`. Pack sintetico di 5 brani SSC con due difficoltà, B2 → C → B2, frecce, barra, Indietro, selettore osu!. Cattura Vulkan 1280×720 in resonanceQA/astra-a3/a3.png. Su 20.000 chart sintetiche, 20 proiezioni di un gruppo aperto, p95 osservato 8–15 µs dopo l’ottimizzazione, 11.110 µs nella prima prova. Solo calcolo delle righe, esclusi input e rendering. Android non verificato.

### A2 · Musica dei menu

MusicService.show_result riceve la chart alla fine effettiva della partita. Risultati conserva quel brano a 1× dal PreviewTime. In Home la modalità di sessione predefinita è Mix (recenti, poi resto della libreria mescolato). Recenti usa fino a 20 audio distinti e ripiega sulla libreria se manca la cronologia. Libreria include anche brani mai giocati. Ripeti 1 ripete il brano attivo. Precedente segue gli ascolti effettivi. Le difficoltà con audio identico condividono la riproduzione.

Windows Godot 4.8, tests/smoke/astra_probe.tscn con profilo A0 nuovo. Verificati stream SSC nei Risultati e Home dopo B osu!, fine naturale, precedente/successivo, 12 cambi rapidi, difficoltà condivise, pausa, ripetizione, libreria vuota, solo Etterna e audio mancanti. Nessun errore nelle verifiche. A1 superata, 396 test unitari passati durante lo sviluppo. Cattura Vulkan in resonanceQA/a2-home.png. Il log verbose finale riporta 6 RefCounted a zero riferimenti in uscita, causa non isolata. Nessun ascolto fisico o test Android.

### A1 · Ritorno dalla schermata Skin

Windows Godot 4.8 headless, APPDATA in una sottocartella nuova di astra-a1. Comando `godot --headless --max-fps 240 --path . res://tests/smoke/skin_return_probe.tscn`. Con 277 chart riaprire Skin prima della pubblicazione asincrona perdeva pack, rate, loop e pausa. La chart B era ancora selezionata in questa riproduzione, non si è osservato il ritorno specifico ad A. Game ora conserva il ritorno separato dalla partita e dalla richiesta del player. Nessun campo nuovo in settings.cfg.

Dieci cicli con ricerca e pack, 1,25×, Hidden, pratica, loop, posizione, pausa e anteprima. Inclusi Importa e scansione, sostituzione dei metadati in memoria, pagina lista e focus. Controllati anche Gioca, rimozione simulata della chart e richiesta player. Ripetuto astra_probe con import OSK sintetico e partita A, nessun errore nelle verifiche e solito avviso ObjectDB. La riproduzione del brano precedente nei Risultati resta aperta per A2. Nessuna prova Android.

### A0 · Riscontri del 13 dicembre 2026

Windows, Godot 4.8, APPDATA in una sottocartella nuova di astra-a0 a ogni avvio. Eseguire `godot --headless --max-fps 240 --path . res://tests/smoke/astra_probe.tscn`. Autoplay con orologio simulato, controllo stream senza ascolto fisico. Il probe registra le anomalie musicali senza far fallire la raccolta delle altre misure.

| Caso | Atteso | Osservato |
|---|---|---|
| Home B osu! → partita A SSC → risultati → Home | A in entrambe le schermate | Riprodotto. Cronologia contiene A #0, deck e metadati restano su B. Fine stream simulata con seek vicino alla fine, ricomincia B. |
| Dopo A a 1× scegliere B a 1,25× e tornare da Skin | B e clock 1,25× | Perdita non riprodotta con 7 chart, ritorno normale, immediato, espanso e import OSK sintetico con scansione. |
| Set omonimi e audio assente | ID distinti | 4 SSC in due cartelle omonime con due difficoltà ciascuna e 1 SM senza audio indicizzati. |
| ZIP 300 cartelle, una SSC senza audio per cartella | 307 chart totali | Prima timeout a 120 s. Corretto in ImportScreen._on_pack_finished il conteggio di songs, elenco di cartelle. Ora 307 anche alla seconda importazione. |

Una coppia di riferimento senza verbose dopo la correzione, prima delle ottimizzazioni A6. Prima importazione 3,61 s, reimportazione 3,18 s, intervallo massimo del ciclo principale 196/145 ms. Ripetere su pack con audio. Resta un avviso RefCounted in uscita nel test finale. Log locali in resonanceQA/astra-a0*.log.

A8 · Campioni forniti e copiati fuori repository in resonanceQA/ASTRA-skins con SHA-256 uguale alle sorgenti. Usare faxxed skin 4k&7k.osk e angela(1).osk (nome interno bojii 3-3-22). Verificare su quest'ultimo le LN senza presumere l'identità di Andrea.
