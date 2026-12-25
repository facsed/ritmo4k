# Spec Delta

## Purpose

Mostra la fluidità del gioco mentre si naviga e mentre si gioca, su PC e mobile.

## ADDED Requirements

### Requirement: Contatore delle prestazioni
Il gioco SHALL offrire un contatore con tre modalità (spento, FPS, dettagli), visibile in ogni schermata e in partita. Il predefinito è spento.

#### Scenario: Cambio di schermata
- **WHEN** il contatore è attivo e il giocatore passa dai menu alla partita
- **THEN** il contatore resta visibile e aggiornato

#### Scenario: Tocchi
- **WHEN** il giocatore tocca la zona coperta dal contatore
- **THEN** il tocco arriva alla schermata sotto

#### Scenario: Scelta precedente
- **WHEN** il giocatore aveva acceso il vecchio riquadro delle prestazioni
- **THEN** trova attivi i dettagli
