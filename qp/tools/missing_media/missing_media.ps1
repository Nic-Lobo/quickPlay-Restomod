<#
  missing_media.ps1 - QuickPlay tool: which games of a list have which media?

  Usage (from QuickPlay, missing_media.bat):
    missing_media.ps1 -List "<list folder>" -Media "<screenshot folder>"
  -List  : folder with the ROMData.dat (QuickPlay: %ROMDATADIR%)
  -Media : one media folder of the set, eg snaps (QuickPlay: %MEDIADIR:Screenshots%);
           the media types are one level above it (snaps, boxes, carts ...)

  Shows a summary per media type. On request (question Y/N) also writes a CSV
  (separator ;) to the subfolder results next to this script and opens it.
  One row per game, one column per media type: have = present, miss = missing.
  The media types are the folder names of tools\media_type_mapping.csv or, if saved there,
  of QuickPlay: Utilities -> Media Folders (<QuickPlay>\dats\MediaFolders.ini), and the
  ExtraFolders= in the section [MissingMedia] of that file.
  Matching as in QuickPlay: file name (without extension) = MAME name, else the
  name inside the zip, else the ROM file name. The extension of the media file
  does not matter.
#>
param(
    [string]$List = '',
    [string]$Media = ''
)

$ErrorActionPreference = 'Stop'

$Latin1    = [System.Text.Encoding]::GetEncoding(28591)
$Separator = [char]0xAC   # QuickPlay field separator
$ScriptDir = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Definition }

function Stop-WithError([string]$Text) { Write-Host $Text -ForegroundColor Red; exit 1 }

function Read-MediaFolders([string]$Csv, [string]$Ini) {
    # media type -> folder name: tools\media_type_mapping.csv (ES_type;QP_type), then what was chosen
    # in QuickPlay: dats\MediaFolders.ini [MediaFolders]
    $r = [ordered]@{}
    if (Test-Path -LiteralPath $Csv) {
        foreach ($z in (Import-Csv -LiteralPath $Csv -Delimiter ';' -Encoding UTF8)) {
            $key = ("" + $z.ES_type).Trim()
            if ($key -and -not $key.StartsWith('#') -and -not $r.Contains($key)) { $r[$key] = ("" + $z.QP_type).Trim() }
        }
    }
    if (Test-Path -LiteralPath $Ini) {
        $section = ''
        foreach ($line in [System.IO.File]::ReadAllLines($Ini, [System.Text.Encoding]::Default)) {
            $t = $line.Trim()
            if ($t -eq '' -or $t.StartsWith(';')) { continue }
            if ($t -match '^\[(.+)\]$') { $section = $Matches[1]; continue }
            $p = $t.IndexOf('=')
            if ($p -lt 1) { continue }
            $key = $t.Substring(0, $p).Trim(); $value = $t.Substring($p + 1).Trim()
            if ($section -ieq 'MediaFolders') { $r[$key] = $value }
            if ($section -ieq 'MissingMedia' -and $key -ieq 'ExtraFolders') { $script:ExtraFolders = $value }
        }
    }
    return $r
}

function Find-MediaFile {
    # dats\MediaFolders.ini: QuickPlay folder above this script, else QPDir= in tools\paths.ini
    $d = $ScriptDir
    while ($d) {
        if (Test-Path -LiteralPath (Join-Path $d 'dats\systems.dat')) { return (Join-Path $d 'dats\MediaFolders.ini') }
        $d = Split-Path $d -Parent
    }
    $f = Join-Path (Split-Path $ScriptDir -Parent) 'paths.ini'
    if (Test-Path -LiteralPath $f) {
        foreach ($line in [System.IO.File]::ReadAllLines($f, [System.Text.Encoding]::Default)) {
            if ($line -match '^\s*QPDir\s*=\s*(.+?)\s*$') { return (Join-Path $Matches[1] 'dats\MediaFolders.ini') }
        }
    }
    return ''
}

if (-not $List -or -not $Media) { Stop-WithError 'Please start it as a QuickPlay tool (parameters: "%ROMDATADIR%" "%MEDIADIR:Screenshots%").' }
$Dat = Join-Path $List 'ROMData.dat'
if (-not (Test-Path -LiteralPath $Dat)) { Stop-WithError "No ROMData.dat in: $List" }
if (-not (Test-Path -LiteralPath $Media)) { Stop-WithError "Media folder not found: $Media" }
$Base = (Get-Item -LiteralPath (Join-Path $Media '..')).FullName

