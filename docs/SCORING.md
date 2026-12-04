# Bewertungsmodell und Datenfluss

## Messmodell

`KuhkampfPolicyTracker:sampleHour()` läuft serverseitig bei jedem empfangenen Stundenereignis. Für jedes Kuhgehege werden Tiere gezählt und pro Messbereich beobachtete Kuhstunden sowie betroffene Kuhstunden erhöht. Ein Gehege mit 10 Kühen, das bei einer Stichprobe einen Mangel hat, fügt 10 betroffene Kuhstunden hinzu. Das ist über unterschiedliche Herdengrößen normierbar, sofern die Messwerte für alle Ställe tatsächlich lesbar sind.

* **Futter:** alle vom AnimalFoodSystem gelieferten Futtergruppen werden zu einem Füllstand summiert. Ein Wert `<= 0` zählt als Mangel; ein positiver Wert gilt im aktuellen Entwurf als versorgt. Die Grenze „positiv“ ist nicht als FS25-Tierbedarfsgrenze verifiziert.
* **Bedingungen:** `getConditionInfos()[1].value` wird als Produktivität behandelt; `< 0,40` zählt als betroffen. Die Zuordnung des ersten Index muss im Spiel geprüft werden.
* **Platz:** Navigationsnetz-Fläche wird mit der altersabhängigen Summe verglichen. Neue Challenge-Regel: 2 m² pro Tier bei Alter 0, linear bis 6 m² ab Alter 24 Monate. Tiere unter 12 Monaten heißen in der Anzeige Jungtiere; diese 12-Monatsgrenze ist eine Challenge-Definition, keine behauptete GIANTS-Regel.
* **Einstreu:** erkannter Strohwert `<= 0` zählt als Mangel. Ob `spec_husbandryFood.fillLevels[FillType.STRAW]` in allen Ställen die tatsächlich verfügbare Einstreu wiedergibt, ist runtime-offen.
* **Mist:** pro Farm wird je Stichprobe die Summe erkannter gelagerter Mistmengen durch die Summe der erkannten Kapazitäten geteilt. Gespeichert wird der Mittelwert dieser Belegungsquoten. Es wird keine Produktionsmenge oder Sechs-Monats-Frist behauptet. Ställe/Heaps ohne erkannte Kapazität bleiben außerhalb der Messung; wenn eine Farm gar keine verwertbare Beobachtung hat, gibt es keine Mistpunkte.

Für die vier Kuhstunden-Quoten ist `Punkte = 10 × (1 − betroffene Kuhstunden / beobachtete Kuhstunden)`. Wenn der Nenner fehlt oder null ist, ist die Kategorie unvollständig. Dieser exposure-basierte Vergleich ist fairer als rohe Fehlstunden, setzt aber ein gemeinsames Erfassungsintervall voraus. Stunden mit leerem Stall werden nicht als Tierstunden gezählt.

## Rangpunkte und Bewertungen

Für `N ≥ 2` wird der erste Platz mit 10, der letzte mit 1 bewertet; die Plätze dazwischen verlaufen linear. Bei Gleichständen werden die Punkte aller belegten Plätze gemittelt. Negative Nettofinanzen sind zulässig und werden wie jeder andere Wert gerankt. Der Rechner sortiert Gesamtergebnisse nach ungerundeten Summen.

Peer-Bewertungen erfordern je Zielhof einen gültigen Satz von genau sechs 1–5-Sterne-Werten je anderem teilnehmenden Hof. Community-Stimmen verwenden dieselben sechs Kriterien; Teilnehmer sind ausgeschlossen und User-IDs werden gegen doppelte Stimmen geprüft. Der Code akzeptiert Community-Ergebnisse erst ab fünf Stimmen. Ein echtes Abstimmungs-UI und eine verifizierte Identitäts-/Netzwerkverbindung sind noch nicht fertig und somit nicht als einsatzbereit zu behandeln.

## Persistenz / Integrationspunkte

Challenge-Rohwerte, Farm-Teilnahmetypen und Ballot-Daten werden über `ChallengeFarmManager:saveToXMLFile()` im Savegame `Challenge.xml` gespeichert. `ChallengeMod` liest und schreibt diesen separaten XML-Bestand. Original-Spielstände und andere Mods werden nicht direkt geändert.

Die technischen API-Annahmen, die im LS25-Spiel zu prüfen sind, stehen im Testbericht. Daten, die das Spiel oder Mods nicht zugänglich machen (insbesondere offene Rechnungen), bleiben unbekannt und blockieren den Finanz-Gesamtwert.
