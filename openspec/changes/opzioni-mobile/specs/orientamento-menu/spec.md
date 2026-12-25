# Spec Delta

## Purpose

Permette di usare i menu del telefono in orizzontale o in verticale, senza cambiare la partita.

## ADDED Requirements

### Requirement: Orientamento dei menu
Su dispositivi mobili il gioco SHALL offrire l'orientamento orizzontale o verticale per tutte le schermate fuori dalla partita, con orizzontale predefinito, e SHALL ricordare la scelta.

#### Scenario: Primo avvio
- **WHEN** non esiste una scelta salvata
- **THEN** i menu sono orizzontali

#### Scenario: Cambio
- **WHEN** il giocatore sceglie «Verticale»
- **THEN** lo schermo ruota subito e la scelta vale anche al riavvio

#### Scenario: Partita
- **WHEN** i menu sono verticali e l'orientamento in partita è orizzontale
- **THEN** la partita si gioca in orizzontale e all'uscita i menu tornano verticali

#### Scenario: PC
- **WHEN** il giocatore apre le impostazioni su PC
- **THEN** l'opzione non compare
