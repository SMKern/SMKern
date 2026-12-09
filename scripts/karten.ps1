# ════════════════════════════════════════════════════════════════════════════
#  karten.ps1 – erzeugt die Grafiken der Profilseite aus öffentlichen Daten
#
#    assets/kennzahlen.svg                   Öffentliche Projekte, Sterne,
#                                            Release-Downloads, neueste Version
#    assets/projekt-scorm-autorenstudio.svg  Projektkarte mit aktueller Version
#
#  Gelesen werden NUR öffentliche Angaben (öffentliche Repositorys, Releases).
#  Private Repositorys werden nie gezählt oder genannt. Kein fremder Dienst.
#  Läuft täglich über .github/workflows/karten.yml; lokal: pwsh scripts/karten.ps1
#  Funktioniert mit PowerShell 7 und Windows PowerShell 5.1.
# ════════════════════════════════════════════════════════════════════════════
param(
  [string]$Konto = 'SMKern',
  [string]$Hauptprojekt = 'SCORM-AutorenStudio',
  [string]$Ziel = (Join-Path (Split-Path -Parent $PSScriptRoot) 'assets')
)
$ErrorActionPreference = 'Stop'
try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch {}
$token = "$env:GH_TOKEN".Trim()
$utf8 = New-Object Text.UTF8Encoding($false)

function Api([string]$pfad) {
  $kopf = @{ 'X-GitHub-Api-Version' = '2022-11-28'; 'Accept' = 'application/vnd.github+json' }
  if ($token) { $kopf['Authorization'] = "Bearer $token" }
  # Erst in eine Variable: PowerShell 7 liefert JSON-Listen sonst als EIN verschachteltes Objekt,
  # PowerShell 5.1 als einzelne Einträge. So kommt in beiden Fällen eine flache Liste heraus.
  $antwort = Invoke-RestMethod -Uri "https://api.github.com/$pfad" -Headers $kopf -UserAgent 'smkern-profilkarten' -TimeoutSec 60
  return $antwort
}
function Zahl($n) { return ('{0:N0}' -f [double]$n).Replace(',', '.') }
function X([string]$t) { return [Security.SecurityElement]::Escape($t) }
function Datum($d) {
  if ($d -is [datetime]) { return $d.ToUniversalTime().ToString('dd.MM.yyyy') }
  $s = [string]$d; return $s.Substring(8, 2) + '.' + $s.Substring(5, 2) + '.' + $s.Substring(0, 4)
}

# ── Öffentliche Daten holen ─────────────────────────────────────────────────
$repos = @(@(Api "users/$Konto/repos?per_page=100&type=owner") |
  Where-Object { -not $_.private -and -not $_.fork -and -not $_.archived -and $_.name -ne $Konto })
$sterne = 0; $downloads = 0
foreach ($r in $repos) {
  $sterne += [int]$r.stargazers_count
  foreach ($rel in @(Api "repos/$Konto/$($r.name)/releases?per_page=100")) {
    if ($rel.draft) { continue }
    foreach ($a in @($rel.assets)) { $downloads += [int]$a.download_count }
  }
}
$haupt = $repos | Where-Object { $_.name -eq $Hauptprojekt } | Select-Object -First 1
$version = '–'; $vDatum = ''
if ($haupt) {
  try { $neu = Api "repos/$Konto/$Hauptprojekt/releases/latest"; $version = $neu.tag_name; $vDatum = Datum $neu.published_at } catch { }
}
# Sperre: Lieber gar nichts schreiben als falsche Nullen über gute Werte.
# Das Hauptprojekt ist öffentlich und hat Releases; fehlt eins davon, hat die Abfrage versagt.
if (-not $haupt -or $version -eq '–') {
  throw "Hauptprojekt '$Hauptprojekt' oder sein neuestes Release nicht gefunden (Projekte: $($repos.Count)). Grafiken bleiben unverändert."
}
Write-Host ("Öffentliche Projekte: {0}, Sterne: {1}, Release-Downloads: {2}, {3}: {4} ({5})" -f $repos.Count, $sterne, $downloads, $Hauptprojekt, $version, $vDatum)

