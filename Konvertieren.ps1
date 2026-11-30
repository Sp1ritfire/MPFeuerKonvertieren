# Konvertiert XML-Exporte von Einsatzberichten vom neuen in das alte Format.
#
# Ablauf:
#   1. Alle XML-Dateien aus dem Ordner "Eingang" werden gelesen.
#   2. Die konvertierte Datei wird in den Ordner "Ausgang" geschrieben.
#   3. Das Original wird in den Ordner "Archiv" verschoben.
#
# Start: Doppelklick auf "Konvertieren.bat"

$ErrorActionPreference = 'Stop'

Write-Host ''
Write-Host '=============================================' -ForegroundColor White
Write-Host '  F E U E R W E H R   O B E R H A C H I N G  ' -ForegroundColor White
Write-Host '=============================================' -ForegroundColor White
Write-Host ''
Write-Host 'Einsatzbericht konvertieren'
Write-Host ''

# ---------------------------------------------------------------------------
# Einstellungen
# ---------------------------------------------------------------------------

# Felder, die im neuen Format anders heißen (neuer Name = alter Name)
$Umbenennen = @{
    'AL_EINHEITSFUEHRER_NAME'     = 'AL_EINSATZLEITER_NAME'
    'AL_EINHEITSFUEHRER_FUNKTION' = 'AL_EINSATZLEITER_FUNKTION'
}

# Abschnitte, die es im alten Format nicht gibt und die entfernt werden
$Entfernen = @(
    'LIST_G_DOKUMENTATION_EINSATZLEITUNG'
)

$Standardkopf = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'

# ---------------------------------------------------------------------------
# Ordner
# ---------------------------------------------------------------------------

$Eingang = Join-Path $PSScriptRoot 'Eingang'
$Ausgang = Join-Path $PSScriptRoot 'Ausgang'
$Archiv  = Join-Path $PSScriptRoot 'Archiv'

foreach ($Ordner in @($Eingang, $Ausgang, $Archiv)) {
    if (-not (Test-Path -LiteralPath $Ordner)) {
        New-Item -ItemType Directory -Path $Ordner | Out-Null
    }
}

# ---------------------------------------------------------------------------
# Hilfsfunktionen
# ---------------------------------------------------------------------------

# Entfernt einen Abschnitt samt der Einrückung davor, damit keine Leerzeile bleibt.
function Remove-Abschnitt($Knoten) {
    $Davor = $Knoten.PreviousSibling
    if ($Davor -ne $null -and $Davor.NodeType -in @('Whitespace', 'SignificantWhitespace')) {
        $Davor.ParentNode.RemoveChild($Davor) | Out-Null
    }
    $Knoten.ParentNode.RemoveChild($Knoten) | Out-Null
}

# Gibt einem Feld einen anderen Namen, der Inhalt bleibt gleich.
function Rename-Feld($Knoten, $NeuerName) {
    $Neu = $Knoten.OwnerDocument.CreateElement($NeuerName)
    if ($Knoten.IsEmpty) {
        $Neu.IsEmpty = $true
    }
    else {
        # Sorgt dafür, dass ein leeres Feld als <X></X> und nicht als <X/> geschrieben wird
        $Neu.IsEmpty = $false
        while ($Knoten.HasChildNodes) {
            $Neu.AppendChild($Knoten.FirstChild) | Out-Null
        }
    }
    $Knoten.ParentNode.ReplaceChild($Neu, $Knoten) | Out-Null
}

# Rückt einen Einsatzbericht um die Stufe nach links, um die er im neuen Format
# tiefer steht. Geändert wird nur der Leerraum zwischen den Elementen, nie der
# Inhalt eines Feldes.
function Remove-Einrueckung($Bericht) {
    $Davor = $Bericht.PreviousSibling
    if ($Davor -eq $null -or $Davor.NodeType -notin @('Whitespace', 'SignificantWhitespace')) {
        return
    }
    $Einzug = $Davor.Value.Substring($Davor.Value.LastIndexOf("`n") + 1)
    if ($Einzug.Length -eq 0) {
        return
    }
    foreach ($Knoten in @($Bericht.SelectNodes('.//text()'))) {
        if ($Knoten.NodeType -in @('Whitespace', 'SignificantWhitespace')) {
            $Knoten.Value = $Knoten.Value.Replace("`n" + $Einzug, "`n")
        }
    }
}

