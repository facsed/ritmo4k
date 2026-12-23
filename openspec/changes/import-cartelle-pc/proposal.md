# Proposal

## Why

Chi gioca già su PC ha centinaia di mappe in due cartelle `Songs`: quella con i set .osu già estratti e quella con i pack .sm/.ssc. Oggi Ritmo4K accetta .osz, .zip e cartelle di pack, ma rifiuta una cartella con dentro file .osu («Il pacchetto non contiene chart .sm o .ssc»). Inoltre non permette di scegliere cosa portare: bisogna ricreare i pacchetti o copiare a mano.

## What Changes

- Nuova schermata **Importa dal PC**, dentro il gioco e solo su PC, aperta da «Importa mappe e skin».
- Ricerca automatica delle due cartelle `Songs` nelle posizioni abituali, con scelta manuale ricordata per le volte successive.
- Elenco dei contenuti prima di copiare: un set per riga per i .osu, un pack per riga per gli .sm/.ssc, con stato (nuovo, già presente, da aggiornare) e dimensione.
- Selezione rapida: tutti, nessuno, solo i nuovi, ricerca per testo, intervallo di righe. I nuovi partono già selezionati.
- Una sola conferma: copia, errori e aggiornamento della libreria passano dalla coda di importazione esistente.
- Le cartelle con file .osu si importano direttamente, senza .osz. Si copiano le chart 4K con il loro audio e il loro sfondo. Restano fuori altre modalità, video, storyboard e suoni personalizzati, che il gioco non usa.
- Anche il trascinamento di una cartella .osu sulla schermata di importazione funziona.
- Reimportare un pack già presente non riscrive i file identici.

### Fuori ambito

- Archivio della versione lazer: i file hanno nomi hash e un database, non una cartella `Songs`.
- Collezioni, punteggi, replay, skin e impostazioni degli altri giochi.
- Uso delle mappe senza copiarle e sincronizzazione continua.
- Trasferimento al telefono e importazione da cartelle su Android.

## Capabilities

### New Capabilities

- `pc-library-import`: individuazione, elenco, selezione e copia delle mappe già installate sul PC nella libreria di Ritmo4K.

### Modified Capabilities

Nessuna: `openspec/specs/` è vuota.

## Impact

- **Nuovi file:** importatore di set .osu e ricerca delle sorgenti in `src/runtime/`, logica di selezione in `src/ui/logic/`, schermata in `src/ui/screens/`, test.
- **File modificati:** `import_queue.gd`, `pack_importer.gd`, `import_screen.gd`, `router.gd`, `user_settings.gd`.
- **Contratti:** le firme esistenti restano invariate. Si aggiungono le nuove a `docs/CONTRATTI.md`.
- **Dipendenze:** nessuna.
- **Dati dell'utente:** le cartelle di origine sono solo lette. Lo spazio occupato cresce perché i file vengono copiati.