# ── Gemeinsames Aussehen (passend zum Header) ───────────────────────────────
$schrift = "font-family=""'Segoe UI', 'Helvetica Neue', Helvetica, Arial, sans-serif"""
$grund = @'
  <defs>
    <linearGradient id="grund" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#07111f"/><stop offset="1" stop-color="#102236"/></linearGradient>
  </defs>
'@

# ── Kennzahlen ──────────────────────────────────────────────────────────────
$kacheln = @(
  @('Öffentliche Projekte', (Zahl $repos.Count)),
  @('Sterne', (Zahl $sterne)),
  @('Release-Downloads', (Zahl $downloads)),
  @("Neueste Version", (X $version))
)
$b = 1000; $h = 150; $rand = 24; $luecke = 16; $kb = ($b - 2 * $rand - 3 * $luecke) / 4
$teile = for ($i = 0; $i -lt 4; $i++) {
  $x = $rand + $i * ($kb + $luecke)
  @"
    <rect x="$x" y="24" width="$kb" height="102" rx="12" fill="#ffffff" fill-opacity="0.04" stroke="#18d8e6" stroke-opacity="0.18"/>
    <text x="$($x + 20)" y="58" fill="#9fb3c8" font-size="15" letter-spacing="0.5">$(X $kacheln[$i][0])</text>
    <text x="$($x + 20)" y="104" fill="#ffffff" font-size="36" font-weight="700">$($kacheln[$i][1])</text>
"@
}
$svg1 = @"
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 $b $h" role="img" aria-label="Kennzahlen: $(X $kacheln[0][1]) öffentliche Projekte, $(X $kacheln[1][1]) Sterne, $(X $kacheln[2][1]) Release-Downloads, neueste Version $(X $version)">
$grund  <rect width="$b" height="$h" rx="18" fill="url(#grund)"/>
  <g $schrift>
$($teile -join "`n")
  </g>
</svg>
"@

# ── Projektkarte SCORM-AutorenStudio ────────────────────────────────────────
$stand = if ($vDatum) { "Version $(X $version.TrimStart('v')) · $vDatum" } else { 'Version siehe Releases' }
$svg2 = @"
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1000 230" role="img" aria-label="SCORM-AutorenStudio – $stand">
  <defs>
    <linearGradient id="grund" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#07111f"/><stop offset="1" stop-color="#102236"/></linearGradient>
    <linearGradient id="marke" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#4f46e5"/><stop offset="1" stop-color="#7c3aed"/></linearGradient>
  </defs>
  <rect width="1000" height="230" rx="18" fill="url(#grund)"/>
  <rect x="36" y="40" width="88" height="88" rx="20" fill="url(#marke)"/>
  <text x="80" y="104" text-anchor="middle" fill="#ffffff" font-size="60" font-weight="800" $schrift>S</text>
  <g $schrift>
    <text x="152" y="72" fill="#ffffff" font-size="34" font-weight="700">SCORM-AutorenStudio</text>
    <text x="152" y="108" fill="#b9c8d8" font-size="20">Kurse und Übungen für Moodle erstellen – eine HTML-Datei,</text>
    <text x="152" y="136" fill="#b9c8d8" font-size="20">ohne Installation, ohne Cloud, ohne Programmieren.</text>
    <text x="152" y="184" fill="#18d8e6" font-size="17" font-weight="600" letter-spacing="0.5">$stand</text>
    <text x="964" y="184" text-anchor="end" fill="#9fb3c8" font-size="16">SCORM 1.2 · Moodle · Open Source (EUPL 1.2)</text>
  </g>
</svg>
"@

if (-not (Test-Path $Ziel)) { New-Item -ItemType Directory -Force $Ziel | Out-Null }
[IO.File]::WriteAllText((Join-Path $Ziel 'kennzahlen.svg'), $svg1.Replace("`r`n", "`n"), $utf8)
[IO.File]::WriteAllText((Join-Path $Ziel 'projekt-scorm-autorenstudio.svg'), $svg2.Replace("`r`n", "`n"), $utf8)
Write-Host "Geschrieben: $Ziel"
