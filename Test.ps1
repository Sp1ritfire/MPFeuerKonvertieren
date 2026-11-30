# Automatische Tests für Konvertieren.ps1
#
# Jeder Test legt einen eigenen, leeren Arbeitsordner im Temp-Verzeichnis an,
# kopiert das Skript hinein, lässt es laufen und prüft das Ergebnis.
# Die echten Ordner Eingang, Ausgang und Archiv werden nicht angefasst.
#
# Start:  powershell -NoProfile -ExecutionPolicy Bypass -File Test.ps1
# Ergebnis: Exit-Code 0, wenn alle Prüfungen bestanden sind, sonst 1.

$ErrorActionPreference = 'Stop'

$Skript        = Join-Path $PSScriptRoot 'Konvertieren.ps1'
$Vorlage       = Join-Path $PSScriptRoot 'Vorlage.xml'
$BeispielNeu   = Join-Path $PSScriptRoot 'Beispiel\Beispiel_Einsatzbericht_neu.xml'
$BeispielSoll  = Join-Path $PSScriptRoot 'Beispiel\Beispiel_Einsatzbericht_erwartet.xml'
$Testwurzel    = Join-Path ([System.IO.Path]::GetTempPath()) ('KonvertierenTest_' + [guid]::NewGuid().ToString('N'))
$Utf8          = New-Object System.Text.UTF8Encoding($false)

$script:Bestanden = 0
$script:Fehlgeschlagen = 0

# ---------------------------------------------------------------------------
# Hilfsfunktionen
# ---------------------------------------------------------------------------

function Assert-Wahr($Bedingung, $Beschreibung) {
    if ($Bedingung) {
        $script:Bestanden++
        Write-Host ('  OK      ' + $Beschreibung) -ForegroundColor Green
    }
    else {
        $script:Fehlgeschlagen++
        Write-Host ('  FEHLER  ' + $Beschreibung) -ForegroundColor Red
    }
}

function Assert-Gleich($Ist, $Soll, $Beschreibung) {
    $Gleich = ($Ist -join '|') -ceq ($Soll -join '|')
    Assert-Wahr $Gleich $Beschreibung
    if (-not $Gleich) {
        Write-Host ('            erwartet: ' + ($Soll -join ', ')) -ForegroundColor Red
        Write-Host ('            erhalten: ' + ($Ist -join ', ')) -ForegroundColor Red
    }
}

function Invoke-Test($Name, [scriptblock]$Inhalt) {
    Write-Host ''
    Write-Host $Name
    try {
        & $Inhalt
    }
    catch {
        $script:Fehlgeschlagen++
        Write-Host ('  FEHLER  Test abgebrochen: ' + $_.Exception.Message) -ForegroundColor Red
    }
}

# Legt einen frischen Arbeitsordner mit einer Kopie des Skripts an.
function New-Testordner($Name) {
    $Ordner = Join-Path $Testwurzel $Name
    New-Item -ItemType Directory -Force -Path (Join-Path $Ordner 'Eingang') | Out-Null
    Copy-Item -LiteralPath $Skript -Destination $Ordner
    Copy-Item -LiteralPath $Vorlage -Destination $Ordner
    return $Ordner
}

# Startet die Konvertierung in einem Arbeitsordner.
function Invoke-Konvertierung($Ordner) {
    $Ausgabe = (& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Ordner 'Konvertieren.ps1') | Out-String)
    return @{ Text = $Ausgabe; Code = $LASTEXITCODE }
}

function Get-Namen($Ordner, $Unterordner) {
    $Pfad = Join-Path $Ordner $Unterordner
    if (-not (Test-Path -LiteralPath $Pfad)) {
        return @()
    }
    return @(Get-ChildItem -LiteralPath $Pfad | Sort-Object Name | ForEach-Object { $_.Name })
}

function Set-Datei($Pfad, $Text) {
    [System.IO.File]::WriteAllText($Pfad, $Text, $Utf8)
}

function Get-Text($Pfad) {
    return [System.IO.File]::ReadAllText($Pfad, $Utf8)
}

function Test-GleicheDatei($PfadA, $PfadB) {
    return (Get-FileHash -LiteralPath $PfadA).Hash -eq (Get-FileHash -LiteralPath $PfadB).Hash
}

# Lädt eine Datei als XML. Schlägt fehl, wenn sie nicht wohlgeformt ist.
function Read-Xml($Pfad) {
    $Xml = New-Object System.Xml.XmlDocument
    $Xml.Load($Pfad)
    return $Xml
}

# ---------------------------------------------------------------------------
# Testdaten
# ---------------------------------------------------------------------------

$Kopf     = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
$Neu      = Get-Text $BeispielNeu
# Ein einzelner Bericht ohne die äußere Klammer
$Bericht  = [regex]::Match($Neu, '(?s)<ILSBY_ESBER>.*</ILSBY_ESBER>').Value
$ZweiBerichte = $Kopf + "`n<LIST_ILSBY_ESBER>`n    " + $Bericht + "`n    " + $Bericht + "`n</LIST_ILSBY_ESBER>`n"

# ---------------------------------------------------------------------------
# Tests
# ---------------------------------------------------------------------------

