# Ritmo4K · secondo ciclo di migliorie

Usa questo prompt al posto del precedente PROMPT_CORREZIONI_RITMO4K.md. Le funzioni elencate sono già implementate. Parti da docs/CORREZIONI_RITMO4K.md e dal codice attuale. Conserva interfacce, salvataggi e comportamento corretto. Per ogni problema riproduci il difetto, aggiungi un test che lo rilevi, applica la modifica minima e ripeti la prova. Se il comportamento è già corretto, colma solo eventuali lacune nei test.

Leggi AGENTS.md e docs/coordination/HANDOFF.md. Verifica gli incarichi effettivamente aperti e i report dei worktree. Evita modifiche concorrenti agli stessi file. Usa profili QA isolati e dati sintetici. Procedi in ordine di priorità sulle aree libere.

## 1. Evitare che la selezione cambi sotto le dita

- Con un set osu! a cinque difficoltà e due pack Etterna, seleziona la terza difficoltà. Avvia la reimportazione di un pack, cambia filtro e digita rapidamente più ricerche. Fai terminare per ultima la prima ricerca. Solo la richiesta più recente può aggiornare i risultati. Verifica che copertina, audio, anteprima, score e avvio corrispondano alla selezione visibile.
- Ripeti con libreria piccola e grande, lista e carosello. Se la difficoltà resta visibile conserva il percorso selezionato e la posizione di scorrimento. Se scompare, scegli una variante valida dello stesso set quando possibile. A elenco vuoto interrompi l'anteprima e impedisci l'avvio della vecchia chart.
- Controlla SongListLogic.set_key e SongCatalog.Layout con ID mancanti, omonimi e più sfondi. Una sola copertina stabile per set. Nessuna fusione fra origini. Verifica il caso in cui il primo sfondo indicizzato sia illeggibile e uno successivo sia valido.

## 2. Interruzioni durante il trascinamento

In MusicPlayerCard avvia un trascinamento sul brano A, passa a B prima del rilascio, poi rilascia. B deve mantenere la sua posizione. Ripeti con cambio automatico a fine brano, perdita del focus, secondo dito e rilascio fuori dalla barra. Controlla che l'indicatore riprenda ad aggiornarsi, che la pausa sia rispettata e che il gesto successivo funzioni. Confronta il tempo mostrato con quello letto dal lettore. Verifica separatamente mouse, touch simulato e, se disponibile, hardware reale.

## 3. Proteggere profilo e storico nei casi di errore

Estendi corrections_probe e i test di ScoreStorage solo dove manca copertura.

- Con avatar valido già salvato, annulla la selezione oppure scegli un'immagine corrotta. Dopo il riavvio avatar e nickname precedenti devono essere integri. Prova anche il caso in cui l'immagine originale sia stata spostata.
- Salva due tentativi nello stesso secondo, cambia nickname, arretra l'ora e poi esci da Guest. Registra un risultato anonimo. Ricostruisci l'indice e controlla ordine, identità e separazione dei dati. Il risultato anonimo non deve acquisire nome o data del Guest precedente.
- Apri in rapida successione due risultati con grafici diversi. Controlla che ogni grafico appartenga allo score_id selezionato. Su una copia di prova tronca il secondo replay. Il riepilogo deve restare leggibile senza mostrare punti del tentativo precedente. Verifica chiusura, ritorno alla stessa difficoltà e numero invariato di record.

## 4. Integrare le verifiche di gameplay già in corso

Consulta prima i risultati di Gameplay, Skin Lab, Timing Lab e QA. Riprendi solo i difetti ancora aperti.

- Bestfast Skin 2.0 - Short LN è già documentata. Usa la doppia dichiarazione della coda come caso di regressione. Confronta testa, corpo e coda a cache fredda e calda e con Angela e Faxxed. A parità di istante e impostazioni confronta le misure normalizzate alla larghezza della colonna in preview e in partita. Includi una LN tenuta e una in rilascio. Una prova con geometria alterata intenzionalmente nel test deve far fallire il confronto.
- Per Salta prova doppio tocco vicino alla scomparsa del pulsante, prima nota lunga, pausa e retry a rate diversi. Verifica che nessun tocco raggiunga le corsie e che la prima nota resti giocabile senza giudizi anticipati.

## Consegna

Segui docs/TESTING.md. Esegui i test pertinenti prima e dopo, poi la suite completa e git diff --check. Registra build, ambiente e prove effettive. I risultati storici non valgono come nuova esecuzione. Per ogni caso indica se hai corretto un difetto, aggiunto copertura o lasciato una verifica aperta e perché. Allega confronti visivi per le modifiche grafiche. Non includere skin private o dati personali.
