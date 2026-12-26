# Cronologia

## Prossima versione

- **Schermo intero su PC.** Si attiva con F11 o da Impostazioni → Gioco → Grafica. Il gioco parte in finestra e ricorda la scelta.
- **Importazione su Android.** «Sfoglia i file» apre il selettore del telefono: si naviga in tutte le cartelle e si scelgono più mappe, pack e skin insieme, senza dare permessi all'app.
- **Orientamento dei menu.** Sul telefono i menu possono stare in verticale, indipendentemente dalla partita. Il predefinito è orizzontale.
- **Contatore FPS.** «Mostra prestazioni» funziona nei menu e in partita, su PC e telefono: solo FPS oppure tutti i dettagli.
- **Tasto Indietro su Android.** Torna alla schermata precedente; prima chiudeva il gioco.
- **Più di 60 FPS su Android.** Il gioco chiede al telefono la frequenza più alta dello schermo (90, 120, 144 Hz).
- **Menu più leggeri.** Il fondale non viene ricalcolato a ogni fotogramma.
- **Home più fluida.** L'illustrazione animata, il pulsante «Gioca» e il lettore costano molto meno a ogni fotogramma. L'aspetto resta lo stesso.
- **Carosello nitido.** Le copertine restano a piena qualità anche scorrendo in fretta.
- **Home più rapida.** Tornando in home l'illustrazione è già pronta e i comandi entrano senza scatti.
- **Partita più regolare su Android.** Il gioco chiede al telefono priorità per il disegno.
- **Tocchi più precisi su Android.** Il colpo vale quando il dito tocca lo schermo, a qualsiasi FPS. Chi aveva già calibrato deve rifarlo.
- **Note lunghe su Android.** Un dito fermo per mezzo secondo non le spezza più.
- **Ripresa dalla pausa.** Le prime note dopo la pausa sono subito a tempo.
- **Contatore FPS, dettagli.** Mostra anche il tempo di disegno di processore e scheda grafica.
- **Calibrazione con ritardi grandi.** L'ascolto misura correttamente i ritardi fino a 400 ms: oltre mezzo battito dava valori a caso, anche negativi. L'offset audio arriva a ±400 ms.
- **Tastiera collegata al telefono.** Il tasto vale quando viene premuto, non quando il gioco lo riceve. «Ritardo della tastiera» in Impostazioni → Offset corregge il resto.
- **Risultati più fluidi.** Il grafico degli scarti si disegna in una volta sola.
- **Velocità diverse da 1,00x più fluide.** Con «mantieni l'intonazione» il gioco non si ferma più ad aspettare l'audio, su PC e telefono.
- **Offset automatico su Android.** Il gioco misura da solo il ritardo dell'audio del telefono e lo toglie, anche quando si collegano le cuffie. Gli offset già calibrati vengono adattati.
- **Centra l'offset del telefono.** Nei Risultati, sul telefono, un pulsante corregge lo scarto medio per tutti i brani.
- **Mini tagli nella musica su Android.** Il gioco non occupa più l'audio mentre il telefono lo sta preparando.
- **Scorrimento delle note su telefono.** Ogni fotogramma cade sulla cadenza dello schermo.
- **Contatore FPS, partita.** Nei risultati i dettagli riassumono gli scatti dell'intera partita e il momento del peggiore.
- **Calibrazione.** Con tocchi irregolari la stima si può usare comunque e rifinire nella verifica.

## 0.9.0 · Eclissi Cremisi

- **Home nuova.** Tema Eclissi Cremisi con illustrazione animata: segue il mouse, reagisce ai bassi e si può fermare con «Animazioni». I colori valgono in tutti i menu.
- **Touch a quattro zone.** Lo schermo intero è diviso in quattro colonne, con confini modificabili in Impostazioni → Layout touch.
- **Schermo verticale.** Home, libreria, impostazioni, importazione, calibrazione e risultati si adattano alle finestre strette.
- **Libreria.** Ogni difficoltà mostra il proprio sfondo e il brano lo mantiene mentre scorri. Il BPM segue il rate scelto.
- **Grafica più nitida.** Copertine alla grandezza reale, icone vettoriali e bordi smussati.
- **Giudizi.** MAX è bianco e 300 è giallo.
- **Audio.** Suono più pulito con «Mantieni l'intonazione» e ritardo compensato per intero. Volumi regolabili dell'1% alla volta.
- **Risultati.** L'HP personalizzato ha un badge e una classifica separata.
- **Correzioni.** Note scadute che prendevano il colpo successivo, salute dipendente dai fotogrammi, note lunghe tenute in pausa, MISS fantasma in pratica, reimportazione di pack e skin.
- **Rimosso il Tamburo.** Il gioco è solo 4K. Le mappe Tamburo vengono rifiutate con un messaggio; i vecchi punteggi restano sul disco ma non si vedono.

Strumenti:

- Organizzazione del lavoro e manuale operativo per gli agenti.
- Sessioni QA isolate, report dei playtest e controlli sulla geometria LN.
- Test di stabilità dei giudizi a cadenza variabile.
- Controlli preliminari Android e verifica dello ZIP Windows estratto.

## [0.8.0 · ASTRA B](https://github.com/facsed/ritmo4k/releases/tag/v0.8.0)

Libreria con gruppi espandibili, miniature e ripristino della selezione, zone touch indipendenti dalle skin, Guest locale, storico dei risultati e controlli audio. [Dettagli della versione](docs/CORREZIONI_RITMO4K.md).