try {
    Write-Host ('Arbeitsordner: ' + $Testwurzel)

    Invoke-Test 'Beispiel ergibt genau die erwartete Datei' {
        $O = New-Testordner 'beispiel'
        Copy-Item -LiteralPath $BeispielNeu -Destination (Join-Path $O 'Eingang\Bericht.xml')
        $E = Invoke-Konvertierung $O
        Assert-Gleich $E.Code 0 'Exit-Code ist 0'
        Assert-Gleich (Get-Namen $O 'Ausgang') @('Bericht.xml') 'Ergebnis liegt in Ausgang'
        Assert-Gleich (Get-Namen $O 'Archiv') @('Bericht.xml') 'Original liegt im Archiv'
        Assert-Gleich (Get-Namen $O 'Eingang') @() 'Eingang ist leer'
        Assert-Wahr (Test-GleicheDatei (Join-Path $O 'Ausgang\Bericht.xml') $BeispielSoll) 'Ergebnis ist byte-genau wie erwartet'
        Assert-Wahr (Test-GleicheDatei (Join-Path $O 'Archiv\Bericht.xml') $BeispielNeu) 'Original im Archiv ist unverändert'
    }

    Invoke-Test 'Die drei Umbauregeln werden angewendet' {
        $O = New-Testordner 'regeln'
        Set-Datei (Join-Path $O 'Eingang\r.xml') $Neu
        Invoke-Konvertierung $O | Out-Null
        $Text = Get-Text (Join-Path $O 'Ausgang\r.xml')
        $Xml = Read-Xml (Join-Path $O 'Ausgang\r.xml')
        Assert-Gleich $Xml.DocumentElement.get_Name() 'ILSBY_ESBER' 'Äußere Klammer ist entfernt'
        Assert-Wahr (-not $Text.Contains('LIST_ILSBY_ESBER')) 'LIST_ILSBY_ESBER kommt nicht mehr vor'
        Assert-Wahr (-not $Text.Contains('DOKUMENTATION_EINSATZLEITUNG')) 'Abschnitt Dokumentation Einsatzleitung ist entfernt'
        Assert-Wahr (-not $Text.Contains('EINHEITSFUEHRER')) 'Feld EINHEITSFUEHRER kommt nicht mehr vor'
        Assert-Wahr $Text.Contains("`n<ILSBY_ESBER>`n    <LIST_G_EINSATZ>`n        <G_EINSATZ>`n") 'Der Bericht ist eine Stufe nach links gerückt'
        Assert-Wahr $Text.EndsWith("`n    <LIST_G_HELFERSTUNDEN/>`n</ILSBY_ESBER>`n`n") 'Das Ende steht ganz links, danach folgt eine Leerzeile'
        Assert-Gleich $Xml.SelectSingleNode('//AL_EINSATZLEITER_NAME').InnerText 'Mustermann' 'AL_EINSATZLEITER_NAME enthält den Namen'
        Assert-Gleich $Xml.SelectSingleNode('//AL_EINSATZLEITER_FUNKTION').InnerText '00.00. - Beispiel-Funktion' 'AL_EINSATZLEITER_FUNKTION enthält die Funktion'
        Assert-Gleich $Xml.SelectNodes('//*').Count ((Read-Xml $BeispielNeu).SelectNodes('//*').Count - 8) 'Es fehlen genau 8 Elemente (äußere Klammer und der entfernte Abschnitt)'
    }

    Invoke-Test 'Schreibweise der Ausgabe' {
        $O = New-Testordner 'schreibweise'
        Set-Datei (Join-Path $O 'Eingang\s.xml') $Neu
        Invoke-Konvertierung $O | Out-Null
        $Bytes = [System.IO.File]::ReadAllBytes((Join-Path $O 'Ausgang\s.xml'))
        $Text = Get-Text (Join-Path $O 'Ausgang\s.xml')
        Assert-Gleich $Bytes[0] 60 'Datei beginnt ohne BOM direkt mit "<"'
        Assert-Wahr $Text.StartsWith($Kopf + "`n<ILSBY_ESBER>") 'Kopfzeile ist unverändert, danach folgt der Bericht'
        Assert-Wahr (-not $Text.Contains("`r")) 'Zeilenenden sind LF'
        Assert-Wahr $Text.EndsWith("</ILSBY_ESBER>`n`n") 'Datei endet mit einer Leerzeile'
        Assert-Wahr $Text.Contains('<STRASSE>Musterstraße 1</STRASSE>') 'Umlaute und ß bleiben erhalten'
        Assert-Wahr $Text.Contains('<OBJEKT></OBJEKT>') 'Leeres Feld bleibt <X></X>'
        Assert-Wahr $Text.Contains('<LIST_G_ADRESSEN/>') 'Leerer Abschnitt bleibt <X/>'
        Assert-Wahr (-not $Text.Contains(' />')) 'Kein Leerzeichen vor "/>"'
        Assert-Wahr (-not ($Text.TrimEnd() -match "\n[ \t]*\n")) 'Keine Leerzeile an der Stelle des entfernten Abschnitts'
    }

    Invoke-Test 'Vorlage: richtige Dateien lösen keine Warnung aus' {
        $O = New-Testordner 'vorlageok'
        Set-Datei (Join-Path $O 'Eingang\neu.xml') $Neu
        Set-Datei (Join-Path $O 'Eingang\zwei.xml') $ZweiBerichte
        Copy-Item -LiteralPath $BeispielSoll -Destination (Join-Path $O 'Eingang\alt.xml')
        # Zusätzliche Elemente und Wiederholungen sind erlaubt
        $Mehr = $Neu.Replace('<LIST_G_BEMERKUNG/>', '<LIST_G_BEMERKUNG><G_BEMERKUNG><TEXT>x</TEXT></G_BEMERKUNG><G_BEMERKUNG><TEXT>y</TEXT></G_BEMERKUNG></LIST_G_BEMERKUNG>')
        Set-Datei (Join-Path $O 'Eingang\mehr.xml') $Mehr
        # Fehlende Elemente werden nicht gemeldet, sie könnten freiwillig sein
        Set-Datei (Join-Path $O 'Eingang\weniger.xml') $Neu.Replace('<PLZ>00000</PLZ>', '').Replace('<LIST_G_HELFERSTUNDEN/>', '')
        # Nur Text statt Elementen: Inhalte werden nicht geprüft
        Set-Datei (Join-Path $O 'Eingang\nurtext.xml') ($Kopf + "`n<ILSBY_ESBER>Text</ILSBY_ESBER>`n")
        $E = Invoke-Konvertierung $O
        Assert-Gleich $E.Code 0 'Exit-Code ist 0'
        Assert-Wahr (-not $E.Text.Contains('Vorlage')) 'Keine Warnung zur Vorlage'
        Assert-Gleich (Get-Namen $O 'Ausgang').Count 7 'Alle sieben Ergebnisse sind geschrieben'
    }

    Invoke-Test 'Vorlage: unbekannte Felder werden gemeldet, die Datei wird trotzdem geschrieben' {
        $O = New-Testordner 'vorlageunbekannt'
        # Ein Feld heißt anders als in der Vorlage, eines fehlt (das Fehlen wird nicht gemeldet)
        $Anders = $Neu.Replace('<PLZ>00000</PLZ>', '').Replace('EO_STRASSE', 'EO_WEG')
        Set-Datei (Join-Path $O 'Eingang\k.xml') $Anders
        $E = Invoke-Konvertierung $O
        $Ende = $E.Text.Substring($E.Text.IndexOf('Fertig:'))
        Assert-Gleich $E.Code 0 'Exit-Code ist 0'
        Assert-Gleich (Get-Namen $O 'Ausgang') @('k.xml') 'Datei ist trotzdem geschrieben'
        Assert-Wahr $E.Text.Contains('stehen 1 Felder') 'Genau ein unbekanntes Feld wird gezählt'
        Assert-Wahr $E.Text.Contains('ILSBY_ESBER/LIST_G_EINSATZ/G_EINSATZ/LIST_G_EINSATZORT/G_EINSATZORT/EO_WEG') 'Unbekanntes Feld wird mit Pfad genannt'
        Assert-Wahr (-not $E.Text.Contains('G_EINSATZ/PLZ')) 'Das fehlende Feld wird nicht gemeldet'
        Assert-Wahr $Ende.Contains('In "k.xml" stehen 1 Felder, die es in der Vorlage nicht gibt') 'Warnung wird am Ende wiederholt'
    }

    Invoke-Test 'Vorlage: von Hand falsch geschriebener Feldname wird gemeldet' {
        $O = New-Testordner 'vorlagehand'
        # Altes Format, aber EINHEITSLEITER statt EINSATZLEITER geschrieben
        Set-Datei (Join-Path $O 'Eingang\hand.xml') (Get-Text $BeispielSoll).Replace('AL_EINSATZLEITER_', 'AL_EINHEITSLEITER_')
        $E = Invoke-Konvertierung $O
        Assert-Gleich $E.Code 0 'Exit-Code ist 0'
        Assert-Wahr $E.Text.Contains('stehen 2 Felder') 'Zwei unbekannte Felder werden gezählt'
        Assert-Wahr $E.Text.Contains('G_ALLGEMEINES/AL_EINHEITSLEITER_NAME') 'AL_EINHEITSLEITER_NAME wird genannt'
        Assert-Wahr $E.Text.Contains('G_ALLGEMEINES/AL_EINHEITSLEITER_FUNKTION') 'AL_EINHEITSLEITER_FUNKTION wird genannt'
        Assert-Gleich (Get-Namen $O 'Ausgang') @('hand.xml') 'Datei ist trotzdem geschrieben'
    }

    Invoke-Test 'Vorlage: Reste aus dem neuen Format werden gemeldet' {
        $O = New-Testordner 'vorlagereste'
        # Alte Klammer, aber noch die neuen Felder: wird unverändert übernommen und gemeldet
        Set-Datei (Join-Path $O 'Eingang\halb.xml') ($Kopf + "`n" + $Bericht + "`n")
        # Unbekanntes Element ganz oben und in einem wiederholten Abschnitt
        Set-Datei (Join-Path $O 'Eingang\fremd.xml') $Neu.Replace('<LIST_G_HELFERSTUNDEN/>', '<LIST_G_HELFERSTUNDEN/><QUATSCH>1</QUATSCH>').Replace('<EF_KM></EF_KM>', '<EF_KM></EF_KM><EF_NEU>1</EF_NEU>')
        $E = Invoke-Konvertierung $O
        Assert-Wahr $E.Text.Contains('G_ALLGEMEINES/AL_EINHEITSFUEHRER_NAME') 'Nicht umbenanntes Feld wird genannt'
        Assert-Wahr $E.Text.Contains('G_EINSATZ/LIST_G_DOKUMENTATION_EINSATZLEITUNG') 'Nicht entfernter Abschnitt wird genannt'
        Assert-Wahr $E.Text.Contains('ILSBY_ESBER/QUATSCH') 'Unbekanntes Element ganz oben wird genannt'
        Assert-Wahr $E.Text.Contains('G_EINGES_FAHRZEUGE/EF_NEU') 'Unbekanntes Feld bei einem Fahrzeug wird genannt'
    }

    Invoke-Test 'Vorlage fehlt: Hinweis, Konvertierung läuft trotzdem' {
        $O = New-Testordner 'vorlageweg'
        Remove-Item -LiteralPath (Join-Path $O 'Vorlage.xml') -Confirm:$false
        Set-Datei (Join-Path $O 'Eingang\a.xml') $Neu
        $E = Invoke-Konvertierung $O
        Assert-Gleich $E.Code 0 'Exit-Code ist 0'
        Assert-Wahr $E.Text.Contains('"Vorlage.xml" fehlt') 'Hinweis wird angezeigt'
        Assert-Wahr (Test-GleicheDatei (Join-Path $O 'Ausgang\a.xml') $BeispielSoll) 'Ergebnis ist wie erwartet'
    }

    Invoke-Test 'Sonderzeichen und mehrzeiliger Text bleiben erhalten' {
        $O = New-Testordner 'sonderzeichen'
        $Mit = $Neu.Replace('<LIST_G_BEMERKUNG/>', "<LIST_G_BEMERKUNG><G_BEMERKUNG><TEXT>Zeile 1`nZeile 2 &amp; mehr &lt;wichtig&gt; äöüß €</TEXT></G_BEMERKUNG></LIST_G_BEMERKUNG>")
        Set-Datei (Join-Path $O 'Eingang\z.xml') $Mit
        $E = Invoke-Konvertierung $O
        Assert-Gleich $E.Code 0 'Exit-Code ist 0'
        $Text = Get-Text (Join-Path $O 'Ausgang\z.xml')
        Assert-Wahr $Text.Contains("<TEXT>Zeile 1`nZeile 2 &amp; mehr &lt;wichtig&gt; äöüß €</TEXT>") 'Text ist zeichengenau erhalten'
        Assert-Gleich (Read-Xml (Join-Path $O 'Ausgang\z.xml')).SelectSingleNode('//TEXT').InnerText "Zeile 1`nZeile 2 & mehr <wichtig> äöüß €" 'Text wird beim Einlesen richtig verstanden'
    }

    Invoke-Test 'Mehrere Berichte in einer Datei' {
        $O = New-Testordner 'mehrere'
        Set-Datei (Join-Path $O 'Eingang\m.xml') $ZweiBerichte
        $E = Invoke-Konvertierung $O
        Assert-Gleich $E.Code 0 'Exit-Code ist 0'
        Assert-Gleich (Get-Namen $O 'Ausgang') @('m_Bericht1.xml', 'm_Bericht2.xml') 'Je Bericht entsteht eine Datei'
        Assert-Gleich (Get-Namen $O 'Archiv') @('m.xml') 'Original liegt im Archiv'
        Assert-Wahr (Test-GleicheDatei (Join-Path $O 'Ausgang\m_Bericht1.xml') $BeispielSoll) 'Bericht 1 ist wie erwartet'
        Assert-Wahr (Test-GleicheDatei (Join-Path $O 'Ausgang\m_Bericht2.xml') $BeispielSoll) 'Bericht 2 ist wie erwartet'
    }

    Invoke-Test 'Datei im alten Format wird unverändert übernommen' {
        $O = New-Testordner 'alt'
        Copy-Item -LiteralPath $BeispielSoll -Destination (Join-Path $O 'Eingang\alt.xml')
        $E = Invoke-Konvertierung $O
        Assert-Gleich $E.Code 0 'Exit-Code ist 0'
        Assert-Wahr $E.Text.Contains('bereits im alten Format') 'Hinweis wird angezeigt'
        Assert-Wahr (Test-GleicheDatei (Join-Path $O 'Ausgang\alt.xml') $BeispielSoll) 'Datei ist byte-genau gleich'
        Assert-Gleich (Get-Namen $O 'Archiv') @('alt.xml') 'Original liegt im Archiv'
    }

    Invoke-Test 'Leerer Eingang' {
        $O = New-Testordner 'leer'
        $E = Invoke-Konvertierung $O
        Assert-Gleich $E.Code 0 'Exit-Code ist 0'
        Assert-Wahr $E.Text.Contains('keine XML-Datei') 'Hinweis wird angezeigt'
        Assert-Wahr ($E.Text.TrimStart() -match '^=+\s+F E U E R W E H R   O B E R H A C H I N G') 'Die Ausgabe beginnt mit "Feuerwehr Oberhaching"'
        Assert-Wahr (Test-Path -LiteralPath (Join-Path $O 'Ausgang') -PathType Container) 'Ausgang wurde angelegt'
        Assert-Wahr (Test-Path -LiteralPath (Join-Path $O 'Archiv') -PathType Container) 'Archiv wurde angelegt'
        Assert-Gleich (Get-Namen $O 'Ausgang') @() 'Ausgang ist leer'
        Assert-Gleich (Get-Namen $O 'Archiv') @() 'Archiv ist leer'
    }

    Invoke-Test 'Fehlerhafte Dateien bleiben im Eingang' {
        $O = New-Testordner 'fehlerhaft'
        Set-Datei (Join-Path $O 'Eingang\kaputt.xml') 'kaputt<'
        Set-Datei (Join-Path $O 'Eingang\leer.xml') ''
        Set-Datei (Join-Path $O 'Eingang\fremd.xml') ($Kopf + "`n<ETWAS_ANDERES><A>1</A></ETWAS_ANDERES>`n")
        Set-Datei (Join-Path $O 'Eingang\ohne.xml') ($Kopf + "`n<LIST_ILSBY_ESBER/>`n")
        Set-Datei (Join-Path $O 'Eingang\gut.xml') $Neu
        $E = Invoke-Konvertierung $O
        Assert-Gleich $E.Code 1 'Exit-Code ist 1'
        Assert-Gleich (Get-Namen $O 'Eingang') @('fremd.xml', 'kaputt.xml', 'leer.xml', 'ohne.xml') 'Die vier fehlerhaften Dateien bleiben im Eingang'
        Assert-Gleich (Get-Namen $O 'Ausgang') @('gut.xml') 'Nur die gute Datei wurde konvertiert'
        Assert-Gleich (Get-Namen $O 'Archiv') @('gut.xml') 'Nur die gute Datei wurde archiviert'
        Assert-Wahr $E.Text.Contains('Unbekannter Aufbau (erstes Element: ETWAS_ANDERES)') 'Unbekannter Aufbau wird benannt'
        Assert-Wahr $E.Text.Contains('1 Datei(en) konvertiert, 4 Fehler') 'Zusammenfassung stimmt'
    }

    Invoke-Test 'Nur Dateien mit der Endung .xml werden verarbeitet' {
        $O = New-Testordner 'endung'
        Set-Datei (Join-Path $O 'Eingang\gross.XML') $Neu
        Set-Datei (Join-Path $O 'Eingang\falsch.xmlx') $Neu
        Set-Datei (Join-Path $O 'Eingang\sicherung.xml.bak') $Neu
        Set-Datei (Join-Path $O 'Eingang\notiz.txt') 'Hallo'
        New-Item -ItemType Directory -Path (Join-Path $O 'Eingang\ordner.xml') | Out-Null
        $E = Invoke-Konvertierung $O
        Assert-Gleich $E.Code 0 'Exit-Code ist 0'
        Assert-Gleich (Get-Namen $O 'Ausgang') @('gross.XML') 'Großgeschriebene Endung wird verarbeitet'
        Assert-Gleich (Get-Namen $O 'Eingang') @('falsch.xmlx', 'notiz.txt', 'ordner.xml', 'sicherung.xml.bak') 'Alles andere bleibt unberührt liegen'
    }

    Invoke-Test 'Dateinamen und Ordner mit Sonderzeichen' {
        $O = New-Testordner 'Geräte [1] & Co'
        $Name = 'XML-Export_Einsatzbericht - 2000-01-01T100000.000 [2] ä#%.xml'
        Set-Datei (Join-Path $O ('Eingang\' + $Name)) $Neu
        $E = Invoke-Konvertierung $O
        Assert-Gleich $E.Code 0 'Exit-Code ist 0'
        Assert-Gleich (Get-Namen $O 'Ausgang') @($Name) 'Ergebnis trägt denselben Namen'
        Assert-Gleich (Get-Namen $O 'Archiv') @($Name) 'Original liegt im Archiv'
        Assert-Wahr (Test-GleicheDatei (Join-Path $O ('Ausgang\' + $Name)) $BeispielSoll) 'Ergebnis ist wie erwartet'
    }

    Invoke-Test 'Im Archiv wird nichts überschrieben' {
        $O = New-Testordner 'archiv'
        New-Item -ItemType Directory -Path (Join-Path $O 'Archiv') | Out-Null
        Set-Datei (Join-Path $O 'Archiv\a.xml') 'frueheres Original'
        Set-Datei (Join-Path $O 'Eingang\a.xml') $Neu
        Invoke-Konvertierung $O | Out-Null
        Set-Datei (Join-Path $O 'Eingang\a.xml') $Neu
        $E = Invoke-Konvertierung $O
        Assert-Gleich $E.Code 0 'Exit-Code ist 0'
        Assert-Gleich (Get-Namen $O 'Archiv').Count 3 'Drei Dateien liegen im Archiv'
        Assert-Gleich (Get-Text (Join-Path $O 'Archiv\a.xml')) 'frueheres Original' 'Die ältere Datei ist unverändert'
        Assert-Gleich (Get-Namen $O 'Eingang') @() 'Eingang ist leer'
    }

    Invoke-Test 'Gleicher Name wie eine ältere Datei im Ausgang: Datum und Uhrzeit werden angehängt' {
        $O = New-Testordner 'ausgang'
        Set-Datei (Join-Path $O 'Eingang\a.xml') $Neu
        Invoke-Konvertierung $O | Out-Null
        Set-Datei (Join-Path $O 'Eingang\a.xml') $Neu.Replace('Mustermann', 'Anderer')
        $E = Invoke-Konvertierung $O
        $Namen = Get-Namen $O 'Ausgang'
        $Neue = @($Namen | Where-Object { $_ -ne 'a.xml' })
        Assert-Gleich $E.Code 0 'Exit-Code ist 0'
        Assert-Gleich $Namen.Count 2 'Im Ausgang liegen zwei Dateien'
        Assert-Wahr ($Neue[0] -match '^a-\d{4}-\d{2}-\d{2}-\d{6}\.xml$') 'Die neue Datei heißt a-Datum-Uhrzeit.xml'
        Assert-Wahr (Get-Text (Join-Path $O 'Ausgang\a.xml')).Contains('Mustermann') 'Die ältere Datei ist nicht überschrieben'
        Assert-Wahr (Get-Text (Join-Path $O ('Ausgang\' + $Neue[0]))).Contains('Anderer') 'Die neue Datei hat den neuen Inhalt'
        Assert-Wahr $E.Text.Contains('ACHTUNG') 'Gelber Hinweis wird angezeigt'
        Assert-Wahr $E.Text.Contains($Neue[0]) 'Hinweis nennt den neuen Dateinamen'
        Assert-Gleich (Get-Namen $O 'Eingang') @() 'Eingang ist leer'
    }

    Invoke-Test 'Dreimal derselbe Name direkt hintereinander' {
        $O = New-Testordner 'dreimal'
        foreach ($Lauf in 1..3) {
            Set-Datei (Join-Path $O 'Eingang\a.xml') $Neu.Replace('Mustermann', 'Person' + $Lauf)
            $E = Invoke-Konvertierung $O
        }
        Assert-Gleich $E.Code 0 'Exit-Code ist 0'
        Assert-Gleich (Get-Namen $O 'Ausgang').Count 3 'Im Ausgang liegen drei Dateien'
        Assert-Gleich (Get-Namen $O 'Archiv').Count 3 'Im Archiv liegen drei Dateien'
    }

    Invoke-Test 'Dieselbe Datei noch einmal: kein Doppel im Ausgang' {
        $O = New-Testordner 'nochmal'
        Set-Datei (Join-Path $O 'Eingang\a.xml') $Neu
        Invoke-Konvertierung $O | Out-Null
        Set-Datei (Join-Path $O 'Eingang\a.xml') $Neu
        $E = Invoke-Konvertierung $O
        Assert-Gleich $E.Code 0 'Exit-Code ist 0'
        Assert-Gleich (Get-Namen $O 'Ausgang') @('a.xml') 'Im Ausgang liegt weiter nur eine Datei'
        Assert-Wahr (Test-GleicheDatei (Join-Path $O 'Ausgang\a.xml') $BeispielSoll) 'Die Datei ist unverändert richtig'
        Assert-Wahr $E.Text.Contains('Liegt bereits') 'Hinweis "liegt bereits in Ausgang" wird angezeigt'
        Assert-Wahr $E.Text.Contains('schon einmal konvertiert') 'Hinweis "schon einmal konvertiert" wird angezeigt'
        Assert-Wahr (-not $E.Text.Contains('liegen noch')) 'Die vorhandene Datei gilt nicht als ältere Datei'
        Assert-Gleich (Get-Namen $O 'Archiv').Count 2 'Beide Originale liegen im Archiv'
        Assert-Gleich (Get-Namen $O 'Eingang') @() 'Eingang ist leer'
    }

    Invoke-Test 'Ergebnis aus dem Ausgang wieder in den Eingang gelegt' {
        $O = New-Testordner 'zurueck'
        Set-Datei (Join-Path $O 'Eingang\a.xml') $Neu
        Invoke-Konvertierung $O | Out-Null
        Copy-Item -LiteralPath (Join-Path $O 'Ausgang\a.xml') -Destination (Join-Path $O 'Eingang\a.xml')
        $E = Invoke-Konvertierung $O
        Assert-Gleich $E.Code 0 'Exit-Code ist 0'
        Assert-Gleich (Get-Namen $O 'Ausgang') @('a.xml') 'Im Ausgang entsteht kein Doppel'
        Assert-Wahr $E.Text.Contains('Liegt bereits') 'Hinweis wird angezeigt'
    }

    Invoke-Test 'Am Ende wird nur wiederholt, was zu einer geschriebenen Datei gehört' {
        $O = New-Testordner 'ende'
        New-Item -ItemType Directory -Path (Join-Path $O 'Ausgang') | Out-Null
        # a.xml: Name vergeben, anderer Inhalt -> wird mit Datum geschrieben -> am Ende nennen
        Set-Datei (Join-Path $O 'Ausgang\a.xml') 'aelteres Ergebnis'
        Set-Datei (Join-Path $O 'Eingang\a.xml') $Neu
        # b.xml: liegt schon mit gleichem Inhalt im Ausgang -> nichts geschrieben -> nicht nennen
        Copy-Item -LiteralPath $BeispielSoll -Destination (Join-Path $O 'Ausgang\b.xml')
        Set-Datei (Join-Path $O 'Eingang\b.xml') $Neu
        # kaputt.xml: Fehler -> nichts geschrieben -> nicht nennen
        Set-Datei (Join-Path $O 'Eingang\kaputt.xml') 'kaputt<'
        $E = Invoke-Konvertierung $O
        $Ende = $E.Text.Substring($E.Text.IndexOf('Fertig:'))
        Assert-Wahr $Ende.Contains('2 Datei(en) konvertiert, 1 Fehler') 'Zählzeile stimmt'
        Assert-Wahr $Ende.Contains('Der Name "a.xml" war in "Ausgang" schon vergeben') 'Angehängtes Datum wird am Ende wiederholt'
        Assert-Wahr ($Ende -match 'a-\d{4}-\d{2}-\d{2}-\d{6}\.xml') 'Der neue Dateiname wird am Ende genannt'
        Assert-Wahr (-not $Ende.Contains('b.xml')) 'Die schon vorhandene Datei wird am Ende nicht wiederholt'
        Assert-Wahr (-not $Ende.Contains('kaputt.xml')) 'Der Fehler wird am Ende nicht wiederholt'
    }

    Invoke-Test 'Schon einmal konvertiert: am Ende nur, wenn wieder geschrieben wurde' {
        $O = New-Testordner 'wiederholt'
        Set-Datei (Join-Path $O 'Eingang\a.xml') $Neu
        Invoke-Konvertierung $O | Out-Null
        # Ausgang wurde geleert, dieselbe Datei kommt noch einmal
        Remove-Item -LiteralPath (Join-Path $O 'Ausgang\a.xml') -Confirm:$false
        Set-Datei (Join-Path $O 'Eingang\a.xml') $Neu
        $E2 = Invoke-Konvertierung $O
        $Ende2 = $E2.Text.Substring($E2.Text.IndexOf('Fertig:'))
        Assert-Wahr $Ende2.Contains('"a.xml" wurde schon einmal konvertiert und jetzt erneut') 'Mit neuer Datei: Hinweis steht am Ende'
        # Ausgang nicht geleert, dieselbe Datei kommt ein drittes Mal
        Set-Datei (Join-Path $O 'Eingang\a.xml') $Neu
        $E3 = Invoke-Konvertierung $O
        $Ende3 = $E3.Text.Substring($E3.Text.IndexOf('Fertig:'))
        Assert-Wahr $E3.Text.Contains('schon einmal konvertiert') 'Ohne neue Datei: Hinweis steht bei der Datei'
        $ImArchiv = @(Get-Namen $O 'Archiv' | Where-Object { $_ -ne 'a.xml' })
        Assert-Wahr ($E3.Text -match 'Das Original hei.+ im Archiv: a-\d{4}-\d{2}-\d{2}-\d{6}(-\d+)?\.xml') 'Der Name im Archiv wird genannt'
        Assert-Wahr (@($ImArchiv | Where-Object { $E3.Text.Contains($_) }).Count -eq 1) 'Der genannte Name liegt wirklich im Archiv'
        Assert-Wahr (-not $Ende3.Contains('a.xml')) 'Ohne neue Datei: am Ende steht nichts dazu'
    }

    Invoke-Test 'Platzhalter .gitkeep in den Ordnern stören nicht' {
        $O = New-Testordner 'platzhalter'
        foreach ($Unterordner in 'Eingang', 'Ausgang', 'Archiv') {
            New-Item -ItemType Directory -Force -Path (Join-Path $O $Unterordner) | Out-Null
            Set-Datei (Join-Path $O ($Unterordner + '\.gitkeep')) ''
        }
        Set-Datei (Join-Path $O 'Eingang\a.xml') $Neu
        $E = Invoke-Konvertierung $O
        Assert-Gleich $E.Code 0 'Exit-Code ist 0'
        Assert-Wahr $E.Text.Contains('1 Datei(en) konvertiert, 0 Fehler') 'Nur die XML-Datei wird verarbeitet'
        Assert-Wahr (-not $E.Text.Contains('liegen noch')) 'Der Platzhalter im Ausgang gilt nicht als ältere Datei'
        Assert-Gleich (Get-Namen $O 'Eingang') @('.gitkeep') 'Platzhalter bleibt im Eingang'
        Assert-Gleich (Get-Namen $O 'Ausgang') @('.gitkeep', 'a.xml') 'Platzhalter bleibt im Ausgang'
        Assert-Gleich (Get-Namen $O 'Archiv') @('.gitkeep', 'a.xml') 'Platzhalter bleibt im Archiv'
    }

    Invoke-Test 'Warnung vor älteren Dateien im Ausgang' {
        $O = New-Testordner 'aeltere'
        Set-Datei (Join-Path $O 'Eingang\gestern.xml') $Neu
        $E1 = Invoke-Konvertierung $O
        Set-Datei (Join-Path $O 'Eingang\heute.xml') $Neu.Replace('Mustermann', 'Anderer')
        $E2 = Invoke-Konvertierung $O
        Assert-Wahr (-not $E1.Text.Contains('liegen noch')) 'Erster Lauf: keine Warnung'
        Assert-Wahr $E2.Text.Contains('liegen noch 1 ') 'Zweiter Lauf: Warnung vor einer älteren Datei'
        Assert-Wahr $E2.Text.Contains('1 Datei(en) konvertiert, 0 Fehler') 'Zweiter Lauf: Zusammenfassung stimmt'
    }

    Invoke-Test 'Keine Warnung vor älteren Dateien, wenn nichts konvertiert wurde' {
        $O = New-Testordner 'aelterefehler'
        New-Item -ItemType Directory -Path (Join-Path $O 'Ausgang') | Out-Null
        Set-Datei (Join-Path $O 'Ausgang\alt.xml') 'aelteres Ergebnis'
        Set-Datei (Join-Path $O 'Eingang\kaputt.xml') 'kaputt<'
        $E = Invoke-Konvertierung $O
        Assert-Gleich $E.Code 1 'Exit-Code ist 1'
        Assert-Wahr (-not $E.Text.Contains('liegen noch')) 'Keine Warnung'
    }

    Invoke-Test 'Schreiben in den Ausgang schlägt fehl' {
        $O = New-Testordner 'schreibfehler'
        # "Ausgang" ist hier eine Datei statt eines Ordners, Schreiben ist also unmöglich
        Set-Datei (Join-Path $O 'Ausgang') 'kein Ordner'
        Set-Datei (Join-Path $O 'Eingang\a.xml') $ZweiBerichte
        $E = Invoke-Konvertierung $O
        Assert-Gleich $E.Code 1 'Exit-Code ist 1'
        Assert-Wahr $E.Text.Contains('konnte nicht in "Ausgang" geschrieben werden') 'Fehlermeldung wird angezeigt'
        Assert-Gleich (Get-Namen $O 'Eingang') @('a.xml') 'Original bleibt im Eingang'
        Assert-Gleich (Get-Namen $O 'Archiv') @() 'Nichts wurde archiviert'
    }

    Invoke-Test 'Start über Konvertieren.bat' {
        $O = New-Testordner 'starter'
        Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'Konvertieren.bat') -Destination $O
        Set-Datei (Join-Path $O 'Eingang\a.xml') $Neu
        $Ausgabe = ('' | & cmd.exe /c (Join-Path $O 'Konvertieren.bat') | Out-String)
        Assert-Wahr $Ausgabe.Contains('1 Datei(en) konvertiert, 0 Fehler') 'Konvertierung lief durch'
        Assert-Wahr (Test-GleicheDatei (Join-Path $O 'Ausgang\a.xml') $BeispielSoll) 'Ergebnis ist wie erwartet'
    }

    Invoke-Test 'Gleicher Ergebnisname innerhalb eines Durchlaufs' {
        $O = New-Testordner 'kollision'
        Set-Datei (Join-Path $O 'Eingang\a.xml') $ZweiBerichte
        Set-Datei (Join-Path $O 'Eingang\a_Bericht1.xml') $Neu.Replace('Mustermann', 'Anderer')
        $E = Invoke-Konvertierung $O
        Assert-Gleich $E.Code 0 'Exit-Code ist 0'
        Assert-Gleich (Get-Namen $O 'Eingang') @() 'Eingang ist leer'
        Assert-Gleich (Get-Namen $O 'Ausgang').Count 3 'Im Ausgang liegen drei Dateien'
        Assert-Wahr (Get-Text (Join-Path $O 'Ausgang\a_Bericht1.xml')).Contains('Mustermann') 'Das erste Ergebnis ist nicht überschrieben'
        Assert-Wahr $E.Text.Contains('ACHTUNG') 'Gelber Hinweis wird angezeigt'
    }

    Invoke-Test 'Datei im alten Format mit schon vorhandenem Namen' {
        $O = New-Testordner 'altdoppelt'
        New-Item -ItemType Directory -Path (Join-Path $O 'Ausgang') | Out-Null
        Set-Datei (Join-Path $O 'Ausgang\alt.xml') 'aelteres Ergebnis'
        Copy-Item -LiteralPath $BeispielSoll -Destination (Join-Path $O 'Eingang\alt.xml')
        $E = Invoke-Konvertierung $O
        Assert-Gleich $E.Code 0 'Exit-Code ist 0'
        Assert-Gleich (Get-Namen $O 'Ausgang').Count 2 'Im Ausgang liegen zwei Dateien'
        Assert-Gleich (Get-Text (Join-Path $O 'Ausgang\alt.xml')) 'aelteres Ergebnis' 'Die ältere Datei ist nicht überschrieben'
        Assert-Wahr $E.Text.Contains('ACHTUNG') 'Gelber Hinweis wird angezeigt'
    }

    Invoke-Test 'Original ist noch geöffnet und lässt sich nicht verschieben' {
        $O = New-Testordner 'offen'
        Set-Datei (Join-Path $O 'Eingang\o.xml') $Neu
        $Sperre = [System.IO.File]::Open((Join-Path $O 'Eingang\o.xml'), 'Open', 'Read', 'Read')
        try {
            $E = Invoke-Konvertierung $O
        }
        finally {
            $Sperre.Close()
        }
        Assert-Gleich $E.Code 0 'Exit-Code ist 0'
        Assert-Wahr $E.Text.Contains('ACHTUNG') 'Hinweis wird angezeigt'
        Assert-Wahr $E.Text.Substring($E.Text.IndexOf('Fertig:')).Contains('Das Original "o.xml" liegt noch im Ordner "Eingang"') 'Hinweis wird am Ende wiederholt'
        Assert-Wahr (Test-GleicheDatei (Join-Path $O 'Ausgang\o.xml') $BeispielSoll) 'Ergebnis ist trotzdem vollständig'
        Assert-Gleich (Get-Namen $O 'Eingang') @('o.xml') 'Original liegt noch im Eingang'
    }

    Invoke-Test 'Datei ist von einem anderen Programm gesperrt' {
        $O = New-Testordner 'gesperrt'
        Set-Datei (Join-Path $O 'Eingang\g.xml') $Neu
        $Sperre = [System.IO.File]::Open((Join-Path $O 'Eingang\g.xml'), 'Open', 'Read', 'None')
        try {
            $E = Invoke-Konvertierung $O
        }
        finally {
            $Sperre.Close()
        }
        Assert-Gleich $E.Code 1 'Exit-Code ist 1'
        Assert-Wahr $E.Text.Contains('konnte nicht gelesen werden') 'Meldung nennt das Leseproblem'
        Assert-Wahr (-not $E.Text.Contains('XML-Datei.')) 'Meldung behauptet nicht, die Datei sei kaputt'
        Assert-Gleich (Get-Namen $O 'Ausgang') @() 'Nichts wurde geschrieben'
    }
}
finally {
    if (Test-Path -LiteralPath $Testwurzel) {
        Remove-Item -LiteralPath $Testwurzel -Recurse -Force -Confirm:$false
    }
}

# ---------------------------------------------------------------------------
# Zusammenfassung
# ---------------------------------------------------------------------------

Write-Host ''
if ($script:Fehlgeschlagen -eq 0) {
    Write-Host ('Alle ' + $script:Bestanden + ' Prüfungen bestanden.') -ForegroundColor Green
    exit 0
}
Write-Host ($script:Fehlgeschlagen.ToString() + ' von ' + ($script:Bestanden + $script:Fehlgeschlagen) + ' Prüfungen fehlgeschlagen.') -ForegroundColor Red
exit 1
