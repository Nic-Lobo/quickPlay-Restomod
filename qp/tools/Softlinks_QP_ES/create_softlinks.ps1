<#
  create_softlinks.ps1
  Connects QuickPlay ROM and media folders with EmulationStation (ES-DE) through folder links.

  Input: systems_for_softlinks.txt (in the script folder), one line per QP folder below <QP>\data,
         e.g.  Console\1979 - Mattel Intellivision\No-Intro   (or just the folder name, if unique).
         Empty lines and lines starting with # are ignored.

  For each entry:
    1. Read the ROMData.dat in this folder ONLY: first game line -> emulator -> emulators.ini system=
       -> central table <QP>\dats\system_mapping.csv -> ES short name
    2. ROM folder = folder of the ROM in the first game line; the set (No-Intro, TOSEC, Good ...) is
       detected from the path, softlinks.ini says which sets are skipped
    3. Link ES\ROMs\<short> -> ROM folder (systeminfo.txt is copied into the ROM folder first)
    4. Link ES\downloaded_media\<short>\<type> -> <MediaDir>\<System>\<Set>\<qp type>
       (types and QP folder names as set in QuickPlay with Utilities -> Media Folders
       (<QP>\dats\MediaFolders.ini); missing QP folders are created;
       types without a folder name or without the tick 'Link' are not linked)

  Existing links (junction or /D symlink) are removed and created again (only the link, never the target).
  Folders that are already in ES (QuickPlay uses the ES folders) are skipped, nothing is changed.
  Empty ES folders are deleted, non-empty ones are renamed to <name>_old and reported.

  Paths: ESDir, MediaDir (and optionally QPDir) are set in paths.ini in the tools root folder
         (the folder above this script); the parameters -ESDir / -MediaDir / -QPDir take precedence.

  The default is a TEST RUN. With -Run the changes are made.
  -AnalyseAll: writes softlinks_analysis.csv for ALL ROMData.dat below <QP>\data (helps to fill the list).
  -Symlink: real symlinks (/D) instead of junctions (/J) - needs administrator rights.
  -Folder "<entry>": only this one QP folder instead of the list (e.g. from QuickPlay with %ROMDATA%).
  -Ask: after the test run, ask whether to carry it out (for the start from QuickPlay;
        QuickPlay may keep running, ES-DE may not).
  -UnknownFolders Ask|Skip: what to do if the media folder of a system has only folders that are
        not set in Media Folders; the default is set below.
#>
[CmdletBinding()]
param(
    [string]$QPDir = '',
    [string]$ESDir = '',
    [string]$MediaDir = '',
    [string]$List = '',
    [string]$Mapping = '',
    [switch]$Run,
    [switch]$AnalyseAll,
    [switch]$Symlink,
    [string]$Folder = '',
    [switch]$Ask,
    # only unknown folders in the media folder of a system: 'Ask' = report and ask, 'Skip' = report and skip
    [ValidateSet('Ask', 'Skip')][string]$UnknownFolders = 'Ask'
)

