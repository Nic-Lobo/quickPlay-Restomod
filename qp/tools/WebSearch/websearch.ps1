# QuickPlay tool: searches a game on Google.
# Usage: websearch.ps1 "<game name>" "<QuickPlay system>"
# The QuickPlay system name is added to the search as it is.
# An empty game name searches for the system only.
# -Extra: words added at the end of the search (eg moby).
param([string]$Name = '', [string]$System = '', [string]$Extra = '')

# remove tags like (USA), (Rev 1), [!]
$Search = $Name -replace '\s*[\(\[][^\)\]]*[\)\]]', ''
$Search = $Search.Trim()

# "Legend of Zelda, The" -> "The Legend of Zelda"
if ($Search -match '^(.*),\s*(The|A|An|Der|Die|Das|Le|La|Les)$') {
    $Search = $Matches[2] + ' ' + $Matches[1]
}

$Platform = $System.Trim()

$Text = ((@($Search, $Platform, $Extra.Trim()) | Where-Object { $_ }) -join ' ')
if ($Text -eq '') { exit 1 }

$Url = 'https://www.google.com/search?q=' + [uri]::EscapeDataString($Text)
Start-Process $Url
