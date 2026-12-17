# QuickPlay tool: starts ES-DE directly in the gamelist of a system.
# Usage: start_esde.ps1 -System "<QuickPlay system>"
#
# ES-DE has no command line option for this, so the script sets the ES-DE
# settings "System on startup" (StartupSystem) and "Startup view" (StartupView)
# in es_settings.xml, starts ES-DE and puts both settings back after a few
# seconds and again when ES-DE ends, so a normal start of ES-DE stays as it was.
# Systems without an ES-DE name (eg Arcade NonMame) start ES-DE as usual.
# The ES-DE folder is set in paths.ini in the tools root folder ([Paths] ESDir=...).
param([string]$System = '')

# ---------- settings ----------
$RestoreSec = 10                                        # seconds until the settings are put back
$ScriptDir  = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Definition }

Add-Type -AssemblyName System.Windows.Forms
function Show-Message([string]$Text) {
    [void][System.Windows.Forms.MessageBox]::Show($Text, 'Start ES-DE')
}

function Read-ToolPaths([string]$Dir) {
    # [Paths] from paths.ini in the tools root folder (parent of this script's folder), else next to the script
    $r = @{}
    foreach ($d in @((Split-Path $Dir -Parent), $Dir)) {
        if (-not $d) { continue }
        $f = Join-Path $d 'paths.ini'
        if (Test-Path -LiteralPath $f) {
            foreach ($line in [System.IO.File]::ReadAllLines($f, [System.Text.Encoding]::Default)) {
                if ($line -match '^\s*([A-Za-z]+)\s*=\s*(.*?)\s*$') {
                    $k = $Matches[1].ToLower(); $v = $Matches[2].TrimEnd('\')
                    # .\... and ..\... start at the QuickPlay folder (the folder above paths.ini)
                    if ($v -match '^\.\.?(\\|$)') { $v = [System.IO.Path]::GetFullPath((Join-Path (Split-Path $d -Parent) $v)).TrimEnd('\') }
                    $r[$k] = $v
                }
            }
            $r['_file'] = $f
            break
        }
    }
    return $r
}

# ES-DE folder from paths.ini in the tools root folder ([Paths] ESDir=...), also used by QuickPlay
$ToolPaths = Read-ToolPaths $ScriptDir
$ESDir = $ToolPaths['esdir']
if (-not $ESDir) { Show-Message "Please set the ES-DE folder in tools\paths.ini ([Paths] ESDir=...)."; exit 1 }

$ESExe      = Join-Path $ESDir 'ES-DE.exe'
$SettingsFile = Join-Path $ESDir 'ES-DE\settings\es_settings.xml'

if (-not (Test-Path -LiteralPath $ESExe)) { Show-Message "ES-DE not found: $ESExe"; exit 1 }
if (Get-Process -Name 'ES-DE' -ErrorAction SilentlyContinue) { Show-Message 'ES-DE is already running.'; exit 0 }

# ---------- QuickPlay system -> ES-DE short name ----------
$ESName = ''
$MapFile = @(
    (Join-Path $ScriptDir '..\system_mapping.csv'),          # central table in the tools folder
    (Join-Path $ScriptDir 'system_name_mapping.csv'),
    (Join-Path $ScriptDir '..\Softlinks_QP_ES\system_name_mapping.csv')
) | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
if ($System -and $MapFile) {
    foreach ($row in (Import-Csv -LiteralPath $MapFile -Delimiter ';' -Encoding UTF8)) {
        # QP_name; QP_neu / QP_alt: column names of older versions of the file
        if ((("" + $row.QP_name).Trim() -ieq $System.Trim()) -or (("" + $row.QP_neu).Trim() -ieq $System.Trim()) -or
            (("" + $row.QP_alt).Trim() -ieq $System.Trim())) {
            $ESName = ("" + $row.ES_name).Trim()
            if ($ESName) { break }
        }
    }
}

if (-not $ESName -or -not (Test-Path -LiteralPath $SettingsFile)) {
    # no ES-DE system known: normal start
    Start-Process -FilePath $ESExe -WorkingDirectory $ESDir
    exit 0
}

# ---------- set the start system, start ES-DE, put the settings back ----------
$Utf8 = New-Object System.Text.UTF8Encoding($false)

function Get-Setting([string]$Text, [string]$Name) {
    $m = [regex]::Match($Text, '<string name="' + $Name + '" value="([^"]*)" />')
    if ($m.Success) { return $m.Groups[1].Value } else { return $null }
}
function Set-Setting([string]$Text, [string]$Name, [string]$Value) {
    $line = '<string name="' + $Name + '" value="' + $Value + '" />'
    $pattern = '<string name="' + $Name + '" value="[^"]*" />'
    if ([regex]::IsMatch($Text, $pattern)) { return [regex]::Replace($Text, $pattern, $line) }
    return $Text.TrimEnd() + "`n" + $line + "`n"
}

$Text = [System.IO.File]::ReadAllText($SettingsFile)
$OldSystem = Get-Setting $Text 'StartupSystem'
$OldView   = Get-Setting $Text 'StartupView'

$Text = Set-Setting $Text 'StartupSystem' $ESName
$Text = Set-Setting $Text 'StartupView' 'gamelist'
[System.IO.File]::WriteAllText($SettingsFile, $Text, $Utf8)

function Restore-Settings {
    # back to the old values, only these two lines (ES-DE may have written the file),
    # and only if they still have the values set by this script
    $t = [System.IO.File]::ReadAllText($SettingsFile)
    if ((Get-Setting $t 'StartupSystem') -ne $ESName -or (Get-Setting $t 'StartupView') -ne 'gamelist') { return }
    if ($null -ne $OldSystem) { $t = Set-Setting $t 'StartupSystem' $OldSystem }
    if ($null -ne $OldView)   { $t = Set-Setting $t 'StartupView' $OldView }
    [System.IO.File]::WriteAllText($SettingsFile, $t, $Utf8)
}

$Proc = Start-Process -FilePath $ESExe -WorkingDirectory $ESDir -PassThru
Start-Sleep -Seconds $RestoreSec
Restore-Settings

# ES-DE can write its settings when it ends: check again then
if ($Proc) { $Proc.WaitForExit() }
Restore-Settings
