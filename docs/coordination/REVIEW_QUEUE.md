# Coda di revisione

Tutte le revisioni sono in attesa di consegna. Direzione verifica ogni diff e i nuovi file con git status, confronta le prove con CURRENT_TASKS e ripete i controlli negativi. Prima i test gameplay e skin, poi timing, QA, performance e Android. Integrare il runner per ultimo dopo aver verificato timeout e propagazione dei codici di uscita.

Prima del commit eseguire git diff --check e scripts/run_tests.ps1 nel checkout integrato. Ripetere i playtest su profilo isolato. Misurare i frame a macchina libera. Tenere separati i risultati sintetici e le prove fisiche ancora da fare.