# Bringt einen einzelnen Einsatzbericht in das alte Format und gibt ihn als Text zurück.
function Convert-Bericht($Bericht, $Kopf) {
    Remove-Einrueckung $Bericht
    foreach ($Name in $Entfernen) {
        foreach ($Knoten in @($Bericht.SelectNodes(".//$Name"))) {
            Remove-Abschnitt $Knoten
        }
    }
    foreach ($AlterName in $Umbenennen.Keys) {
        foreach ($Knoten in @($Bericht.SelectNodes(".//$AlterName"))) {
            Rename-Feld $Knoten $Umbenennen[$AlterName]
        }
    }
    # Leere Abschnitte wie im Original als <X/> schreiben, nicht als <X />
    # Am Ende steht eine Leerzeile, wie in der Datei, die sich importieren lässt
    return $Kopf + "`n" + $Bericht.OuterXml.Replace(' />', '/>') + "`n`n"
}

# Liefert einen freien Pfad in einem Ordner. Gibt es den Namen dort schon,
# werden Datum und Uhrzeit angehängt, damit nichts überschrieben wird.
function Get-FreierPfad($Ordner, $Name) {
    $Ziel = Join-Path $Ordner $Name
    if (Test-Path -LiteralPath $Ziel) {
        $Basis = [System.IO.Path]::GetFileNameWithoutExtension($Name)
        $Endung = [System.IO.Path]::GetExtension($Name)
        $Stempel = Get-Date -Format 'yyyy-MM-dd-HHmmss'
        $Ziel = Join-Path $Ordner ($Basis + '-' + $Stempel + $Endung)
        $Zaehler = 1
        while (Test-Path -LiteralPath $Ziel) {
            $Zaehler++
            $Ziel = Join-Path $Ordner ($Basis + '-' + $Stempel + '-' + $Zaehler + $Endung)
        }
    }
    return $Ziel
}

# Prüft, ob eine vorhandene Datei genau diesen Inhalt hat.
function Test-GleicherInhalt($Pfad, [byte[]]$Inhalt) {
    try {
        if ((Get-Item -LiteralPath $Pfad).Length -ne $Inhalt.Length) {
            return $false
        }
        $Vorhanden = [System.IO.File]::ReadAllBytes($Pfad)
        return [System.Linq.Enumerable]::SequenceEqual([byte[]]$Vorhanden, [byte[]]$Inhalt)
    }
    catch {
        return $false
    }
}

# Vergleicht den Aufbau eines Berichts mit der Vorlage. Liefert die Pfade aller
# Elemente, die im Bericht stehen, in der Vorlage aber nicht vorkommen.
# - Geprüft werden nur die Namen der Elemente, nicht die Inhalte.
# - Elemente, die in der Vorlage stehen, im Bericht aber fehlen, werden nicht
#   gemeldet (sie könnten freiwillig sein).
# - Steht ein Element in der Vorlage ohne Unterelemente, wird sein Inhalt im
#   Bericht nicht weiter geprüft.
function Get-UnbekannteFelder($VorlageKnoten, $BerichtKnoten, $Pfad) {
    $Unbekannt = @()
    $VorlageKinder = @($VorlageKnoten.ChildNodes | Where-Object { $_.NodeType -eq 'Element' })
    $BerichtKinder = @($BerichtKnoten.ChildNodes | Where-Object { $_.NodeType -eq 'Element' })
    foreach ($Kind in $BerichtKinder) {
        $KindPfad = $Pfad + '/' + $Kind.LocalName
        $VorlageKind = @($VorlageKinder | Where-Object { $_.LocalName -eq $Kind.LocalName })
        if ($VorlageKind.Count -eq 0) {
            $Unbekannt += $KindPfad
            continue
        }
        $HatUnterelemente = @($VorlageKind[0].ChildNodes | Where-Object { $_.NodeType -eq 'Element' }).Count -gt 0
        if ($HatUnterelemente) {
            $Unbekannt += @(Get-UnbekannteFelder $VorlageKind[0] $Kind $KindPfad)
        }
    }
    return $Unbekannt
}

