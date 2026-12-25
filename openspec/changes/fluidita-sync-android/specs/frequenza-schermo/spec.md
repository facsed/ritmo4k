# Spec Delta

## Purpose

Fa girare il gioco alla frequenza dello schermo del telefono.

## ADDED Requirements

### Requirement: Frequenza più alta
Su Android il gioco SHALL chiedere la frequenza più alta disponibile alla risoluzione in uso, all'avvio e a ogni ritorno nell'app.

#### Scenario: Schermo a 120 Hz
- **WHEN** lo schermo supporta 120 Hz e il sistema accetta
- **THEN** menu e partita possono superare i 60 FPS

#### Scenario: Rifiuto del sistema
- **WHEN** Android mantiene una frequenza più bassa
- **THEN** il gioco funziona a quella frequenza e smette di chiedere
