# Spec Delta

## Purpose

Giudica i colpi quando il dito tocca lo schermo, a qualsiasi FPS.

## ADDED Requirements

### Requirement: Istante vero
Su Android il gioco SHALL giudicare pressioni e rilasci all'istante registrato dal sistema.

#### Scenario: Consegna in ritardo
- **WHEN** un tocco viene consegnato 30 ms dopo che è avvenuto
- **THEN** il giudizio usa il tempo della canzone di 30 ms prima, scalato per il rate

### Requirement: Tastiera collegata
Su Android il gioco SHALL giudicare i tasti all'istante registrato dal sistema e SHALL togliere il ritardo della tastiera impostato dal giocatore.

#### Scenario: Ritardo impostato
- **WHEN** «Ritardo della tastiera» vale 20 ms e un tasto viene consegnato 10 ms dopo la pressione
- **THEN** il giudizio usa il tempo della canzone di 30 ms prima, mentre i tocchi restano invariati

### Requirement: Ascolto con ritardi grandi
La calibrazione SHALL misurare ritardi fra −100 e +400 ms senza confonderli con il battito vicino.

#### Scenario: Ritardo oltre mezzo battito
- **WHEN** i tocchi arrivano 260 ms dopo ogni battito, con battiti ogni 500 ms
- **THEN** la stima è circa +260 ms e non −240

### Requirement: Pressione lunga
Il gioco SHALL ignorare la seconda pressione che Android genera per un dito fermo.

#### Scenario: Nota lunga con un dito
- **WHEN** il dito resta fermo oltre mezzo secondo
- **THEN** la corsia resta premuta fino al rilascio vero

### Requirement: Ripresa dalla pausa
Dopo una pausa l'orologio SHALL riagganciarsi all'audio entro mezzo secondo.

#### Scenario: Audio spostato di un blocco
- **WHEN** alla ripresa l'audio è spostato di 23 ms rispetto alla stima
- **THEN** dopo mezzo secondo lo scarto è sotto 5 ms

### Requirement: Ritardo dell'audio misurato
Su Android il gioco SHALL misurare il ritardo dell'uscita audio all'avvio e a ogni cambio di uscita, e toglierlo dal tempo di giudizio senza intervento del giocatore.

#### Scenario: Offset già calibrato
- **WHEN** un profilo con offset salvato diverso da 0 riceve la prima misura
- **THEN** dall'offset si toglie il ritardo misurato, una volta sola, e il totale resta invariato

#### Scenario: Misura non credibile
- **WHEN** i campioni sono pochi, troppo sparsi o fuori scala
- **THEN** il ritardo non cambia e l'offset salvato resta com'è
