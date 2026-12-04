# Testbericht

## Automatisierte Rechenbeispiele

`tests/test_scoring.lua` enthält Fälle für zwei, drei und vier Teilnehmer, lineare Rangpunkte, einen Gleichstand auf Platz 1, negative Nettofinanzen, Kuhstunden-Normalisierung, null Beobachtungsstunden, Mist-Belegung, Teilnehmer- und Communityformeln, mindestens fünf Community-Stimmen, Rundung und eine vollständige beziehungsweise unvollständige Gesamttabelle.

Ausführen aus dem Repository-Verzeichnis: `lua tests/test_scoring.lua`.

## In dieser Umgebung

Der Lua-Interpreter ist in der aktuellen Windows-Entwicklungsumgebung nicht verfügbar. Die Lua-Beispiele konnten hier daher nicht ausgeführt werden. Es wurde keine erfolgreiche Ingame-Prüfung behauptet.

## Vor Servereinsatz erforderlich

* Mod mit der Zielversion von FS25 laden; `log.txt` nach Lua-Fehlern prüfen.
* Stundenereignis, Save/Load von `Challenge.xml` und Hotkey im Einzel- und Mehrspielerbetrieb verifizieren.
* Je einen Kuhstall mit mehreren Futtergruppen, leeren/vollen Futtertrögen, fehlendem/gegebenem Stroh, Jungtieren/erwachsenen Tieren und navigierbarer Fläche messen.
* Sicherstellen, dass Produktivität im ausgelesenen Condition-Info-Index liegt und die Zahl 0–1 skaliert ist.
* Mistlager mit bekannter Kapazität gegen UI-Werte prüfen; Fälle ohne Lager und ohne Produktion testen.
* Farm-ID-Zuordnung bei mehreren Höfen und Stallbesitzwechsel prüfen.
* Finanz-, Kredit- und offene Rechnungswerte gegen FS25-Savegame prüfen.
* Abstimmungs-UI, sichere Netzwerk-Events, Admin-Freigabe, doppelte Stimmen, Teilnehmerrückzug und Mindeststimmen auf dem Server durchspielen.
* Challenge-Startzeitpunkt und gleich lange Messperioden für alle Höfe sicherstellen.

Bis diese Checks bestanden sind, ist die Mod ein Entwicklungsstand mit sichtbaren Unvollständigkeiten, kein verlässlicher offizieller Punktegeber.