# columns = folder names of the media types
$MediaFile = Find-MediaFile
if (-not $MediaFile) { Stop-WithError 'QuickPlay folder not found - set QPDir= in tools\paths.ini' }
$ExtraFolders = ''
$MediaCsv = Join-Path (Split-Path $ScriptDir -Parent) 'media_type_mapping.csv'
$MediaFolders = Read-MediaFolders $MediaCsv $MediaFile
$Types = @(@($MediaFolders.Values) + @($ExtraFolders -split ';') | ForEach-Object { $_.Trim() } | Where-Object { $_ } | Sort-Object -Unique)
if ($Types.Count -eq 0) { Stop-WithError "No media folders - check $MediaCsv and in QuickPlay: Utilities -> Media Folders" }

Write-Host "List  : $List"
Write-Host "Media : $Base"
Write-Host ''

# ---------- games from the ROMData.dat ----------
function Get-NameWithoutExtension([string]$p) {
    try { return [System.IO.Path]::GetFileNameWithoutExtension($p) }
    catch { $n = ($p -split '[\\/]')[-1]; $i = $n.LastIndexOf('.'); if ($i -gt 0) { return $n.Substring(0, $i) } else { return $n } }
}
$Games = New-Object System.Collections.Generic.List[object]
foreach ($line in [System.IO.File]::ReadAllLines($Dat, $Latin1)) {
    $f = $line.Split($Separator)
    if ($f.Count -lt 6 -or -not $f[4].Trim()) { continue }        # header line etc.
    $key = $f[1].Trim()                                             # MAME name
    if (-not $key -and $f[3].Trim()) { $key = Get-NameWithoutExtension $f[3].Trim() }   # name inside the zip
    if (-not $key) { $key = Get-NameWithoutExtension $f[4].Trim() }  # ROM file
    $Games.Add([pscustomobject]@{ Name = $f[0]; Key = $key })
}
if ($Games.Count -eq 0) { Stop-WithError "No games in: $Dat" }

# ---------- media present per type ----------
$Present = @{}
$FolderExists = @{}
foreach ($t in $Types) {
    $set = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    $p = Join-Path $Base $t
    $FolderExists[$t] = Test-Path -LiteralPath $p -PathType Container
    if ($FolderExists[$t]) {
        Get-ChildItem -LiteralPath $p -File -Force -ErrorAction SilentlyContinue | ForEach-Object { [void]$set.Add($_.BaseName) }
    }
    $Present[$t] = $set
}

# ---------- table ----------
$Rows = foreach ($g in $Games) {
    $r = [ordered]@{ game = $g.Name; file = $g.Key }
    $missing = 0
    foreach ($t in $Types) {
        if ($Present[$t].Contains($g.Key)) { $r[$t] = 'have' } else { $r[$t] = 'miss'; $missing++ }
    }
    $r['missing'] = $missing
    [pscustomobject]$r
}

# ---------- summary ----------
Write-Host ("{0} games" -f $Games.Count)
foreach ($t in $Types) {
    if (-not $FolderExists[$t]) { Write-Host ("  {0,-11} folder missing" -f $t) -ForegroundColor DarkGray; continue }
    $have = @($Rows | Where-Object { $_.$t -eq 'have' }).Count
    $colour = if ($have -eq $Games.Count) { 'Green' } elseif ($have -eq 0) { 'Red' } else { 'Yellow' }
    Write-Host ("  {0,-11} {1,5} of {2} present" -f $t, $have, $Games.Count) -ForegroundColor $colour
}

# ---------- write and open the CSV (on request) ----------
Write-Host ''
$answer = Read-Host 'Create and open a CSV file with all games? (Y/N)'
if ($answer -notmatch '^(?i)y') { Write-Host 'No CSV created.'; exit 0 }

$parts = @(($List.TrimEnd('\') -split '\\') | Where-Object { $_ })
$name = ($parts | Select-Object -Last 2) -join ' - '
$name = ($name -replace '[\\/:*?"<>|]', '_')
$ResultDir = Join-Path $ScriptDir 'results'
if (-not (Test-Path -LiteralPath $ResultDir)) { New-Item -ItemType Directory -Path $ResultDir | Out-Null }
$Csv = Join-Path $ResultDir ("missing_media - {0}.csv" -f $name)
try {
    $Rows | Export-Csv -LiteralPath $Csv -Delimiter ';' -NoTypeInformation -Encoding UTF8
} catch {
    # eg still open in Excel: save under a new name
    $Csv = Join-Path $ResultDir ("missing_media - {0} - {1}.csv" -f $name, (Get-Date -Format 'yyyyMMdd_HHmmss'))
    $Rows | Export-Csv -LiteralPath $Csv -Delimiter ';' -NoTypeInformation -Encoding UTF8
}
Write-Host ''
Write-Host "Result: $Csv" -ForegroundColor Cyan
Invoke-Item -LiteralPath $Csv
