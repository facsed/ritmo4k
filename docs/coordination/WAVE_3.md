# Wave 3 · Void Requiem

## Revisione con Claude Code e Gemini · ultima iterazione

Rapporti locali in ../resonanceQA/review3-7d870a/ (claude.md, claude-check.md, gemini2.md). Claude ha ricevuto 16 sorgenti e test, Gemini otto catture QA. La schermata di importazione contiene il percorso del profilo di test. Non pubblicare questi pacchetti.

| Verifica | Decisione |
|---|---|
| Offset al ritorno dalla libreria | Riprodotto con 100 ms. Usare raw_time_ms del clock, evitando di applicare al lettore la compensazione di giudizio. |
| Tap che interrompe lo snap | Riprodotto sui pack. Confermare la selezione prima di aprire la vista, mantenendo la difficoltà corrente. Aggiunta prova sulle cover. |
| Tastiera e touch | Riprodotti Spazio ripetuto e tempo errato dopo seek annullato. Ignorare le ripetizioni per le azioni singole e rispettare il focus dei pulsanti. |
| FFT e caricamenti | Attendere un aggiornamento prima di leggere la FFT riattivata, risincronizzare il pulsante ai metadati e consentire la cover dettagliata anche dopo espulsione della miniatura. Nessuna misura di rallentamento dopo pause lunghe. |
| Home e Libreria | Più spazio ai metadati, dissolvenza sotto il player, stelle attenuate fuori Home, selettore difficoltà delimitato. Rinforzato il cursore già presente sul grafico. |

Conservati stili distinti della toolbar e rendering della skin. Lo scorrimento delle impostazioni può mostrare una riga parziale. Nessun cambio al giudizio di gioco. Prove Windows nella cartella w3-ui, prefisso checked-. Due passaggi del probe riusciti, FFT variabile su 35 campioni di 40 nella prova con audio, golden senza problemi. Nessun test su telefono fisico.

## Home e spettro · aggiornamento successivo

La Home usa ora void_home.png (1672×941) con ritaglio proporzionale. Il materiale void_menu separa logo e bordi inclinati dal vecchio sfondo. Il filtro art_sampling ricostruisce i campioni in ingrandimento, senza cambiare i sorgenti. Il materiale void_galaxy usa una scala inchiostro e champagne nelle altre viste. Le vecchie descrizioni dello stage e dello spettro decorativo valgono per la prima versione.

MusicService invia i due lettori del menu a un bus dedicato. FFT 1024, 32 bande aggiornate a 30 Hz con rilascio di 140 ms. Con animazioni disattivate o in pausa il filtro si spegne. Il probe corrections_probe.tscn con argomento utente meter e profilo isolato fix-interactive ha misurato picco 0,74 e 40 variazioni su 40 campioni sul brano incluso. Test in due avvii headless superato dopo aver corretto il passaggio del sampler nello shader. Catture art-*.png e log art-meter.log in ../resonanceQA/w3-ui/. Nessuna misura su hardware mobile o nuova suite completa in questo passaggio.

## Ripresa in direzione · seconda verifica

Le revisioni tecniche e visive sono archiviate in wave3/. Tre agenti hanno lavorato su Home, lettore e Libreria. Le due chat QA hanno verificato le catture. Il controllo ultrawide ha portato a uniformare la scala del menu sui due assi.

- Riprodotta la perdita di rate e DT solo con richiesta dalla card. Ora la richiesta prevale sulla selezione e ripristina le impostazioni musicali prima di consumare lo stato. Il probe usa la richiesta della card e lo snapshot della libreria, senza attraversare il router. Verifica 1,25× personalizzato e 1,875× effettivo anche con cambio brano.
- Spettro e cursore condividono la stessa ascissa. Controllo matematico a 0, 50 e 100%. Materiale condiviso per logo e pulsanti, raccordi dello sfondo più ampi e controllo del caricamento foto dopo uscita. Nessun vantaggio GPU misurato.
- Barra pack con origine comune per disegno e input, bordo cover più sottile, testo e cornice differenziati in anteprima. Ripristino del focus su un controllo visibile dopo rimozione della selezione.
- Probe su profilo isolato in due avvii (secondo con argomento second), 1680×720 e 1024×768. Entrambi codice 0, inclusi seek avanti e indietro in pausa, Guest, trascinamento pack, focus, proporzioni e touch sintetico. La rimozione è simulata con _clear_selection. Il test iniziale ripetuto senza second ha fallito le aspettative sui dati del primo avvio, poi ripetuto correttamente su un profilo nuovo.
- Catture in ../resonanceQA/w3-ui/post-*.png a 1280×720, 1680×720 e 1024×768. Confronto separato golden_render.gd con renderer reale, zero problemi. Su tablet restano margini attorno al campo per conservarne le proporzioni. Restano da verificare dispositivo fisico, notch e uscita durante la lettura di una foto.

