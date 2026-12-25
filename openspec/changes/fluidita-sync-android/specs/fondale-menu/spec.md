# Spec Delta

## Purpose

Tiene leggero il fondale dei menu senza cambiarne l'aspetto.

## ADDED Requirements

### Requirement: Cielo calcolato una volta
Il cielo dei menu SHALL essere ricalcolato solo quando cambiano misura o tema.

#### Scenario: Libreria ferma
- **WHEN** la libreria resta aperta senza cambiare misura
- **THEN** lo shader del cielo non gira a ogni frame
