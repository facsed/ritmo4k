# Spec Delta

## Purpose

Permette a chi gioca su PC di portare in Ritmo4K le mappe già installate per altri giochi ritmici, scegliendo rapidamente quali copiare e senza ricreare pacchetti.

## ADDED Requirements

### Requirement: Accesso solo da PC
Il sistema SHALL offrire l'importazione dal PC nella schermata di importazione su PC e MUST nasconderla su Android e iOS.

#### Scenario: Apertura su PC
- **WHEN** l'utente apre la schermata di importazione su PC
- **THEN** trova il comando per importare dalle cartelle del PC

#### Scenario: Telefono
- **WHEN** l'utente apre la schermata di importazione su Android
- **THEN** il comando non compare

### Requirement: Individuazione delle cartelle
Il sistema SHALL cercare le cartelle `Songs` nelle posizioni abituali, permettere di sceglierle a mano e ricordare la scelta.

#### Scenario: Cartella trovata
- **WHEN** la cartella dei set .osu esiste nella posizione abituale o in quella indicata dalla configurazione del gioco di origine
- **THEN** il sistema ne mostra percorso e contenuto senza chiedere altro

#### Scenario: Cartella non trovata
- **WHEN** nessuna posizione nota contiene la cartella
- **THEN** il sistema lo segnala e propone di sceglierla

#### Scenario: Scelta ricordata
- **WHEN** l'utente ha scelto una cartella e riapre il gioco
- **THEN** il sistema usa quella cartella, se esiste ancora

### Requirement: Elenco dei set .osu
Il sistema SHALL elencare una voce per ogni cartella che contiene almeno una chart 4K, con titolo, artista, numero di chart 4K e dimensione da copiare.

#### Scenario: Set con più modalità
- **WHEN** una cartella contiene due chart 4K, una 7K e una di un'altra modalità
- **THEN** la voce indica due chart

#### Scenario: Set senza 4K
- **WHEN** una cartella non contiene chart 4K
- **THEN** non compare tra le voci selezionabili ed è contata tra quelle escluse

#### Scenario: Set in una sottocartella
- **WHEN** un set si trova in una sottocartella di `Songs`
- **THEN** compare nell'elenco come gli altri

### Requirement: Elenco dei pack
Il sistema SHALL elencare una voce per ogni pack .sm/.ssc, con nome, numero di brani e dimensione.

#### Scenario: Più pack
- **WHEN** la cartella `Songs` contiene tre pack
- **THEN** l'elenco mostra tre voci e permette di importarle tutte insieme

### Requirement: Stato rispetto alla libreria
Il sistema SHALL indicare per ogni voce se è nuova, già presente oppure da aggiornare perché mancano file o le dimensioni sono diverse.

#### Scenario: Set già importato
- **WHEN** tutti i file necessari di un set sono già nella libreria con la stessa dimensione
- **THEN** la voce risulta già presente

#### Scenario: Difficoltà aggiunta
- **WHEN** nel set di origine c'è una chart 4K che manca nella libreria
- **THEN** la voce risulta da aggiornare

### Requirement: Selezione rapida
Il sistema SHALL permettere di selezionare voci singole, intervalli, tutte, nessuna o solo le nuove. All'apertura MUST avere selezionate solo le voci nuove.

#### Scenario: Selezione iniziale
- **WHEN** l'elenco è pronto con voci nuove e già presenti
- **THEN** sono selezionate solo le nuove

#### Scenario: Selezione su un filtro
- **WHEN** l'utente filtra per testo e sceglie «Tutti»
- **THEN** si selezionano solo le voci visibili e la scelta sulle altre resta invariata

#### Scenario: Intervallo
- **WHEN** l'utente seleziona una voce e poi ne clicca un'altra tenendo premuto Maiusc
- **THEN** tutte le voci comprese prendono lo stesso stato

### Requirement: Riepilogo e conferma
Il sistema SHALL mostrare numero di voci e spazio richiesto dalla selezione. MUST avviare la copia solo dopo la conferma e, da quel momento, non chiedere altro.

#### Scenario: Conferma
- **WHEN** l'utente conferma una selezione
- **THEN** copia e aggiornamento della libreria procedono fino al riepilogo finale

#### Scenario: Spazio insufficiente
- **WHEN** lo spazio libero è inferiore a quello richiesto
- **THEN** il sistema lo segnala e non avvia la copia

#### Scenario: Selezione vuota
- **WHEN** nessuna voce è selezionata
- **THEN** la conferma non è disponibile

### Requirement: Copia dei set .osu già estratti
Il sistema SHALL importare un set dalla sua cartella senza .osz, copiando le chart 4K e i file audio e di sfondo che usano. Le mappe risultanti MUST essere giocabili anche se l'origine viene rimossa.

#### Scenario: Set completo
- **WHEN** l'utente importa un set con chart 4K, chart di altre modalità, audio, sfondo e video
- **THEN** la libreria contiene le chart 4K con audio e sfondo, senza altre modalità né video

#### Scenario: Maiuscole diverse
- **WHEN** la chart indica `Audio.mp3` e il file si chiama `audio.mp3`
- **THEN** l'audio viene copiato e la mappa si riproduce

#### Scenario: Audio mancante
- **WHEN** il file audio indicato non esiste
- **THEN** il set viene segnalato come errore e gli altri proseguono

#### Scenario: Cartella trascinata
- **WHEN** l'utente trascina sulla schermata di importazione un set già estratto o l'intera cartella `Songs`
- **THEN** le chart 4K vengono importate

### Requirement: Origine protetta
Il sistema MUST trattare le cartelle di origine in sola lettura e SHALL rifiutare come origine la libreria di Ritmo4K e le sue sottocartelle.

#### Scenario: Origine invariata
- **WHEN** un'importazione termina, viene interrotta o fallisce
- **THEN** i file di origine sono identici a prima

#### Scenario: Percorso fuori dal set
- **WHEN** una chart indica un audio o uno sfondo fuori dalla propria cartella
- **THEN** quel file non viene copiato

### Requirement: Reimportazione senza duplicati
Il sistema SHALL riutilizzare la cartella già importata, copiando solo i file mancanti o diversi. MUST conservare gli altri file presenti.

#### Scenario: Seconda importazione
- **WHEN** l'utente importa di nuovo una voce già presente
- **THEN** non nasce una seconda copia e i file identici non vengono riscritti

#### Scenario: Nomi uguali
- **WHEN** due set di origine diversi avrebbero lo stesso nome di destinazione
- **THEN** finiscono in cartelle distinte, le stesse a ogni importazione

### Requirement: Avanzamento, arresto ed errori
Il sistema SHALL mostrare l'avanzamento, permettere l'arresto e continuare dopo un errore. Un set interrotto MUST NOT lasciare in libreria chart incomplete.

#### Scenario: Errore su una voce
- **WHEN** una voce su dieci non si può leggere
- **THEN** le altre nove vengono importate e il riepilogo segnala quella fallita

#### Scenario: Nuovo tentativo
- **WHEN** l'utente sceglie di riprovare gli errori
- **THEN** il sistema ripete solo le voci fallite

#### Scenario: Arresto durante i set .osu
- **WHEN** l'utente ferma l'importazione
- **THEN** il set in corso si completa, i successivi non partono e quelli copiati risultano in libreria

### Requirement: Interfaccia sempre reattiva
Il sistema SHALL leggere le cartelle e copiare i file in background, mostrando quante voci ha esaminato.

#### Scenario: Libreria grande
- **WHEN** la cartella di origine contiene 5.000 set
- **THEN** durante la lettura l'utente può tornare indietro e la finestra continua a rispondere