- scripts/run_tests.ps1 -NoGolden ha restituito 0 con 405 unitari superati e smoke senza problemi. Log post-test.log e post-golden.log. La correzione finale della scala è stata verificata dal probe e dalle catture dedicate.

## Prima implementazione

Branch locale design/wave-3. La Wave 2 rimane nei suoi worktree. Questa sessione ha integrato tre incarichi di implementazione e due revisioni di specifica in chat Codex distinte. Le revisioni esterne sono facoltative e non sono state inviate.

| Area | File e responsabilità | Stato |
|---|---|---|
| Home | main_hub.gd, reference_home.png | Logo e tre pulsanti in regioni separate. Profilo, numero mappe, tema e input attivi. |
| Lettore | music_player_card.gd | Barra alta 84, copertina, indicatore decorativo, tempo, Mix, trasporto e seek. |
| Libreria | song_select.gd, library_controls.gd | Mod, rate, Skin, Pratica e Gioca con due stili. Anteprima con renderer della skin attuale. |
| Integrazione | hub_backdrop.gd, void_stage.gdshader, void_stage.png | Aree visibili dell'illustrazione recuperate dal riferimento. Cielo e aree coperte dai comandi ricostruite. |
| Verifica | tests/smoke/corrections_probe.gd | Test su rettangoli touch separati, cambio vista, selezione, comandi entro il viewport, Guest, storico, seek e Salta. |

## Riscontri

- Godot 4.8 su PC. 405 test unitari riusciti e smoke senza problemi con scripts/run_tests.ps1 -NoGolden. Nessuna sostituzione delle immagini golden.
- Il controllo mirato ha rilevato sovrapposizioni delle aree touch e risorse WAV ancora in uso alla chiusura del test. Ridotta di 3 pixel per bordo verticale la zona interattiva rispetto al bagliore. Il test concede al mixer il tempo di fermarsi senza riavviare la musica. Entrambi i passaggi finali hanno restituito zero senza avvisi.
- In ../resonanceQA/w3-ui/ si trovano home.png a 1349×698, pc.png a 1280×720, wide.png a 1680×720, tablet.png a 1024×768, library.png a 1316×735 e preview.png a 1342×749. Le catture usano i brani inclusi e il profilo QA. Il sottotitolo v0.8.0 fa parte dell'illustrazione fornita, non indica una nuova release.
- Il menu è in italiano e i testi delle tre azioni sono incorporati negli sprite. I nomi accessibili sono definiti sui pulsanti. Gli sfondi laterali e le aree prima nascoste dai comandi non sono recuperabili esattamente da una schermata appiattita. Non sono state animate parti del personaggio.

## Revisione esterna

In ../resonanceQA/w3-ui/assistenti/ trovi due cartelle e i rispettivi ZIP. Per ciascun servizio apri una chat, allega i file della cartella escluso INCARICO.txt e incolla il contenuto di INCARICO.txt. Claude riceve solo sorgenti selezionati e il test. Gemini riceve riferimenti e catture, inclusi nickname e avatar visibili nella home originale. Verifica prima di condividerli. Per un controllo locale usa le due chat Codex dedicate.

## Prossimi controlli

1. Provare touch reale su Android con notch, nickname lungo e barra in pausa.
2. Verificare su PC e telefono i passaggi di contrasto ai bordi in 4:3 e ultrawide. Preferire il disegno originale senza interfaccia se diventa disponibile.
3. Riesaminare i rilievi esterni riproducibili prima di integrare ulteriori modifiche. Preservare le varianti delle difficoltà e il rate.