# Prüft einen Bericht gegen die Vorlage (ohne Vorlage: keine Prüfung).
function Test-Aufbau($Bericht) {
    if ($VorlageWurzel -eq $null) {
        return @()
    }
    return @(Get-UnbekannteFelder $VorlageWurzel $Bericht 'ILSBY_ESBER' | Select-Object -Unique)
}

# Gibt die unbekannten Felder eines Ergebnisses als gelbe Warnung aus.
function Write-UnbekannteFelder($Unbekannt) {
    if ($Unbekannt.Count -eq 0) {
        return
    }
    Write-Host ('  ACHTUNG: Im Ergebnis stehen ' + $Unbekannt.Count + ' Felder, die es in "Vorlage.xml" nicht gibt:') -ForegroundColor Yellow
    foreach ($Feld in @($Unbekannt | Select-Object -First 10)) {
        Write-Host ('    ' + $Feld) -ForegroundColor Yellow
    }
    if ($Unbekannt.Count -gt 10) {
        Write-Host ('    ... und ' + ($Unbekannt.Count - 10) + ' weitere') -ForegroundColor Yellow
    }
}

# ---------------------------------------------------------------------------
# Verarbeitung
# ---------------------------------------------------------------------------

$OhneBOM = New-Object System.Text.UTF8Encoding($false)
$Dateien = @(Get-ChildItem -LiteralPath $Eingang -File | Where-Object { $_.Extension -eq '.xml' })

if ($Dateien.Count -eq 0) {
    Write-Host 'Im Ordner "Eingang" liegt keine XML-Datei.' -ForegroundColor Yellow
    Write-Host 'Bitte die exportierte Datei dort ablegen und noch einmal starten.'
    exit 0
}

# Vorlage für das alte Format laden. Jedes Ergebnis wird damit verglichen.
$VorlageWurzel = $null
try {
    $Vorlage = New-Object System.Xml.XmlDocument
    $Vorlage.Load((Join-Path $PSScriptRoot 'Vorlage.xml'))
    $VorlageWurzel = $Vorlage.DocumentElement
}
catch {
    Write-Host ''
    Write-Host 'HINWEIS: "Vorlage.xml" fehlt oder ist nicht lesbar.' -ForegroundColor Yellow
    Write-Host 'Der Aufbau der Ergebnisse wird deshalb nicht geprüft.' -ForegroundColor Yellow
}

$Erfolgreich = 0
$Fehler = 0

# Namen der Dateien in "Ausgang", die zu diesem Durchlauf gehören
$Aktuell = @()

# Hinweise, die am Ende wiederholt werden. Regel: Wiederholt wird nur, was man
# sonst leicht übersieht, also wenn eine Datei geschrieben wurde, aber etwas
# daran besonders ist. Was dazu führt, dass KEINE Datei in "Ausgang" entsteht
# (Fehler, liegt schon unverändert dort), fällt beim Importieren von selbst auf.
$Meldungen = @()

