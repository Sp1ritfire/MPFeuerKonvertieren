# Einsatzbericht konvertieren

Der XML-Export der Einsatzberichte hat ein neues Format bekommen, das sich nicht mehr in MP-FEUER importieren lässt. Dieses Werkzeug wandelt die exportierte Datei wieder in das alte Format um.

Es läuft unter Windows ohne Installation (Windows PowerShell 5.1).

## Download

Das fertige Paket `EinsatzberichtKonvertieren.zip` gibt es unter [Releases](https://github.com/Sp1ritfire/MPFeuerKonvertieren/releases/latest). Entpacken, fertig.

## Benutzung

1. Die exportierte XML-Datei in den Ordner `Eingang` legen.
2. Doppelklick auf `Konvertieren.bat`.
3. Die fertige Datei aus dem Ordner `Ausgang` in MP-FEUER importieren.
4. Die Datei nach dem Importieren aus dem Ordner `Ausgang` löschen.

Das Original wird dabei in den Ordner `Archiv` verschoben. Die ausführliche Anleitung für Anwender steht in der [LIESMICH.txt](LIESMICH.txt).

## Was wird geändert?

| Neues Format | Altes Format |
| --- | --- |
| Äußeres Element `LIST_ILSBY_ESBER` | entfällt, `ILSBY_ESBER` ist das äußerste Element |
| Abschnitt `LIST_G_DOKUMENTATION_EINSATZLEITUNG` | entfällt |
| `AL_EINHEITSFUEHRER_NAME` | `AL_EINSATZLEITER_NAME` |
| `AL_EINHEITSFUEHRER_FUNKTION` | `AL_EINSATZLEITER_FUNKTION` |

Alle anderen Inhalte bleiben unverändert. Enthält ein Export mehrere Einsatzberichte, entsteht je Bericht eine eigene Datei.

## Prüfung gegen die Vorlage

Nach der Konvertierung wird jedes Ergebnis mit `Vorlage.xml` verglichen. Steht im Ergebnis ein Element, das es in der Vorlage nicht gibt, erscheint eine gelbe Warnung mit dem Pfad des Elements. So fällt zum Beispiel ein von Hand falsch geschriebener Feldname auf. Die Datei wird trotzdem geschrieben.

- Geprüft werden nur die Namen der Elemente, nicht die Inhalte.
- Fehlt im Ergebnis ein Element aus der Vorlage, wird das nicht gemeldet.
- Wiederholungen im Ergebnis sind erlaubt.
- Steht ein Element in der Vorlage ohne Unterelemente, wird sein Inhalt nicht geprüft. Das betrifft alle Abschnitte, deren Aufbau noch nicht bekannt ist, etwa `LIST_G_BEMERKUNG`.
- Erscheint die Warnung für ein Element, das richtig ist, wird es in `Vorlage.xml` ergänzt. Das Skript bleibt unverändert.

Die Vorlage ist aus echten Exporten abgeleitet. Eine offizielle Beschreibung des Formats liegt nicht vor.

## Dateien

| Datei | Zweck |
| --- | --- |
| `Konvertieren.bat` | Starter für den Doppelklick |
| `Konvertieren.ps1` | Die Konvertierung. Die Regeln stehen oben im Abschnitt „Einstellungen“. |
| `Vorlage.xml` | Das alte Format ohne Werte. Jedes Ergebnis wird damit verglichen. |
| `LIESMICH.txt` | Anleitung für Anwender |
| `Beispiel/` | Ein Einsatzbericht mit erfundenen Daten: Eingabe und erwartetes Ergebnis |
| `Test.ps1` | Automatische Tests |
| `ZipErstellen.ps1` | Packt das Werkzeug zum Weitergeben |

Die Ordner `Eingang`, `Ausgang` und `Archiv` legt das Werkzeug beim ersten Start selbst an.

## Für Entwickler

Tests starten (Exit-Code 0 bedeutet: alles bestanden):

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File Test.ps1
```

Paket zum Weitergeben erstellen:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File ZipErstellen.ps1
```

Dabei entsteht `EinsatzberichtKonvertieren.zip` mit Starter, Skript, Anleitung, Beispiel und den drei leeren Arbeitsordnern.

Für eine neue Version: Tests laufen lassen, Paket erstellen, committen und hochladen, dann auf GitHub ein Release anlegen und das ZIP anhängen.

Hinweise:

- Die `.ps1`-Dateien müssen als UTF-8 **mit BOM** gespeichert sein, sonst zeigt Windows PowerShell 5.1 die Umlaute falsch an.
- Die Tests arbeiten in einem eigenen Ordner im Temp-Verzeichnis und fassen `Eingang`, `Ausgang` und `Archiv` nicht an.
- Ändern sich die Regeln, muss `Beispiel/Beispiel_Einsatzbericht_erwartet.xml` neu erzeugt werden.

## Fragen oder Probleme

Bei Fragen oder Problemen gerne melden bei <m.rubenbauer@feuerwehr-oberhaching.de>.

## Datenschutz

Echte Exporte enthalten personenbezogene Daten und gehören nicht in dieses Repository. XML-Dateien und die drei Arbeitsordner sind deshalb über die `.gitignore` ausgeschlossen. Die Dateien im Ordner `Beispiel` enthalten ausschließlich erfundene Daten.
