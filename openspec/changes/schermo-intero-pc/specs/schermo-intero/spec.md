# Spec Delta

## Purpose

Permette a chi gioca su PC di usare tutto lo schermo, passare alla finestra in ogni momento e ritrovare la propria scelta all'avvio.

## ADDED Requirements

### Requirement: Interruttore nelle impostazioni
Su PC il gioco SHALL offrire nelle impostazioni un interruttore che attiva e disattiva subito lo schermo intero.

#### Scenario: Attivazione
- **WHEN** il giocatore attiva l'interruttore
- **THEN** il gioco occupa tutto il monitor su cui si trova, senza barra del titolo né riavvio

#### Scenario: Disattivazione
- **WHEN** il giocatore disattiva l'interruttore
- **THEN** il gioco torna in finestra

#### Scenario: Dispositivo mobile
- **WHEN** il giocatore apre le impostazioni su Android
- **THEN** l'interruttore non compare

### Requirement: Tasto F11
Su PC il tasto F11 SHALL alternare finestra e schermo intero in ogni schermata.

#### Scenario: Cambio in partita
- **WHEN** il giocatore preme F11 durante una partita
- **THEN** la modalità cambia, la partita prosegue e nessuna colonna riceve un colpo

#### Scenario: Tasto tenuto premuto
- **WHEN** il giocatore tiene premuto F11
- **THEN** la modalità cambia una sola volta

#### Scenario: Impostazioni aperte
- **WHEN** il giocatore preme F11 con l'interruttore visibile
- **THEN** l'interruttore mostra la nuova modalità

#### Scenario: F11 assegnato a una colonna
- **WHEN** F11 è uno dei quattro tasti di gioco e il giocatore lo preme
- **THEN** la modalità non cambia e F11 resta il tasto della colonna

### Requirement: Memoria della scelta
Il gioco SHALL salvare la modalità scelta e riapplicarla all'avvio successivo.

#### Scenario: Riavvio
- **WHEN** il giocatore chiude il gioco a schermo intero e lo riapre
- **THEN** il gioco parte a schermo intero

#### Scenario: Primo avvio
- **WHEN** non esiste una scelta salvata
- **THEN** il gioco parte in finestra