$ErrorActionPreference = 'Stop'
$ScriptDir = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Definition }
if (-not $List)    { $List    = Join-Path $ScriptDir 'systems_for_softlinks.txt' }
function Read-ToolPaths([string]$Dir) {
    # [Paths] from paths.ini in the tools root folder (parent of this script's folder), else next to the script
    $r = @{}
    foreach ($d in @((Split-Path $Dir -Parent), $Dir)) {
        if (-not $d) { continue }
        $f = Join-Path $d 'paths.ini'
        if (Test-Path -LiteralPath $f) {
            foreach ($line in [System.IO.File]::ReadAllLines($f, [System.Text.Encoding]::Default)) {
                if ($line -match '^\s*([A-Za-z]+)\s*=\s*(.*?)\s*$') { $r[$Matches[1].ToLower()] = $Matches[2].TrimEnd('\') }
            }
            $r['_file'] = $f
            break
        }
    }
    return $r
}
function Read-MediaFolders([string]$Ini) {
    # dats\MediaFolders.ini: [CurrentMediaFolders] media type = folder name;
    # [Frontend ES-DE] media type = folder name in ES-DE -> $ESNames;
    # [Link] media type = 0 -> $NotLinked
    $r = [ordered]@{}
    if (Test-Path -LiteralPath $Ini) {
        $section = ''
        foreach ($line in [System.IO.File]::ReadAllLines($Ini, [System.Text.Encoding]::Default)) {
            $t = $line.Trim()
            if ($t -eq '' -or $t.StartsWith(';')) { continue }
            if ($t -match '^\[(.+)\]$') { $section = $Matches[1]; continue }
            $p = $t.IndexOf('=')
            if ($p -lt 1) { continue }
            $key = $t.Substring(0, $p).Trim(); $value = $t.Substring($p + 1).Trim()
            if ($section -ieq 'CurrentMediaFolders') { $r[$key] = $value }
            if ($section -ieq 'Frontend ES-DE') { $script:ESNames[$key] = $value }
            if ($section -ieq 'Link' -and $value -eq '0') { $script:NotLinked += $key }
        }
    }
    return $r
}
function Read-RomSets([string]$Ini) {
    # softlinks.ini: [ROMSets] name = 1 (linked) or 0 (skipped); the longest name first
    $r = @()
    $section = ''
    foreach ($line in [System.IO.File]::ReadAllLines($Ini, [System.Text.Encoding]::Default)) {
        $t = $line.Trim()
        if ($t -eq '' -or $t.StartsWith(';')) { continue }
        if ($t -match '^\[(.+)\]$') { $section = $Matches[1]; continue }
        $p = $t.IndexOf('=')
        if ($p -lt 1 -or $section -ine 'ROMSets') { continue }
        $name = $t.Substring(0, $p).Trim()
        if (Normal $name) { $r += [pscustomobject]@{ Name = $name; Key = (Normal $name); Skip = ($t.Substring($p + 1).Trim() -eq '0') } }
    }
    return @($r | Sort-Object { $_.Key.Length } -Descending)
}
function Normal([string]$t) { ($t -replace '[^A-Za-z0-9]', '').ToLower() }
$ToolPaths = Read-ToolPaths $ScriptDir
if (-not $ESDir)    { $ESDir    = $ToolPaths['esdir'] }
if (-not $MediaDir) { $MediaDir = $ToolPaths['mediadir'] }
# QP folder: if the script folder is inside the QuickPlay folder (directly or below tools\), use that one
if (-not $QPDir) {
    $parent = Split-Path $ScriptDir -Parent
    $grandParent = Split-Path $parent -Parent
    if     (Test-Path -LiteralPath (Join-Path $parent 'dats\emulators.ini'))      { $QPDir = $parent }
    elseif ($grandParent -and (Test-Path -LiteralPath (Join-Path $grandParent 'dats\emulators.ini'))) { $QPDir = $grandParent }
    else   { $QPDir = $ToolPaths['qpdir'] }
}
if (-not $Mapping) {
    # central table <QuickPlay>\dats\system_mapping.csv; until 4.8.0 beta 2 in the tools
    # folder, the old separate file only if both are missing
    if ($QPDir) { $Mapping = Join-Path $QPDir 'dats\system_mapping.csv' }
    if (-not $Mapping -or -not (Test-Path -LiteralPath $Mapping)) { $Mapping = Join-Path (Split-Path $ScriptDir -Parent) 'system_mapping.csv' }
    if (-not (Test-Path -LiteralPath $Mapping)) { $Mapping = Join-Path $ScriptDir 'system_name_mapping.csv' }
}

$Stamp   = Get-Date -Format 'yyyyMMdd_HHmmss'
$Mode    = if ($Run) { 'RUN' } else { 'TEST' }
$LogFile = Join-Path $ScriptDir ("softlinks_{0}_{1}.log" -f $Stamp, $Mode)
$Log     = New-Object System.Collections.Generic.List[string]

function Log([string]$Text, [string]$Colour = 'Gray') { Write-Host $Text -ForegroundColor $Colour; $Log.Add($Text) }
function Save-Log { [System.IO.File]::WriteAllLines($LogFile, $Log, [System.Text.Encoding]::UTF8) }
function Stop-Script([string]$t) { Log "`nCANCELLED: $t" 'Red'; Save-Log; Write-Host "Log: $LogFile" -ForegroundColor Cyan; exit 1 }

# ES media: ES-DE type -> QP media type, see Read-MediaFolders (below, after loading the basics)
$MediaTypes = [ordered]@{}

$Latin1 = [System.Text.Encoding]::GetEncoding(28591)
$Separator = [char]0xAC   # QP field separator

Log "=== Softlinks QP <-> ES - $Mode - $(Get-Date) ===" 'Cyan'

# ---------- load the basics ----------
if (-not $QPDir)    { Stop-Script "QuickPlay folder not found - set QPDir= in tools\paths.ini" }
if (-not $ESDir)    { Stop-Script "ES-DE folder missing - set ESDir= in tools\paths.ini" }
if (-not $MediaDir) { Stop-Script "media folder missing - set MediaDir= in tools\paths.ini" }
# media types, without the empty folder names and the ones that are not to be linked
$MediaFile = Join-Path $QPDir 'dats\MediaFolders.ini'
$NotLinked = @()
$ESNames = @{}
$MediaFolders = Read-MediaFolders $MediaFile
foreach ($type in $MediaFolders.Keys) {
    if ($MediaFolders[$type] -and $ESNames[$type] -and $NotLinked -notcontains $type) { $MediaTypes[$ESNames[$type]] = $MediaFolders[$type] }
}
$NotLinked = @($NotLinked | ForEach-Object { $ESNames[$_] } | Where-Object { $_ })   # from here on: ES names
if ($MediaTypes.Count -eq 0) { Stop-Script "no media folders to link ($MediaFile) - start QuickPlay once and check Utilities -> Media Folders" }
$DataDir = Join-Path $QPDir 'data'
$EmuIni  = Join-Path $QPDir 'dats\emulators.ini'
$SetsIni = Join-Path $ScriptDir 'softlinks.ini'
if (-not (Test-Path -LiteralPath $SetsIni)) { Stop-Script "missing: $SetsIni - start QuickPlay once, it creates the file" }
$RomSets = @(Read-RomSets $SetsIni)
foreach ($p in $DataDir, $EmuIni, $Mapping) { if (-not (Test-Path -LiteralPath $p)) { Stop-Script "missing: $p" } }

$ESRoms = Join-Path $ESDir 'ROMs'
$ESMedia = Join-Path $ESDir 'ES-DE\downloaded_media'
$ESSettings = Join-Path $ESDir 'ES-DE\settings\es_settings.xml'
if (Test-Path -LiteralPath $ESSettings) {
    $x = [System.IO.File]::ReadAllText($ESSettings)
    if ($x -match 'name="ROMDirectory"\s+value="([^"]+)"')   { $ESRoms  = $matches[1] -replace '/', '\' }
    if ($x -match 'name="MediaDirectory"\s+value="([^"]+)"') { $ESMedia = $matches[1] -replace '/', '\' }
}
Log "QP data     : $DataDir"
Log "ES ROMs     : $ESRoms"
Log "ES media    : $ESMedia"
Log "QP media    : $MediaDir"
Log ("Link type   : {0}" -f $(if ($Symlink) { 'Symlink (/D)' } else { 'Junction (/J)' }))
if (-not (Test-Path -LiteralPath $ESRoms)) { Stop-Script "ES ROM folder missing: $ESRoms" }

# emulator -> system
$EmuSys = @{}
$sec = $null
foreach ($z in [System.IO.File]::ReadAllLines($EmuIni, $Latin1)) {
    if ($z -match '^\s*\[(.+)\]\s*$') { $sec = $matches[1]; continue }
    if ($sec -and $z -match '^\s*system\s*=\s*(.*?)\s*$') { $EmuSys[$sec] = $matches[1] }
}
# QP system -> ES short name
$SysES = @{}
foreach ($z in (Import-Csv -LiteralPath $Mapping -Delimiter ';' -Encoding UTF8)) {
    $n = ("" + $z.QP_name).Trim(); $e = ("" + $z.ES_name).Trim()
    if (-not $n) { $n = ("" + $z.QP_neu).Trim() }   # older column name
    if ($n -and $e) { $SysES[$n] = $e }
}

# ---------- helpers ----------
function Read-Entry([string]$folder) {
    $r = [ordered]@{ Folder = $folder; Game = ''; Emulator = ''; System = ''; ES = ''; RomDir = ''; Set = ''; Problem = ''; Roms = @() }
    $dat = Get-ChildItem -LiteralPath $folder -Filter 'ROMData.dat' -File -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $dat) { $r.Problem = 'no ROMData.dat'; return [pscustomobject]$r }
    $lines = [System.IO.File]::ReadAllLines($dat.FullName, $Latin1)
    $first = $null
    foreach ($z in $lines) {
        $f = $z.Split($Separator)
        if ($f.Count -ge 6 -and $f[4].Trim()) {
            if (-not $first) { $first = $f }
            try { $r.Roms += [System.IO.Path]::GetFileNameWithoutExtension($f[4].Trim()) } catch { }
        }
    }
    if (-not $first) { $r.Problem = 'no game line'; return [pscustomobject]$r }
    $r.Game = $first[0]; $r.Emulator = $first[5]
    $rom = $first[4].Trim()
    try { $r.RomDir = [System.IO.Path]::GetDirectoryName($rom) } catch { $r.Problem = "invalid ROM path: $rom"; return [pscustomobject]$r }
    if (-not $r.RomDir) { $r.RomDir = '' }
    if (-not $EmuSys.ContainsKey($r.Emulator)) { $r.Problem = "emulator '$($r.Emulator)' not in emulators.ini"; return [pscustomobject]$r }
    $r.System = $EmuSys[$r.Emulator]
    if ($SysES.ContainsKey($r.System)) { $r.ES = $SysES[$r.System] } else { $r.Problem = "system '$($r.System)' has no ES name" }
    # sets in the ROM path; a name that was found is removed, so that Non-Merged is not found as Merged too
    $path = Normal $r.RomDir
    $found = @(foreach ($s in $RomSets) { if ($path.Contains($s.Key)) { $s; $path = $path.Replace($s.Key, ' ') } })
    $skip = @($found | Where-Object { $_.Skip })
    if ($skip.Count) { $r.Set = $skip[0].Name; if (-not $r.Problem) { $r.Problem = "set '$($r.Set)' - not linked (softlinks.ini)" } }
    elseif ($found.Count) { $r.Set = $found[0].Name }
    return [pscustomobject]$r
}

function Test-Link([string]$p) {
    $i = Get-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue
    return ($i -and ($i.Attributes -band [IO.FileAttributes]::ReparsePoint))
}
function Get-LinkTarget([string]$p) {
    $i = Get-Item -LiteralPath $p -Force
    $t = @($i.Target)[0]
    if ($t) { $t -replace '^\\\\\?\\', '' } else { '' }
}

# Is the folder in this parent folder (or the parent itself)? Compares only the paths.
function Test-Inside([string]$folder, [string]$parent) {
    try {
        $f = [System.IO.Path]::GetFullPath($folder).TrimEnd('\') + '\'
        $p = [System.IO.Path]::GetFullPath($parent).TrimEnd('\') + '\'
    } catch { return $false }
    return $f.StartsWith($p, [StringComparison]::OrdinalIgnoreCase)
}

# Plans what has to happen at a link location. Result: action + text
function Plan-Link([string]$link, [string]$target) {
    if (-not (Test-Path -LiteralPath $link)) { return @{ A = 'new'; T = 'new' } }
    if (Test-Link $link) {
        $old = Get-LinkTarget $link
        if ($old.TrimEnd('\') -ieq $target.TrimEnd('\')) { return @{ A = 'ok'; T = 'link is already right' } }
        return @{ A = 'replace'; T = "old link -> $old is replaced" }
    }
    $content = @(Get-ChildItem -LiteralPath $link -Force)
    $rest = @($content | Where-Object { $_.Name -ine 'systeminfo.txt' })
    if ($rest.Count -eq 0) { return @{ A = 'delete'; T = 'empty folder is deleted' } }
    return @{ A = 'rename'; T = ("folder NOT empty ({0} entries) -> becomes {1}_old" -f $rest.Count, (Split-Path $link -Leaf)) }
}

function Set-Link([string]$link, [string]$target, $plan) {
    switch ($plan.A) {
        'ok'      { return }
        'replace' { [System.IO.Directory]::Delete($link) }            # removes only the link
        'delete'  {
            $si = Join-Path $link 'systeminfo.txt'
            if (Test-Path -LiteralPath $si) { Remove-Item -LiteralPath $si -Force }
            [System.IO.Directory]::Delete($link)                        # not recursive
        }
        'rename'  {
            $new = $link + '_old'; $n = 1
            while (Test-Path -LiteralPath $new) { $n++; $new = "{0}_old{1}" -f $link, $n }
            Rename-Item -LiteralPath $link -NewName (Split-Path $new -Leaf)
            Log "    renamed: $link -> $new" 'Yellow'
        }
    }
    $parent = Split-Path $link -Parent
    if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    $type = if ($Symlink) { 'SymbolicLink' } else { 'Junction' }
    New-Item -ItemType $type -Path $link -Value $target | Out-Null
}

# find the media folder: choose a set subfolder only if there are several possibilities
# media folders as set in Media Folders, also the ones that are not linked
$MediaNames = @($MediaFolders.Values | Where-Object { $_ })
function Find-Media([string]$system, [string]$romDir) {
    $sysDir = Join-Path $MediaDir $system
    if (-not (Test-Path -LiteralPath $sysDir)) { return @{ Path = ''; Info = "folder missing: $sysDir" } }
    $sub = @(Get-ChildItem -LiteralPath $sysDir -Directory -Force -ErrorAction SilentlyContinue)
    $direct = @($sub | Where-Object { $MediaNames -contains $_.Name })
    $other = @($sub | Where-Object { $MediaNames -notcontains $_.Name })
    # set folder whose name is part of the ROM path (e.g. No-Intro, TOSEC, Gamebase)
    $rp = Normal $romDir
    $ns = Normal $system
    if ($ns) { $rp = $rp.Replace($ns, '') }    # the system name itself does not count as a match
    $matching = @($other | Where-Object { (Normal $_.Name).Length -ge 3 -and $rp.Contains((Normal $_.Name)) } | Sort-Object { $_.Name.Length } -Descending)
    if ($matching.Count -ge 1) { return @{ Path = $matching[0].FullName; Info = "set '$($matching[0].Name)' (matches the ROM path)" } }
    if ($direct.Count -gt 0)   { return @{ Path = $sysDir; Info = 'media directly in the system folder' } }
    # else: only folders with at least one media folder in them are sets
    $sets = @($other | Where-Object { @(Get-ChildItem -LiteralPath $_.FullName -Directory -Force -ErrorAction SilentlyContinue | Where-Object { $MediaNames -contains $_.Name }).Count })
    if ($sets.Count -eq 1)     { return @{ Path = $sets[0].FullName; Info = "only set '$($sets[0].Name)'" } }
    if ($sub.Count -eq 0)      { return @{ Path = $sysDir; Info = 'system folder (media folders are created)' } }
    if ($sets.Count -eq 0)     { return @{ Path = ''; Info = "only unknown folders in ${sysDir}: $(($other | ForEach-Object { $_.Name }) -join ', ')"; Unknown = $other; SysDir = $sysDir } }
    return @{ Path = ''; Info = ("several sets, none matches the ROM path: {0}" -f (($sets | ForEach-Object { $_.Name }) -join ', ')) }
}

# only unknown folders: ask which one is to be used
function Select-Media($m) {
    Log "  Media  : $($m.Info)" 'Yellow'
    Log "           Folders set in QuickPlay (Utilities -> Media Folders): $($MediaNames -join ', ')" 'Yellow'
    Write-Host "    0 = $($m.SysDir)"
    for ($i = 0; $i -lt $m.Unknown.Count; $i++) { Write-Host ("    {0} = {1}" -f ($i + 1), $m.Unknown[$i].FullName) }
    while ($true) {
        $a = ("" + (Read-Host '    Use which folder? Missing media folders are created in it. (number, Enter = skip)')).Trim()
        if ($a -eq '') { return @{ Path = ''; Info = 'skipped by the user' } }
        if ($a -eq '0') { return @{ Path = $m.SysDir; Info = 'chosen by the user' } }
        if ($a -match '^\d{1,4}$' -and [int]$a -le $m.Unknown.Count) { return @{ Path = $m.Unknown[[int]$a - 1].FullName; Info = 'chosen by the user' } }
    }
}

# ---------- analysis of all ROMData.dat (help) ----------
if ($AnalyseAll) {
    Log "`nAnalysing all ROMData.dat below $DataDir ..." 'Cyan'
    $all = Get-ChildItem -LiteralPath $DataDir -Recurse -Filter 'ROMData.dat' -File | ForEach-Object {
        $e = Read-Entry $_.DirectoryName
        $m = if ($e.System) { Find-Media $e.System $e.RomDir } else { @{ Path = ''; Info = '' } }
        [pscustomobject]@{
            Entry = $(if ($_.DirectoryName.Length -gt $DataDir.TrimEnd('\').Length) { $_.DirectoryName.Substring($DataDir.TrimEnd('\').Length + 1) } else { '(data)' }); System = $e.System; ES = $e.ES; Set = $e.Set
            Games = $e.Roms.Count; RomFolder = $e.RomDir; MediaFolder = $m.Path; Media_Info = $m.Info; Note = $e.Problem
        }
    }
    $target = Join-Path $ScriptDir 'softlinks_analysis.csv'
    $all | Export-Csv -LiteralPath $target -Delimiter ';' -NoTypeInformation -Encoding UTF8
    Log ("{0} folders analysed, can be linked: {1}" -f @($all).Count, @($all | Where-Object { -not $_.Note }).Count) 'Green'
    Log "Result: $target"
    Save-Log; exit 0
}

# ---------- read the list (or just the one folder from -Folder) ----------
if ($Folder) {
    $Entries = @($Folder.Trim().Trim('\'))
    Log "`nOnly this folder (parameter -Folder): $($Entries[0])"
} else {
    if (-not (Test-Path -LiteralPath $List)) { Stop-Script "list missing: $List  (tip: create an overview with -AnalyseAll)" }
    $Entries = @([System.IO.File]::ReadAllLines($List) | ForEach-Object { $_.Trim().Trim('\') } | Where-Object { $_ -and -not $_.StartsWith('#') })
    Log ("`nEntries in the list: {0}" -f $Entries.Count)
}

$AllFolders = $null
$Plan = New-Object System.Collections.Generic.List[object]
$ESTaken = @{}

foreach ($line in $Entries) {
    Log "`n### $line" 'Cyan'
    $folderPath = Join-Path $DataDir $line
    if (-not (Test-Path -LiteralPath $folderPath -PathType Container)) {
        if (-not $AllFolders) { $AllFolders = @(Get-ChildItem -LiteralPath $DataDir -Recurse -Directory) }
        $hits = @($AllFolders | Where-Object { $_.Name -ieq $line })
        if ($hits.Count -ne 1) { Log ("  ERROR: folder not found or not unique ({0} matches)" -f $hits.Count) 'Red'; continue }
        $folderPath = $hits[0].FullName
    }
    $e = Read-Entry $folderPath
    Log "  Game/emulator  : $($e.Game) / $($e.Emulator)"
    Log "  System         : $($e.System)  ->  ES: $($e.ES)"
    Log "  ROM folder     : $($e.RomDir)"
    if ($e.Problem) { Log "  SKIPPED: $($e.Problem)" 'Yellow'; continue }
    if (-not (Test-Path -LiteralPath $e.RomDir -PathType Container)) { Log "  SKIPPED: ROM folder does not exist" 'Yellow'; continue }
    if ($ESTaken.ContainsKey($e.ES)) { Log "  SKIPPED: ES system '$($e.ES)' is already used by '$($ESTaken[$e.ES])'" 'Yellow'; continue }
    $ESTaken[$e.ES] = $line

    # ROM link (a folder that is already in ES would be linked to itself)
    if (Test-Inside $e.RomDir $ESRoms) {
        Log "  ROMs   : already in the ES folder, nothing to link" 'Yellow'
    }
    else {
        $romLink = Join-Path $ESRoms $e.ES
        $rp = Plan-Link $romLink $e.RomDir
        Log "  ROMs   : $romLink  ->  $($e.RomDir)   [$($rp.T)]"
        $siSource = $null
        if (Test-Path -LiteralPath (Join-Path $romLink 'systeminfo.txt')) { $siSource = Join-Path $romLink 'systeminfo.txt' }
        $siTarget = Join-Path $e.RomDir 'systeminfo.txt'
        if ($siSource -and ($rp.A -ne 'ok')) { Log "           systeminfo.txt is copied into the ROM folder" }
        elseif (-not $siSource -and -not (Test-Path -LiteralPath $siTarget)) { Log "           Note: no systeminfo.txt found" 'Yellow' }
        $Plan.Add([pscustomobject]@{ Link = $romLink; Target = $e.RomDir; P = $rp; SI = $siSource; SITarget = $siTarget; Create = $false })
    }

    # media links
    $m = Find-Media $e.System $e.RomDir
    if ($m.Unknown -and $UnknownFolders -eq 'Ask') { $m = Select-Media $m }
    if (-not $m.Path) { Log "  Media  : SKIPPED - $($m.Info)" 'Yellow'; continue }
    $setMedia = $m.Path
    if ((Test-Inside $setMedia $ESMedia) -or (Test-Inside (Join-Path $ESMedia $e.ES) $setMedia)) {
        Log "  Media  : already in the ES folder, nothing to link ($setMedia)" 'Yellow'
        continue
    }
    Log "  Media  : $setMedia   [$($m.Info)]"
    $romNames = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    $e.Roms | ForEach-Object { [void]$romNames.Add($_) }
    foreach ($esType in $NotLinked) {
        $link = Join-Path (Join-Path $ESMedia $e.ES) $esType
        if (Test-Link $link) { Log "  $esType is not to be linked, but the link still exists (not changed, delete only the link by hand): $link" 'Yellow' }
    }
    foreach ($esType in $MediaTypes.Keys) {
        $qpFolder = Join-Path $setMedia $MediaTypes[$esType]
        $link = Join-Path (Join-Path $ESMedia $e.ES) $esType
        $mp = Plan-Link $link $qpFolder
        $info = 'folder missing, is created'
        if (Test-Path -LiteralPath $qpFolder) {
            $files = @(Get-ChildItem -LiteralPath $qpFolder -File -ErrorAction SilentlyContinue)
            $found = @($files | Where-Object { $romNames.Contains($_.BaseName) }).Count
            $info = "{0} files, {1} of {2} games have a matching file" -f $files.Count, $found, $romNames.Count
        }
        Log ("  {0,-13} -> {1,-8} {2}   [{3}]" -f $esType, $MediaTypes[$esType], $info, $mp.T)
        $Plan.Add([pscustomobject]@{ Link = $link; Target = $qpFolder; P = $mp; SI = $null; SITarget = $null; Create = -not (Test-Path -LiteralPath $qpFolder) })
    }
}

$changes = @($Plan | Where-Object { $_.P.A -ne 'ok' })
Log ("`n--- Summary: {0} links, {1} to change ---" -f $Plan.Count, $changes.Count) 'Cyan'
$changes | Group-Object { $_.P.A } | ForEach-Object { Log ("  {0}: {1}" -f $_.Name, $_.Count) }
$ren = @($changes | Where-Object { $_.P.A -eq 'rename' })
if ($ren.Count) { Log "  ATTENTION: non-empty ES folders are renamed to *_old:" 'Yellow'; $ren | ForEach-Object { Log "    $($_.Link)" 'Yellow' } }

if (-not $Run -and $Ask) {
    if ($changes.Count -eq 0) {
        Log "`nEverything is linked already - nothing to do." 'Green'
        Save-Log; Write-Host "Log: $LogFile" -ForegroundColor Cyan; exit 0
    }
    $answer = Read-Host "`nCarry it out now? ES-DE must be closed for this. (Y/N)"
    if ($answer -match '^(?i)y') {
        $Run = $true
        $LogFile = Join-Path $ScriptDir ("softlinks_{0}_RUN.log" -f $Stamp)
        Log "`nRun confirmed." 'Cyan'
    } else {
        Log "`nCancelled - nothing changed." 'Green'
        Save-Log; Write-Host "Log: $LogFile" -ForegroundColor Cyan; exit 0
    }
}

if (-not $Run) {
    Log "`nTEST RUN - nothing changed. To carry it out: softlinks_run.bat" 'Green'
    Save-Log; Write-Host "Log: $LogFile" -ForegroundColor Cyan; exit 0
}

# ---------- carry it out ----------
# started from QuickPlay (-Ask): QuickPlay may keep running, ES-DE may not
$running = if ($Ask) { '^(?i)(ES-DE|EmulationStation)$' } else { '^(?i)(ES-DE|EmulationStation|qp)$' }
if (Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -match $running }) {
    if ($Ask) { Stop-Script "ES-DE is still running - please close it." }
    Stop-Script "ES-DE or QuickPlay is still running - please close it."
}
$ok = 0; $failed = 0
$Record = New-Object System.Collections.Generic.List[string]
$Record.Add('Link;Target;Action')
foreach ($p in $changes) {
    try {
        if ($p.SI -and -not (Test-Path -LiteralPath $p.SITarget)) { Copy-Item -LiteralPath $p.SI -Destination $p.SITarget }
        elseif ($p.SI -and ((Get-Item -LiteralPath $p.SI).FullName -ine (Get-Item -LiteralPath $p.SITarget).FullName)) { Copy-Item -LiteralPath $p.SI -Destination $p.SITarget -Force }
        if ($p.Create -and -not (Test-Path -LiteralPath $p.Target)) { New-Item -ItemType Directory -Path $p.Target -Force | Out-Null }
        Set-Link $p.Link $p.Target $p.P
        $Record.Add(("{0};{1};{2}" -f $p.Link, $p.Target, $p.P.A))
        $ok++
    } catch { $failed++; Log "  ERROR: $($p.Link) - $($_.Exception.Message)" 'Red' }
}
[System.IO.File]::WriteAllLines((Join-Path $ScriptDir "softlinks_created_$Stamp.csv"), $Record, [System.Text.Encoding]::UTF8)
Log ("`n{0} links created/replaced, {1} errors" -f $ok, $failed) $(if ($failed) { 'Red' } else { 'Green' })
Log "List of the links: softlinks_created_$Stamp.csv"
Save-Log
Write-Host "Log: $LogFile" -ForegroundColor Cyan
