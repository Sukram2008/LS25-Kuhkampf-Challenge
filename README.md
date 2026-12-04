# LS25 Kuh-Kampf Challenge

Eine eigenständige FS25-Mod für die Kuh-Kampf Challenge. Der ChallengeMode-Fork liefert Projektstruktur und GUI-Vorlage; die neue Wertungslogik ist in diesem Repository neu implementiert. Red Tape/Papierkram-Code wird nicht eingebunden.

## Punktesystem (Entwurf, transparente Challenge-Regeln)

| Bereich | Maximal | Berechnung |
|---|---:|---|
| Tierfütterung | 10 | `10 × (1 − Futter-Mangel-Kuhstunden / beobachtete Kuhstunden)` |
| Tierbedingungen | 10 | Gleiche Quote; niedrige Produktivität ist im Entwurf `< 0,40` |
| Tierplatzbedarf | 10 | Gleiche Quote; Sollfläche im Entwurf 2 m² (Alter 0) linear bis 6 m² (Alter 24 Monate) |
| Mistmanagement | 10 | `10 × (1 − mittlere stündliche Mistbelegung / Lagerkapazität)` |
| Tiereinstreu | 10 | Gleiche Quote wie Fütterung, aber bezogen auf Kuhstunden mit ermittelbarem Einstreuwert |
| Kuhbestand | 10 | Rangpunkte von 10 bis 1, linear über die Teilnehmerplätze; Gleichstände teilen den Mittelwert ihrer Plätze |
| Finanzen | 10 | Rang wie Kuhbestand auf `Kontostand − Kredit − offene Rechnungen` |
| Teilnehmerbewertung | 20 | `Sterne / ((Teilnehmer − 1) × 6 × 5) × 20` |
| Community | 10 | `Sterne / (gültige Stimmen × 6 × 5) × 10`, mindestens fünf gültige Stimmen |

Alle Zwischenwerte bleiben ungerundet; nur die Gesamtsumme wird auf zwei Dezimalstellen gerundet. Bei fehlenden Rohdaten oder unvollständigen Abstimmungen bleibt ein Ergebnis unvollständig. Es werden keine Nullwerte oder Maximalwerte ersatzweise erfunden. Farm 0 ist ausgeschlossen.

## Wichtige Einschränkungen vor dem Einsatz

Dies ist eine erste, überprüfbare Implementierung, aber noch kein im Spiel verifiziertes Release. Die Tierdaten greifen auf FS25-Laufzeitobjekte zu. Insbesondere Futter-/Stroh-Füllstände, Produktivitätsindex, Storage-Kapazitäten, HOUR_CHANGED Hook und Action-Binding müssen auf der Zielversion im Einzel- und Mehrspielerbetrieb geprüft werden. Nicht lesbare Werte führen absichtlich zu fehlenden Punkten.

Die Fütterungs- und Einstreumessung prüft derzeit nur, ob der betreffende erkannte Füllstand größer als null ist. Das ist ein klarer, aber grober Challenge-Messwert und kein Nachweis ausreichender Versorgung. Für eine belastbare Bewertung muss der Runtime-Test klären, wie FS25 den tatsächlichen Bedarf und den Stallzustand ausweist.

Der Tracker beginnt beim ersten Lauf dieser Mod und speichert kumulative Messwerte in `Challenge.xml`. Er besitzt noch keinen Start-/Stopp-Zeitplan für den Wettbewerb. Für einen fairen Wettbewerb sollten alle Höfe zum gemeinsamen Start dieselbe Messperiode beginnen. Vor dem produktiven Wettbewerb fehlt dafür noch eine sichere Admin-Aktion oder ein bestätigter Reset-Workflow.

Abstimmungsfunktionen und serverseitige Validierung sind als Datenmodell vorhanden; eine fertige Eingabemaske/Netzwerk-Event-Kette für Stimmen und die Admin-Einstellung der Teilnehmerliste müssen noch im LS25-Runtime-Test ergänzt werden. Der aktuelle Farm-Überblick zeigt Werte, sofern sie vollständig vorliegen.

Offene Rechnungen sind nicht aus einer universellen Vanilla-FS25-Schnittstelle belegt. Ohne bestätigte Rechnungsquelle bleiben Finanz- und Gesamtergebnis unvollständig; sie dürfen nicht stillschweigend mit 0 angenommen werden.

## Installation und Entwicklung

1. Das Mod-ZIP muss `modDesc.xml`, `src/` und `config/` direkt im ZIP-Wurzelverzeichnis enthalten.
2. Auf einem Testsave und dedizierten Server prüfen; vor Freigabe Logdatei auf Lua-/XML-Fehler kontrollieren.
3. Die lokale reine Rechenlogik ist unter `tests/test_scoring.lua` beschrieben. Laufzeittests sind in `docs/TEST_REPORT.md` erfasst.

## Quellen, Herkunft und Lizenz

Das Repository führt die GPL-3.0-Lizenzdatei und die Attribution des ursprünglichen ChallengeMode-FS25-Forks fort. Siehe [`LICENSE`](LICENSE) und [`docs/SCORING.md`](docs/SCORING.md). Die Bewertungsformeln und der Tracker in `src/KuhkampfScoring.lua` und `src/data/KuhkampfPolicyTracker.lua` sind Challenge-eigene Implementierungen; sie kopieren keine Red-Tape/Papierkram-Dateien.
