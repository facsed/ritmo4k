# Design

## Context

Motivazione in [proposal.md](proposal.md), comportamento in [spec.md](specs/pc-library-import/spec.md).

Osservato sul codice alla revisione `ce5637c`, provato con Godot 4.8 su cartelle sintetiche:

- `Imports._extract` manda a `PackImporter` tutto ciò che non è .osz o .osk. Una cartella con soli .osu fallisce, sia come singolo set sia come `Songs` intera.
- `PackImporter.import_path` accetta già una `Songs` con più pack (`Songs/Pack/Brano`) e li tiene distinti. Accetta anche la cartella di un singolo pack. Con le cartelle, però, riscrive sempre i file: il confronto con quelli esistenti c'è solo per gli .zip.
- `Imports` ha già coda, arresto, nuovo tentativo, registro e scansione finale unica.
- `OsuParser.parse_file_report(path, true, report)` legge le sole intestazioni, è sicuro nei thread e rifiuta ciò che non è 4K.
- Il gioco non usa video, storyboard né campioni sonori delle mappe.

## Goals / Non-Goals

**Goals:** riusare parser, coda e libreria esistenti; restare fluidi con migliaia di set; rendere l'importazione ripetibile.

**Non-Goals:** cambiare la scansione della libreria, il formato della cache o il comportamento degli .osz.

## Decisions

### 1. Dentro il gioco, non in un programma separato

La funzione è una schermata di Ritmo4K. Un programma esterno dovrebbe duplicare parser 4K, regole sui nomi e percorso dei dati, e si troverebbe a scrivere mentre il gioco scansiona la stessa cartella. Richiederebbe anche una seconda build da firmare e distribuire.

*Alternativa:* script PowerShell che crea gli .osz e li mette nella cartella di importazione. Più rapido da scrivere, ma raddoppia la scrittura su disco e non offre selezione né stato.

### 2. Copia dei soli file necessari

Si copiano le chart 4K e, per ciascuna, audio e sfondo. Il risultato è una normale cartella in `user://songs/<set>/`, quindi libreria, anteprima e gioco non cambiano.

*Alternativa:* copiare tutto come fa .osz. È più semplice, ma porta video e modalità che il gioco non legge. *Alternativa:* leggere dalla cartella originale. Risparmia spazio, ma le mappe sparirebbero cancellandole dall'altro gioco, e la richiesta è di copiarle.

### 3. `OsuFolderImporter` in `src/runtime/`

Classe statica, senza autoload, usabile nei test:

- `find_sets(root, report, stop) -> Array[Dictionary]`: percorre le cartelle; un set è una cartella che contiene direttamente dei .osu. Restituisce origine, destinazione, titolo, artista, chart 4K, file da copiare con dimensione e stato.
- `import_set(entry, songs_root) -> Dictionary`: copia un set.

La destinazione è `OszImporter.sanitize_name` del percorso relativo, con i livelli uniti da « - ». Così un set già importato da .osz con lo stesso nome viene riconosciuto. Se due origini danno lo stesso nome (confronto senza maiuscole), a ciascuna si aggiunge un breve hash del percorso relativo: è stabile, a differenza di « (2)».

Audio e sfondo si risolvono sui nomi reali della cartella senza distinguere le maiuscole e conservano il nome scritto nella chart, così funzionano anche dove le maiuscole contano. I percorsi assoluti, con unità o con `..` si rifiutano. Non si usa `OszImporter.safe_relative_path`, che accorcia i nomi a 120 caratteri e può togliere l'estensione alle chart con titoli lunghi.

Tra elenco e copia i file possono cambiare: ogni set si rilegge subito prima di copiarlo, conservando la destinazione. Così «Riprova errori» funziona dopo aver riparato un set.

### 4. Scrittura in due tempi, chart per ultime

Ogni file si scrive come `<nome>.part` e poi si rinomina. L'ordine è audio, sfondo, chart. La libreria indicizza solo .osu, .sm e .ssc: un'interruzione lascia al più file invisibili, e il set risulta «da aggiornare».

La copia procede a blocchi, senza caricare interi file audio in memoria.

### 5. Un lotto nella coda, non migliaia di elementi

`Imports.submit_osu_sets(entries)` accoda un solo lavoro che scorre i set su un thread. Con un elemento per set, la coda userebbe almeno un frame e due righe di registro ciascuno, e il registro ne conserva 200. Il lavoro controlla l'arresto tra un set e l'altro. I set falliti entrano in `failed` come percorsi, quindi «Riprova errori» funziona.

I pack si passano a `submit` come cartelle singole: arresto e nuovo tentativo valgono per pack, senza codice nuovo.

`_extract` riconosce il tipo di una cartella: con .sm/.ssc va a `PackImporter`, con .osu a `OsuFolderImporter`; se contiene entrambi, esegue tutti e due.

### 6. File identici nei pack

`_import_folder` salta un file se in destinazione ne esiste uno della stessa dimensione e, fino a 2 MiB, con lo stesso contenuto. Oltre quella soglia basta la dimensione: rileggere ogni audio costerebbe quanto ricopiarlo. La soglia è quella già usata per gli .zip.

### 7. Posizioni abituali in `SongSources`

- Set .osu: `BeatmapDirectory` nel file `osu!.<utente>.cfg` sotto `%LOCALAPPDATA%\osu!`, altrimenti la sua `Songs`.
- Pack: `Songs` nelle cartelle di installazione usuali, tra cui `C:\Games\Etterna`.

La logica riceve radici e ambiente come parametri, così si prova senza quei giochi installati. La scelta manuale prevale e si salva in `UserSettings`. Le posizioni vanno confermate sul PC del Director; se sono diverse resta la scelta manuale.

### 8. Selezione ed elenco

Lo stato della selezione sta in `src/ui/logic/import_selection.gd`, puro e testato: filtro, intervallo, tutti, nessuno, solo nuovi, totali. Le voci senza audio, che non si possono importare, si vedono ma non partono selezionate. La schermata usa un solo `Tree` con caselle, che disegna soltanto le righe visibili, e due sezioni.

I testi dicono «Mappe .osu» e «Pack .sm e .ssc», perché AGENTS.md esclude i nomi di altri giochi dalla UI. I nomi compaiono solo nei percorsi dell'utente.

## Risks / Trade-offs

- [Lettura lenta di migliaia di set, soprattutto su disco meccanico] → thread, avanzamento e uscita sempre possibile. Si misura con 5.000 set sintetici.
- [Prima indicizzazione lunga dopo una grande importazione] → usa la scansione incrementale esistente, in background. Nessuna modifica prevista.
- [Una chart con intestazione valida ma oggetti rotti passa l'elenco] → la scansione la scarta e il registro lo segnala, come per i pack.
- [Un audio oltre 2 MiB cambiato a parità di dimensione non si aggiorna] → caso raro, risolvibile eliminando la cartella importata.
- [Aggiornare una chart cambia il file associato ai punteggi] → succede solo se l'utente seleziona una voce «da aggiornare», che non è preselezionata.

## Migration Plan

Nessuna migrazione. Per tornare indietro basta rimuovere la schermata: le mappe importate restano cartelle normali.
