# Spec Delta

## Purpose

Permette di importare mappe, pack e skin navigando fra i file del telefono, come su PC.

## ADDED Requirements

### Requirement: Selettore di file
Su Android il gioco SHALL offrire un comando che apre il selettore di file del sistema e importa tutti i file scelti.

#### Scenario: Più file
- **WHEN** il giocatore sceglie una mappa e una skin insieme
- **THEN** entrambe vengono importate e compaiono nell'attività con il proprio nome

#### Scenario: Annullamento
- **WHEN** il giocatore chiude il selettore senza scegliere
- **THEN** non cambia nulla

#### Scenario: File non adatto
- **WHEN** il giocatore sceglie un file che non è una mappa, un pack o una skin
- **THEN** il gioco lo segnala e prosegue con gli altri

### Requirement: Nessun permesso di archiviazione
Il gioco SHALL importare senza chiedere permessi di accesso ai file.

#### Scenario: Prima importazione
- **WHEN** il giocatore importa per la prima volta
- **THEN** il sistema non mostra richieste di permesso
