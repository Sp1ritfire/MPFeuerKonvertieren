# Packt das Werkzeug zum Weitergeben in eine ZIP-Datei.
#
# Enthalten ist nur, was die Anwender brauchen: Starter, Skript, Anleitung,
# die leeren Ordner Eingang, Ausgang und Archiv sowie das Beispiel.
# Inhalte der Arbeitsordner (echte Einsatzdaten) kommen NICHT in das Paket.
#
# Start:  powershell -NoProfile -ExecutionPolicy Bypass -File ZipErstellen.ps1

$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------------
# Einstellungen
# ---------------------------------------------------------------------------

# Name der ZIP-Datei und des Ordners, der beim Entpacken entsteht
$Paketname = 'EinsatzberichtKonvertieren'

# Dateien, die in das Paket gehören
$Dateien = @(
    'Konvertieren.bat'
    'Konvertieren.ps1'
    'Vorlage.xml'
    'LIESMICH.txt'
    'Beispiel\Beispiel_Einsatzbericht_neu.xml'
    'Beispiel\Beispiel_Einsatzbericht_erwartet.xml'
)

# Ordner, die leer in das Paket gehören
$LeereOrdner = @(
    'Eingang'
    'Ausgang'
    'Archiv'
)

# ---------------------------------------------------------------------------
# Prüfen
# ---------------------------------------------------------------------------

foreach ($Datei in $Dateien) {
    if (-not (Test-Path -LiteralPath (Join-Path $PSScriptRoot $Datei) -PathType Leaf)) {
        Write-Host ('FEHLER: Die Datei "' + $Datei + '" fehlt. Es wurde kein Paket erstellt.') -ForegroundColor Red
        exit 1
    }
}

# Ohne BOM zeigt Windows PowerShell die Umlaute im Skript falsch an
$Anfang = [System.IO.File]::ReadAllBytes((Join-Path $PSScriptRoot 'Konvertieren.ps1')) | Select-Object -First 3
if (($Anfang -join ',') -ne '239,187,191') {
    Write-Host 'FEHLER: "Konvertieren.ps1" ist nicht als UTF-8 mit BOM gespeichert. Es wurde kein Paket erstellt.' -ForegroundColor Red
    exit 1
}

# ---------------------------------------------------------------------------
# Packen
# ---------------------------------------------------------------------------

Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$Ziel = Join-Path $PSScriptRoot ($Paketname + '.zip')
if (Test-Path -LiteralPath $Ziel) {
    Remove-Item -LiteralPath $Ziel -Force -Confirm:$false
}

$Zip = [System.IO.Compression.ZipFile]::Open($Ziel, 'Create')
try {
    foreach ($Datei in $Dateien) {
        $Eintrag = $Paketname + '/' + $Datei.Replace('\', '/')
        [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($Zip, (Join-Path $PSScriptRoot $Datei), $Eintrag) | Out-Null
        Write-Host ('  ' + $Eintrag)
    }
    foreach ($Ordner in $LeereOrdner) {
        $Eintrag = $Paketname + '/' + $Ordner + '/'
        $Zip.CreateEntry($Eintrag) | Out-Null
        Write-Host ('  ' + $Eintrag + '  (leer)')
    }
}
finally {
    $Zip.Dispose()
}

Write-Host ''
Write-Host ('Fertig: ' + $Paketname + '.zip') -ForegroundColor Green
