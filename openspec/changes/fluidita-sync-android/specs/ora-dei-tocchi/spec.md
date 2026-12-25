# Spec Delta

## Purpose

Giudica i colpi quando il dito tocca lo schermo, a qualsiasi FPS.

## ADDED Requirements

### Requirement: Istante vero
Su Android il gioco SHALL giudicare pressioni e rilasci all'istante registrato dal sistema.

#### Scenario: Consegna in ritardo
- **WHEN** un tocco viene consegnato 30 ms dopo che è avvenuto
- **THEN** il giudizio usa il tempo della canzone di 30 ms prima, scalato per il rate

### Requirement: Pressione lunga
Il gioco SHALL ignorare la seconda pressione che Android genera per un dito fermo.

#### Scenario: Nota lunga con un dito
- **WHEN** il dito resta fermo oltre mezzo secondo
- **THEN** la corsia resta premuta fino al rilascio vero