foreach ($Datei in $Dateien) {
    Write-Host ''
    Write-Host $Datei.Name
    try {
        $Xml = New-Object System.Xml.XmlDocument
        $Xml.PreserveWhitespace = $true
        try {
            $Xml.Load($Datei.FullName)
        }
        catch {
            if ($_.Exception.GetBaseException() -is [System.Xml.XmlException]) {
                throw 'Die Datei ist keine gültige XML-Datei.'
            }
            throw 'Die Datei konnte nicht gelesen werden. Ist sie noch in einem anderen Programm geöffnet?'
        }

        $Kopf = $Standardkopf
        if ($Xml.FirstChild.NodeType -eq 'XmlDeclaration') {
            $Kopf = $Xml.FirstChild.OuterXml
        }

        $Wurzel = $Xml.DocumentElement

        # Schritt 1: Alle Ergebnisse zuerst nur im Speicher vorbereiten.
        # "Text" leer bedeutet: Datei unverändert übernehmen.
        $Ergebnisse = @()

        if ($Wurzel.Name -eq 'ILSBY_ESBER') {
            # Bereits altes Format: unverändert übernehmen
            $Ergebnisse += @{ Name = $Datei.Name; Text = $null; Unbekannt = @(Test-Aufbau $Wurzel) }
        }
        elseif ($Wurzel.Name -eq 'LIST_ILSBY_ESBER') {
            $Berichte = @($Wurzel.SelectNodes('ILSBY_ESBER'))
            if ($Berichte.Count -eq 0) {
                throw 'Die Datei enthält keinen Einsatzbericht.'
            }

            $Nummer = 0
            foreach ($Bericht in $Berichte) {
                $Nummer++
                $Name = $Datei.Name
                if ($Berichte.Count -gt 1) {
                    # Das alte Format kennt nur einen Bericht je Datei
                    $Name = $Datei.BaseName + '_Bericht' + $Nummer + $Datei.Extension
                }
                $Text = Convert-Bericht $Bericht $Kopf
                # Der Bericht ist jetzt umgebaut und wird mit der Vorlage verglichen
                $Ergebnisse += @{ Name = $Name; Text = $Text; Unbekannt = @(Test-Aufbau $Bericht) }
            }
        }
        else {
            throw ('Unbekannter Aufbau (erstes Element: ' + $Wurzel.Name + ').')
        }

        # Schritt 2: Schreiben. In "Ausgang" wird nie etwas überschrieben:
        # - Liegt dort schon eine Datei mit dem Namen und genau diesem Inhalt,
        #   wird nichts geschrieben (sonst entstünden gleiche Dateien doppelt).
        # - Liegt dort eine Datei mit dem Namen, aber anderem Inhalt, bekommt
        #   die neue Datum und Uhrzeit angehängt.
        # Geht beim Schreiben etwas schief, wird nichts Halbes zurückgelassen.
        $Geschrieben = @()
        try {
            foreach ($Ergebnis in $Ergebnisse) {
                if ($Ergebnis.Text -eq $null) {
                    $Ergebnis.Inhalt = [System.IO.File]::ReadAllBytes($Datei.FullName)
                }
                else {
                    $Ergebnis.Inhalt = $OhneBOM.GetBytes($Ergebnis.Text)
                }

                $Vorhanden = Join-Path $Ausgang $Ergebnis.Name
                if ((Test-Path -LiteralPath $Vorhanden -PathType Leaf) -and (Test-GleicherInhalt $Vorhanden $Ergebnis.Inhalt)) {
                    $Ergebnis.Datei = $Ergebnis.Name
                    $Ergebnis.SchonDa = $true
                    continue
                }

                $Ziel = Get-FreierPfad $Ausgang $Ergebnis.Name
                $Ergebnis.Datei = [System.IO.Path]::GetFileName($Ziel)
                $Ergebnis.SchonDa = $false
                # Schon vor dem Schreiben merken, damit auch eine angefangene Datei aufgeräumt wird
                $Geschrieben += $Ziel
                [System.IO.File]::WriteAllBytes($Ziel, $Ergebnis.Inhalt)
            }
        }
        catch {
            foreach ($Ziel in $Geschrieben) {
                Remove-Item -LiteralPath $Ziel -Force -ErrorAction SilentlyContinue
            }
            throw ('Die Datei "' + $Ergebnis.Name + '" konnte nicht in "Ausgang" geschrieben werden. Ist sie noch in einem anderen Programm geöffnet?')
        }

        foreach ($Ergebnis in $Ergebnisse) {
            $Aktuell += $Ergebnis.Datei
            if ($Ergebnis.SchonDa) {
                Write-Host ('  Liegt bereits unverändert in "Ausgang": ' + $Ergebnis.Datei) -ForegroundColor Yellow
                Write-UnbekannteFelder $Ergebnis.Unbekannt
                continue
            }
            if ($Ergebnis.Text -eq $null) {
                Write-Host '  Ist bereits im alten Format, wurde unverändert übernommen.' -ForegroundColor Yellow
            }
            else {
                Write-Host ('  Konvertiert: Ausgang\' + $Ergebnis.Datei) -ForegroundColor Green
            }
            if ($Ergebnis.Datei -ne $Ergebnis.Name) {
                Write-Host ('  ACHTUNG: In "Ausgang" liegt schon eine Datei "' + $Ergebnis.Name + '".') -ForegroundColor Yellow
                Write-Host ('  Sie wurde nicht überschrieben. Die neue Datei heißt: ' + $Ergebnis.Datei) -ForegroundColor Yellow
                $Meldungen += ('Der Name "' + $Ergebnis.Name + '" war in "Ausgang" schon vergeben. Die neue Datei heißt: ' + $Ergebnis.Datei)
            }
            if ($Ergebnis.Unbekannt.Count -gt 0) {
                Write-UnbekannteFelder $Ergebnis.Unbekannt
                $Meldungen += ('In "' + $Ergebnis.Datei + '" stehen ' + $Ergebnis.Unbekannt.Count + ' Felder, die es in der Vorlage nicht gibt (siehe oben).')
            }
        }
        $Erfolgreich++

        # Schritt 3: Original ins Archiv verschieben.
        try {
            $ArchivZiel = Get-FreierPfad $Archiv $Datei.Name
            Move-Item -LiteralPath $Datei.FullName -Destination $ArchivZiel
            Write-Host '  Original wurde ins Archiv verschoben.'
            if ([System.IO.Path]::GetFileName($ArchivZiel) -ne $Datei.Name) {
                Write-Host '  HINWEIS: Eine Datei mit diesem Namen wurde schon einmal konvertiert.' -ForegroundColor Yellow
                Write-Host ('  Das Original heißt im Archiv: ' + [System.IO.Path]::GetFileName($ArchivZiel)) -ForegroundColor Yellow
                if ($Geschrieben.Count -gt 0) {
                    $Meldungen += ('"' + $Datei.Name + '" wurde schon einmal konvertiert und jetzt erneut nach "Ausgang" geschrieben.')
                }
            }
        }
        catch {
            Write-Host '  ACHTUNG: Das Original konnte nicht ins Archiv verschoben werden.' -ForegroundColor Yellow
            Write-Host '  Ist die Datei noch in einem anderen Programm geöffnet?' -ForegroundColor Yellow
            Write-Host '  Bitte von Hand aus dem Ordner "Eingang" entfernen.' -ForegroundColor Yellow
            $Meldungen += ('Das Original "' + $Datei.Name + '" liegt noch im Ordner "Eingang".')
        }
    }
    catch {
        Write-Host ('  FEHLER: ' + $_.Exception.GetBaseException().Message) -ForegroundColor Red
        Write-Host '  Die Datei bleibt im Ordner "Eingang".' -ForegroundColor Red
        $Fehler++
    }
}

Write-Host ''
Write-Host ('Fertig: ' + $Erfolgreich + ' Datei(en) konvertiert, ' + $Fehler + ' Fehler.')
foreach ($Meldung in $Meldungen) {
    Write-Host ('ACHTUNG: ' + $Meldung) -ForegroundColor Yellow
}

# Warnen, wenn in "Ausgang" noch Dateien aus früheren Durchläufen liegen
$Aeltere = @(Get-ChildItem -LiteralPath $Ausgang -File | Where-Object { $_.Extension -eq '.xml' -and $Aktuell -notcontains $_.Name })
if ($Aeltere.Count -gt 0 -and $Erfolgreich -gt 0) {
    Write-Host ('ACHTUNG: In "Ausgang" liegen noch ' + $Aeltere.Count + ' ältere Datei(en) aus früheren Durchläufen.') -ForegroundColor Yellow
    Write-Host 'Bitte nur die oben genannten importieren und "Ausgang" danach leeren.' -ForegroundColor Yellow
}

if ($Fehler -gt 0) {
    exit 1
}
