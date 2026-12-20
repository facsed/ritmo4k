# Ritmo4k — correzioni della libreria, del gameplay e dei risultati

Lavora direttamente nel progetto Ritmo4k. Riproduci i problemi, individua le cause, implementa le correzioni e verificale. Prosegui con le parti indipendenti se manca un campione. Leggi CLAUDE.md, docs/CONTRATTI.md e le sezioni pertinenti di docs/SPEC.md. Rispetta Godot 4.8, GDScript tipizzato, separazione fra core, runtime e presentazione, testi italiani e contratti pubblici. Conserva modifiche locali, importazioni, impostazioni, score e replay esistenti. Usa dati di prova isolati.

## 1. Una copertina per set osu!, pack Etterna integri

Segui un'importazione di ciascuna origine fino alla selezione e all'avvio. Documenta quali campi identificano origine, pack, brano, set e singola difficoltà. Controlla BeatmapLibrary, SongCatalog, SongListLogic, SongListView e song_select.gd. Il catalogo distingue già l'avanzamento per brano Etterna da quello per singola chart osu!. Verifica anche il percorso usato con librerie grandi.

- Mostra «osu» al posto di «Senza pack» per le mappe osu! senza pack. Conserva «Brani inclusi» e i nomi dei pack Etterna. Separa l'etichetta dall'identità usata per filtri e salvataggi.
- Per osu! mostra una sola voce con copertina per set. Riusa il selettore di difficoltà sopra l'anteprima. Cambiare difficoltà aggiorna anteprima, audio, statistiche, score e chart avviata senza aggiungere righe o spostare la lista. Mantieni una copertina stabile anche se gli sfondi delle difficoltà differiscono.
- Verifica l'affidabilità dell'ID set e prevedi un ripiego per ID locali, mancanti o invalidi usando la struttura dell'importazione. Evita fusioni per titolo, immagine o audio uguali. Mantieni separati set distinti e modalità incompatibili.
- Conserva la navigazione pack → brano → difficoltà di Etterna. Condividi le operazioni comuni di selezione e ricerca preservando le regole di ciascuna origine. Allinea indici, altezze delle righe, scorrimento, tastiera, touch e ripristino della selezione.
- Prova una libreria mista con un set osu! da cinque difficoltà, un omonimo distinto e due pack Etterna. Verifica ricerca per difficoltà, ordinamento, cambio filtro, reimportazione e ritorno dai risultati. Tutte le difficoltà devono restare raggiungibili.

## 2. Long note e proporzioni dell'anteprima

Usa Bestfast come caso di regressione se disponibile. Confronta una nota singola e una LN nella stessa colonna. Segui testa, corpo e coda da skin.ini attraverso ManiaSkinSpec, SkinResolver, SkinBuildPipeline, cache e ManiaPlayfield. Registra per ogni componente file effettivo, eventuale fallback, dimensioni originali e finali, scala @2x, margini trasparenti, orientamento, ancoraggio e rettangolo di disegno. Confronta cache fredda e calda. Verifica ripetizione o stiramento del corpo, giunzioni, ritaglio alla linea di giudizio e rilascio. Correggi il primo passaggio che altera il risultato. Evita eccezioni basate sul nome della skin.

ChartPreviewWidget usa già il playfield del gameplay. Confronta a parità di chart, istante, skin, velocità e impostazioni le dimensioni del contenitore, la scala, il layout delle colonne e i rami preview_mode. Usa la stessa geometria di gioco con ridimensionamento uniforme nel riquadro. Confronta larghezza e altezza delle note, recettori, spazi e LN in rapporto alla larghezza della colonna. Evita deformazioni quando cambia il rapporto dello schermo.

Produci confronti visivi prima e dopo su PC e formato mobile, con LN brevi, lunghe, attive e concluse in tutte le colonne. Controlla anche la skin predefinita e Tamburo. Se manca Bestfast, usa campioni sintetici e una seconda skin disponibile. Indica esplicitamente che la verifica specifica resta aperta.

## 3. Barra del lettore e pulsante Salta

- In main_hub.gd e music_player_card.gd verifica il collegamento al lettore. La ProgressBar ignora il mouse. Permetti clic, tocco e trascinamento con area di presa comoda. Durante il gesto mostra il tempo scelto senza che gli aggiornamenti periodici sovrascrivano la posizione. Al rilascio applica il seek al brano corretto, mantenendo pausa o riproduzione. Gestisci durata sconosciuta, estremi e cambio brano durante il gesto.
- Interpreta «Skip» come salto dell'introduzione in partita. Mostra «Salta» solo quando resta un'introduzione abbastanza lunga. Usa il primo oggetto giocabile e lascia un margine di preparazione, ad esempio due secondi reali tenendo conto del rate. Riusa il percorso di seek e sincronizza SongClock, audio, offset, rendering e giudizi. Il gesto non deve generare input di gioco, miss, punti o combo. Prova doppio tocco, pausa, retry, prima nota lunga, intro assente e rate diversi.

## 4. Riapertura degli score

Rendi selezionabile ogni score dello storico. Apri results_screen.gd in sola lettura con il risultato originale, conteggi per giudizio inclusi Great e Miss, grafico temporale, accuratezza, combo, mod e rate quando disponibili. Indica i miss sul tempo della nota senza inventare un offset. Distingui gli eventi delle LN secondo le regole del motore.

Esamina PlayResult, ScoreStorage, read_replay e il percorso di Game.best_scores. Verifica quali dati restano nell'indice e quali nel replay. Carica gli eventi del singolo tentativo su richiesta tramite il suo identificatore. Evita di ricalcolare lo score con le impostazioni correnti. Riaprire e tornare indietro deve preservare selezione e scorrimento, senza duplicare salvataggi o modificare record. Se il replay manca o è danneggiato, mostra i dati validi e segnala il grafico indisponibile. Confronta risultato immediato e riaperto dopo il riavvio, anche con due tentativi dello stesso secondo.

## 5. Accesso Guest e orologio locale

Aggiungi «Accesso» nella home con ingresso Guest, nickname modificabile, immagine profilo locale persistente e uscita. Consenti di giocare senza accesso. Valida nickname e immagine, gestisci annullamento e file illeggibili. Nessun servizio remoto.

Solo con Guest attivo salva nello score una copia del nickname e della data e ora della partita. Mostrali nello storico e nel dettaglio. Modifiche successive al profilo non devono riscrivere il passato. Senza accesso continua a salvare i risultati anonimi senza nickname, data o ora della partita. Verifica anche timestamp automatici, intestazioni dei replay, nomi file e ricostruzione dell'indice. Se necessario usa identificatori indipendenti dall'orologio e un ordine progressivo. Conserva la compatibilità con i vecchi dati senza attribuirli retroattivamente al Guest.

Offri ora e data automatiche dal dispositivo oppure manuali, con validazione, avanzamento dell'orologio dopo l'impostazione e ripristino automatico su richiesta. Limita la modifica all'app. Non alterare l'orologio di sistema, il timing musicale o l'ordine dei tentativi. Prova uscita, riavvio, cambio nickname, mezzanotte e regolazione all'indietro.

## Verifica e consegna

Esegui la suite tests/run_tests.gd prima e dopo. Aggiungi test mirati per raggruppamento, geometria LN, salto, serializzazione Guest e caricamento storico. Prova i flussi interattivi in Godot con mouse e, dove disponibile, touch reale. Distingui simulazione e dispositivi fisici. Correggi le regressioni introdotte. Consegna un riepilogo per problema con causa accertata, file modificati, prove eseguite, esito e limiti residui. Allega i confronti visivi e indica quali casi restano da riprodurre.
