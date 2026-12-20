# Verifiche aperte

| ID | Evidenza | Prossimo controllo |
|---|---|---|
| QA-01 | ln_compare usa due istanze di ChartPreviewWidget | Confrontare anche il campo realmente montato da gameplay_screen.gd con stessa mappa e istante |
| QA-02 | I timestamp del test F5 sono sintetici | Eseguire prova strumentata di router e SongClock durante uno stallo |
| QA-03 | Il gate completo locale attende la fine delle singole fasi | Aggiungere timeout per processo e testare uscita bloccata. Il runner playtest ha già un limite |
| AND-01 | Il preset Android usa org.ritmo4k.prototipo e versione 0.1. Nessun dispositivo autorizzato nel primo preflight | Separare il package QA e verificare il manifest prima di qualsiasi installazione |
| REL-01 | Il controllo firma copre l'EXE e la prova di avvio è headless | Ripetere avvio grafico e controllare il digest dell'archivio pubblicato prima di una release |

Il disco del progetto era sotto 400 MiB liberi nella sessione iniziale. Usare un altro volume per staging e fixture. Il controllo dello spazio è locale e va ripetuto.
