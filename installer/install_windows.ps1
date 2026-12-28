param(
[string]$Tag = "main",
[string]$User = "", [string]$HostId = "", [string]$Root = "",
[string]$BandId = "", [string]$BandName = "",
[string]$TsKey = "",
[string]$TsInvite = "",
[ValidateSet("", "yes", "no", "later")][string]$Hosting = "", [ValidateSet("", "yes", "no")][string]$Live = "", [ValidateSet("", "yes", "no")][string]$Solo = "",
[ValidateSet("", "yes", "no")][string]$Plugins = "",
[ValidateSet("", "yes", "no")][string]$Extras = "",
[string]$ReaPersona = "",
[ValidateSet("reapack", "verify")][string]$Scripts = "reapack",
[string]$SyncthingHome = "",
[string]$ReaperExe = "",
[string]$ReaperPath = "",
[switch]$NoApps,
[switch]$NoReaper,
[switch]$PluginsOnly,
[string]$ResPath = ""
)
$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
$Repo = "FmsJay/studiosync"
$probe = "bandsync_probe_" + [guid]::NewGuid().ToString("N")
Set-Content (Join-Path $env:LOCALAPPDATA $probe) "x"
$boxed = Get-ChildItem "$env:LOCALAPPDATA\Packages\*\LocalCache\Local\$probe" -ErrorAction SilentlyContinue
Remove-Item (Join-Path $env:LOCALAPPDATA $probe) -ErrorAction SilentlyContinue
if ($boxed) {
$argv = @("-Tag", $Tag, "-Scripts", $Scripts)
foreach ($k in "User", "HostId", "Root", "BandId", "BandName", "Hosting", "Live", "Solo", "Plugins", "Extras", "ReaPersona", "SyncthingHome", "ReaperExe", "ReaperPath", "TsKey", "TsInvite") { $v = Get-Variable $k -ValueOnly; if ($v) { $argv += @("-$k", $v) } }
if ($NoApps) { $argv += "-NoApps" }
if ($NoReaper) { $argv += "-NoReaper" }
if ($PluginsOnly) { $argv += @("-PluginsOnly", "-ResPath", $ResPath) }
$quoted = ($argv | ForEach-Object { if ($_ -match '^-') { $_ } else { '"' + $_ + '"' } }) -join " "
$cmd = Join-Path $env:TEMP "bandsync_install_outside.cmd"
[IO.File]::WriteAllText($cmd, "@echo off`r`nchcp 65001 >nul`r`npowershell -NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" $quoted`r`npause`r`n(goto) 2>nul & del `"%~f0`"`r`n", (New-Object System.Text.UTF8Encoding($false)))
Start-Process explorer.exe -ArgumentList "`"$cmd`""
Write-Host "This window runs inside another app's sandbox; StudioSync setup continues in a new window. If none appears, double-click 'Install StudioSync (Windows).cmd' yourself." -ForegroundColor Yellow
exit 0
}
function Say($t) { Write-Host $t -ForegroundColor Cyan }
function Ok($t) { Write-Host "  OK  $t" -ForegroundColor Green }
function Warn($t) { Write-Host "  !!  $t" -ForegroundColor Yellow }
function Ask($q, $def) { $a = Read-Host "$q$(if ($def) { " [$def]" })"; if ($a) { $a.Trim() } else { $def } }
function YesNo($q, $def) { $a = Ask "$q (y/n)" $def; return $a -match '^[yY]' }
try { $Host.UI.RawUI.FlushInputBuffer() } catch { }
if ($PluginsOnly) {
if (-not $ResPath -or -not (Test-Path -LiteralPath $ResPath)) { Warn "REAPER's folder wasn't given (or isn't there): $ResPath"; Read-Host "Press Enter to close"; exit 1 }
$self = [System.Management.Automation.Language.Parser]::ParseFile($PSCommandPath, [ref]$null, [ref]$null)
foreach ($f in $self.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }
$set = $self.Find({ $args[0] -is [System.Management.Automation.Language.AssignmentStatementAst] -and $args[0].Left.Extent.Text -eq '$direct' }, $true)
if ($set) { . ([scriptblock]::Create($set.Extent.Text)) }
$pack = $self.Find({ $args[0] -is [System.Management.Automation.Language.IfStatementAst] -and $args[0].Clauses[0].Item1.Extent.Text -eq '$wantPlugins' }, $true)
$winget = Get-Command winget -ErrorAction SilentlyContinue
$script:downloads = @(); $script:Quiet = @(); $script:ghTold = $false
$res, $wantPlugins, $wantExtras, $tellDecent = $ResPath, $true, ($Extras -eq "yes"), $false
Say "Getting StudioSync's plug-in pack$(if ($wantExtras) { ' and the extras' }) for the REAPER in $res"
Say "Downloads show no progress bar here: a pause of a few minutes on a big one is normal."
. ([scriptblock]::Create((($pack.Clauses[0].Item2.Statements | ForEach-Object { $_.Extent.Text }) -join "`n")))
if ($tellDecent) { Say "Decent Sampler (free, lots of free instruments) can't be installed for you: its maker asks for an email address first. decentsamples.com/product/decent-sampler-plugin" }
foreach ($d in $script:downloads) { Remove-Item -Force $d -ErrorAction SilentlyContinue }
Read-Host "Done. Restart REAPER so it finds them, then press Enter to close this window"
exit 0
}
$plainMap = @{ 0xF8 = 'o'; 0xD8 = 'O'; 0x142 = 'l'; 0x141 = 'L'; 0x111 = 'd'; 0x110 = 'D'; 0xDF = 'ss'; 0xE6 = 'ae'; 0xC6 = 'AE'; 0x153 = 'oe'; 0x152 = 'OE'; 0xFE = 'th'; 0xDE = 'Th' }
function Plain($s) {
$out = foreach ($ch in "$s".Normalize([Text.NormalizationForm]::FormD).ToCharArray()) {
if ($plainMap.ContainsKey([int]$ch)) { $plainMap[[int]$ch] } elseif ([Globalization.CharUnicodeInfo]::GetUnicodeCategory($ch) -ne 'NonSpacingMark') { $ch }
}
(-join $out) -replace '[^A-Za-z0-9_\- ]', ''
}
$latinOnly = "Names here are in Latin letters (A to Z), digits, spaces, - and _: type it that way."
Say "StudioSync setup"
Write-Host "This installs what StudioSync needs and sets it up. It asks a few questions first (unless given up front); Windows may ask"
Write-Host "permission for each app it installs. Nothing already installed is changed."
Write-Host "A studio is the group you work with: StudioSync shares your projects with them as you work."
Write-Host ""
$idPattern = '^[A-Z0-9]{7}(-[A-Z0-9]{7}){7}$'
$tsLink = 'https://(login|console)\.tailscale\.com/[A-Za-z0-9/_.?=-]+'
function Read-Invite($text) {
$m = [regex]::Match($text, 'studiosync-join:([A-Z0-9-]+):([A-Za-z0-9-]+):([^\r\n]*)')
if (-not $m.Success) { $m = [regex]::Match($text, "-HostId\s+([A-Z0-9-]+)\s+-BandId\s+([A-Za-z0-9-]+)\s+-BandName\s+'([^'\r\n]*)'") }
if (-not $m.Success) { $m = [regex]::Match($text, "BS_HOST_ID=([A-Z0-9-]+)\s+BS_BAND_ID=([A-Za-z0-9-]+)\s+BS_BAND_NAME='([^'\r\n]*)'") }
$k = [regex]::Match($text, 'tskey-auth-[A-Za-z0-9-]+')
$l = [regex]::Match($text, $tsLink)
if ($m.Success -and $m.Groups[1].Value -cmatch $idPattern) { return @{ id = $m.Groups[1].Value; band = $m.Groups[2].Value; name = $m.Groups[3].Value; key = $(if ($k.Success) { $k.Value }); ts = $(if ($l.Success) { $l.Value }) } }
$bare = ($text -replace '\s', '').ToUpper()
if ($bare -match $idPattern) { return @{ id = $bare; band = ""; name = ""; key = $null } }
return $null
}
$later = $Hosting -eq "later"
$isHost = if ($later) { $false } elseif ($Hosting) { $Hosting -eq "yes" } elseif ($HostId) { $false } else {
Say "Did someone send you an invitation to their studio? Paste it here: its line starting studiosync-join is enough, or all of it (if"
Say "Windows warns about pasting several lines, choose Paste anyway, then press Enter)."
Say "Starting a studio of your own right now? Type s. Neither yet? Just press Enter: start one or join one later, on StudioSync's Studio page."
$found = $null
$start = $false
while ($true) {
$text = Read-Host "Invitation"
try { Start-Sleep -Milliseconds 400; while ([Console]::KeyAvailable) { $text += "`n" + (Read-Host) } } catch { }
if (-not "$text".Trim()) { $later = $true; break }
if ("$text".Trim() -match '^(s|start)$') { $start = $true; break }
$found = Read-Invite $text
if ($found) { break }
Warn "That isn't an invitation. Paste it again (the line starting studiosync-join is enough), type s to start a studio, or press Enter for later."
}
if ($found) {
$HostId, $BandId, $BandName = $found.id, $found.band, $found.name
if ($found.key -and -not $TsKey) { $TsKey = $found.key }
if ($found.ts -and -not $TsInvite) { $TsInvite = $found.ts }
Ok "Joining $(if ($found.name) { $found.name } else { 'their studio' })"
}
$start
}
$joining = -not $isHost -and -not $later
if ($isHost -and -not $Hosting) { Say "Starting a studio: at the end, StudioSync's Studio page has Invite collaborators, which makes the message to send each collaborator." }
if ($later) { Say "No studio yet: when you want one, StudioSync's Studio page has Start a studio and Join a studio." }
$hostId = $HostId.ToUpper()
if ($joining -and $hostId -notmatch $idPattern) { Warn "The invitation's device ID isn't a whole one: ask for a new invitation."; exit 1 }
$user = Plain $User
while (-not $user) { $typed = Ask "Your name, as the studio will see it" (Plain $env:USERNAME); $user = Plain $typed; if (-not $user -and $typed) { Warn $latinOnly } }
$folderId = ($BandId.ToLower() -replace '[^a-z0-9-]', '')
if ($joining -and -not $folderId) {
$folderId = ((Ask "The studio's ID, if whoever set it up gave you one (press Enter if not)" "bandsync").ToLower() -replace '[^a-z0-9-]', '')
if (-not $folderId) { $folderId = "bandsync" }
}
if ($folderId -and $folderId -notmatch '^(bandsync|bandsync-.*|studiosync-.*)$') { Warn "That studio ID ($folderId) isn't a StudioSync one: ask for a new invitation."; exit 1 }
$bandName = Plain $BandName
if ($isHost -and -not $bandName) { while (-not $bandName) { $bandName = Plain (Ask "Name your studio" "My studio"); if (-not $bandName) { Warn $latinOnly } } }
if (-not $bandName) { $bandName = "the studio" }
$defRoot = if ($later) { Join-Path $env:USERPROFILE "StudioSync" } elseif ($folderId -eq "bandsync") { if (Test-Path (Join-Path $env:USERPROFILE "BandSync")) { Join-Path $env:USERPROFILE "BandSync" } else { Join-Path $env:USERPROFILE "StudioSync" } } else { Join-Path $env:USERPROFILE "StudioSync $bandName" }
$root = if ($Root) { $Root } else { $defRoot }
if (-not $later) { Say "$bandName's shared folder: $root" }
if (-not $folderId -and -not $later) {
$known = Join-Path $root "_band\band.json"
if (Test-Path $known) { try { $folderId = (Get-Content $known -Raw | ConvertFrom-Json).id } catch { } }
elseif (Get-ChildItem $root -Force -ErrorAction SilentlyContinue | Select-Object -First 1) { $folderId = "bandsync" }
if (-not $folderId) {
$slug = ($bandName.ToLower() -replace '[^a-z0-9]+', '-').Trim('-'); if (-not $slug) { $slug = "group" }
$folderId = "studiosync-$slug-" + ('{0:x4}' -f (Get-Random -Maximum 65536))
}
}
$driveName = if ($folderId -eq "bandsync") { "StudioSync" } else { "StudioSync - $bandName" }
$wantLive = $Live -ne "no"
$wantSolo = $Solo -ne "no"
$wantPlugins = if ($Plugins) { $Plugins -eq "yes" } else { Write-Host "The free plug-in pack (about 190 MB): synths, guitar and bass amps, a tuner, EQ, compressor, reverb, delay, tape, drum kits and keys"; Write-Host "(Surge XT, Dexed, OB-Xf, Airwindows, Dragonfly, Chow, BYOD, ZL and more), so everyone in the studio hears the same sounds."; YesNo "Install it? (recommended)" "y" }
$wantExtras = if ($Extras) { $Extras -eq "yes" } else { $wantPlugins -and $(
Write-Host "The bigger extras (about 1.3 GB): a grand piano, a real drum kit, amp capture players, vocal tuning, a 303 bass, mallets, and the Odin 2 and Monique synths."
if ($joining) { Write-Host "Without them you still hear parts made with them, but can't play or change those sounds. You can add them later: StudioSync's Plug-ins page." }
YesNo "Install the extras too?" "n") }
$personas = @(@("pro_tools", "Pro Tools"), @("pro_tools_intro", "Pro Tools Intro (the free one)"), @("logic", "Logic Pro"), @("garageband", "GarageBand"),
@("ableton", "Ableton Live"), @("fl_studio", "FL Studio"), @("cubase", "Cubase"), @("nuendo", "Nuendo"), @("studio_one", "Studio One or Fender Studio Pro"),
@("bitwig", "Bitwig Studio"), @("cakewalk", "Cakewalk or Sonar"), @("reason", "Reason"), @("audacity", "Audacity"), @("audition", "Adobe Audition"))
$persona = if ($ReaPersona -eq "no" -or $ReaPersona -eq "yes") { "" } elseif ($ReaPersona) { $ReaPersona.ToLower() -replace '[^a-z0-9_]', '' } else {
Write-Host "Used to another music app? REAPER can take on its shortcuts, mouse and look (ReaPersona, free; switch back any time):"
for ($i = 0; $i -lt $personas.Count; $i++) { Write-Host ("  {0,2}) {1}" -f ($i + 1), $personas[$i][1]) }
$pick = $null
while ($null -eq $pick) {
$n = Ask "Its number, or Enter for none" ""
if (-not $n) { $pick = "" } elseif ($n -match '^\d+$' -and [int]$n -ge 1 -and [int]$n -le $personas.Count) { $pick = $personas[[int]$n - 1][0] } else { Warn "A number from the list, or Enter." }
}
$pick
}
$wantPersona = [bool]$persona -or $ReaPersona -eq "yes"
Write-Host ""
Say "Downloads show no progress bar here: a pause of a few minutes on a big one is normal."
$winget = Get-Command winget -ErrorAction SilentlyContinue
$script:downloads = @()
function Is-Genuine($file, $want) {
if ($want -match '^[0-9a-f]{64}$') { return (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -eq $want }
$s = Get-AuthenticodeSignature -LiteralPath $file
$s.Status -eq 'Valid' -and $s.SignerCertificate.GetNameInfo('SimpleName', $false) -ceq $want
}
function Get-Genuine($url, $file, $want) {
Invoke-WebRequest -UseBasicParsing $url -OutFile $file -ErrorAction Stop
if (-not (Is-Genuine $file $want)) { Remove-Item -LiteralPath $file -Force; throw "it isn't the file its maker published" }
}
function Match-Url($page, $re, $base) { $m = [regex]::Match((Invoke-WebRequest -UseBasicParsing $page).Content, $re); if ($m.Success) { $base + $m.Groups[$m.Groups.Count - 1].Value } }
$direct = @{
"Cockos.REAPER" = @{ want = "Cockos Incorporated"; url = { Match-Url "https://www.reaper.fm/download.php" 'files/[0-9.x]+/reaper[0-9]+_x64-install\.exe' "https://www.reaper.fm/" } }
"Syncthing.Syncthing" = @{ want = "b1d231de3656f3f0160f0cac88c6652da8e568827971a7b418b2c07de3184315"; url = { "https://github.com/syncthing/syncthing/releases/download/v2.2.0/syncthing-windows-amd64-v2.2.0.zip" } }
"Tailscale.Tailscale" = @{ want = "Tailscale Inc."; url = { "https://pkgs.tailscale.com/stable/tailscale-setup-latest.exe" } }
"Google.GoogleDrive" = @{ want = "Google LLC"; url = { "https://dl.google.com/drive-file-stream/GoogleDriveSetup.exe" } }
"SurgeSynth.SurgeXT" = @{ want = "6e221e05f29254508142b9e0ed76a85f22fa1b512501bebde571951e7eefecca"; url = { "https://github.com/surge-synthesizer/releases-xt/releases/download/1.3.4/surge-xt-win64-1.3.4-setup.exe" } }
}
function Install-App($id, $name, $have) {
$ErrorActionPreference = "Continue"
if ($NoApps) { return }
$there = { $have -and @($have | Where-Object { Test-Path $_ }).Count -gt 0 }
if (& $there) { Ok "$name is already installed"; return }
if (-not $winget) {
$url = $null; if ($direct[$id]) { try { $url = & $direct[$id].url } catch { } }
if (-not $url) { Warn "$name : winget isn't available (install 'App Installer' from the Microsoft Store), install $name by hand"; return }
$file = Join-Path $env:TEMP ([uri]::UnescapeDataString(($url -split '/')[-1]))
Say "Downloading $name from its maker (no winget here) ..."
try { Get-Genuine $url $file $direct[$id].want } catch { Warn "$name didn't download ($_): install it by hand"; return }
$script:downloads += $file
if ($file -match '\.zip$') {
$x = Join-Path $env:TEMP ("bandsync_" + [guid]::NewGuid().ToString("N"))
Expand-Archive $file $x -Force
$exe = Get-ChildItem $x -Recurse -Filter syncthing.exe | Select-Object -First 1
$dest = Join-Path $env:LOCALAPPDATA "Programs\Syncthing"
New-Item -ItemType Directory -Force $dest | Out-Null
if ($exe) { Copy-Item $exe.FullName $dest -Force }
Remove-Item $x -Recurse -Force -ErrorAction SilentlyContinue
} else { Say "  $name's own installer opens: click through it (the defaults are fine)."; Start-Process $file -Wait }
if (-not $have -or (& $there)) { Ok "$name installed" } else { Warn "$name : not found where expected afterwards ($($have -join ' or ')): install it by hand if it didn't" }
return
}
& winget list --id $id --exact --accept-source-agreements *> $null
if ($LASTEXITCODE -eq 0) { Ok "$name is already installed"; return }
Say "Installing $name ..."
& winget install --id $id --exact --silent --accept-package-agreements --accept-source-agreements
if ($LASTEXITCODE -eq 0) { Ok "$name installed" } else { Warn "$name didn't install (winget exit $LASTEXITCODE): install it by hand" }
}
function Get-Reaper { $all = Get-Process reaper -ErrorAction SilentlyContinue; if ($ReaperExe) { $all | Where-Object { $_.Path -eq $ReaperExe } } else { $all } }
function Find-Reaper {
if ($ReaperExe) { return $ReaperExe }
$p = Get-Reaper | Select-Object -First 1
if ($p -and $p.Path) { return $p.Path }
$c = @()
if ($ReaperPath) { $c += $ReaperPath, (Join-Path $ReaperPath "reaper.exe") }
$c += "$env:ProgramFiles\REAPER (x64)\reaper.exe", "$env:ProgramFiles\REAPER\reaper.exe"
$c += Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*", "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*", "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*" -ErrorAction SilentlyContinue |
Where-Object { $_.DisplayName -match '^REAPER' } | ForEach-Object {
if ($_.InstallLocation) { Join-Path $_.InstallLocation "reaper.exe" }
if ($_.UninstallString) { Join-Path (Split-Path ($_.UninstallString -replace '"', '')) "reaper.exe" }
}
$type = (Get-ItemProperty "Registry::HKEY_CLASSES_ROOT\.rpp" -ErrorAction SilentlyContinue).'(default)'
$open = if ($type) { (Get-ItemProperty "Registry::HKEY_CLASSES_ROOT\$type\shell\open\command" -ErrorAction SilentlyContinue).'(default)' }
if ("$open" -match '"([^"]*reaper\.exe)"') { $c += $Matches[1] }
$c += [IO.DriveInfo]::GetDrives() | Where-Object { $_.IsReady -and $_.DriveType -in 'Fixed', 'Removable' } | ForEach-Object { Join-Path $_.Name "REAPER\reaper.exe"; Join-Path $_.Name "REAPER (x64)\reaper.exe" }
foreach ($x in $c) { if ($x -and $x -match 'reaper\.exe$' -and (Test-Path -LiteralPath $x -PathType Leaf)) { return $x } }
return $null
}
if (-not (Find-Reaper) -and -not $ReaperPath -and -not $NoApps) {
$ReaperPath = "$(Ask "REAPER wasn't found. If it's somewhere else (a portable copy), paste the folder it's in; or press Enter to install it" '')".Trim().Trim('"')
if ($ReaperPath -and -not (Find-Reaper)) { Warn "No reaper.exe in $ReaperPath : installing REAPER." }
}
if (-not (Find-Reaper)) { Install-App "Cockos.REAPER" "REAPER" } else { Ok "REAPER is already installed" }
function Find-Syncthing {
$p = @(Get-CimInstance Win32_Process -Filter "Name='syncthing.exe'" -ErrorAction SilentlyContinue | Where-Object { $_.ExecutablePath })[0]
if ($p) {
$m = [regex]::Match("$($p.CommandLine)", '--?(?:home|config)[= ]+(?:"([^"]+)"|(\S+))')
$parent = Get-CimInstance Win32_Process -Filter "ProcessId=$($p.ParentProcessId)" -ErrorAction SilentlyContinue
return @{ exe = $p.ExecutablePath; home = $(if ($m.Success) { $m.Groups[1].Value + $m.Groups[2].Value }); tray = "$($parent.Name) $($p.ExecutablePath)" -match 'SyncTrayzor' }
}
$t = Join-Path $env:APPDATA "SyncTrayzor\syncthing.exe"
if (Test-Path $t) { return @{ exe = $t; home = $null; tray = $true } }
return $null
}
$stFound = Find-Syncthing
if ($stFound) { Ok "Syncthing is already installed$(if ($stFound.tray) { " (SyncTrayzor's)" })" }
else { Install-App "Syncthing.Syncthing" "Syncthing" (Join-Path $env:LOCALAPPDATA "Programs\Syncthing\syncthing.exe") }
if ($wantLive) { Install-App "Tailscale.Tailscale" "Tailscale" "$env:ProgramFiles\Tailscale\tailscale.exe" }
if ($wantSolo) { Install-App "Google.GoogleDrive" "Google Drive for desktop" "$env:ProgramFiles\Google\Drive File Stream" }
$reaper = Find-Reaper
if (-not $reaper) { Warn "REAPER wasn't found after installing: install it from reaper.fm and run this again."; exit 1 }
$exeDir = Split-Path $reaper
$res = if (Test-Path (Join-Path $exeDir "reaper.ini")) { $exeDir } else { Join-Path $env:APPDATA "REAPER" }
Ok "REAPER: $reaper (settings in $res)"
$script:ghTold = $false
function Release-Asset($repo, $pattern, $tag) {
$key = Join-Path $env:LOCALAPPDATA ("StudioSync\github\" + ("$repo $(if ($tag) { $tag } else { 'latest' })" -replace '[^A-Za-z0-9._-]', '_'))
$urls = @()
if ((Test-Path $key) -and (Get-Item $key).LastWriteTime -gt (Get-Date).AddHours(-1)) { $urls = @(Get-Content $key) }
if (-not $urls) {
$api = if ($tag) { "https://api.github.com/repos/$repo/releases/tags/$tag" } else { "https://api.github.com/repos/$repo/releases/latest" }
try { $urls = @((Invoke-RestMethod $api -UseBasicParsing).assets | ForEach-Object { $_.browser_download_url }) } catch {
$r = $_.Exception.Response
$left = try { "$($r.Headers['X-RateLimit-Remaining'])" } catch { "" }
if (-not $script:ghTold -and ($left -eq "0" -or (-not $left -and "$($r.StatusCode)" -match '403|429|Forbidden|TooManyRequests'))) {
$script:ghTold = $true
$at = try { [DateTimeOffset]::FromUnixTimeSeconds([int64]"$($r.Headers['X-RateLimit-Reset'])").LocalDateTime.ToString("HH:mm") } catch { "" }
Warn "GitHub's limit of 60 lookups an hour from this network is used up$(if ($at) { " (until $at)" }): several computers installing at once? Reading GitHub's download pages instead."
}
}
if (-not $urls) {
try {
$t = $tag
if (-not $t) {
$w = Invoke-WebRequest -UseBasicParsing "https://github.com/$repo/releases/latest"
$u = if ($w.BaseResponse.ResponseUri) { $w.BaseResponse.ResponseUri.AbsoluteUri } else { $w.BaseResponse.RequestMessage.RequestUri.AbsoluteUri }
$t = ($u -split '/releases/tag/')[1]
}
if ($t) {
$html = (Invoke-WebRequest -UseBasicParsing "https://github.com/$repo/releases/expanded_assets/$t").Content
$urls = @([regex]::Matches($html, 'href="(/[^"]*/releases/download/[^"]*)"') | ForEach-Object { "https://github.com" + $_.Groups[1].Value })
}
} catch { }
}
if ($urls) { New-Item -ItemType Directory -Force (Split-Path $key) | Out-Null; Set-Content $key $urls }
}
foreach ($u in $urls) { $n = [uri]::UnescapeDataString(($u -split '/')[-1]); if ($n -match $pattern) { return @{ name = $n; browser_download_url = $u } } }
return $null
}
$script:Quiet = @()
function Is-Inno($exe) { try { (Get-Item -LiteralPath $exe).VersionInfo.Comments -match 'Inno Setup' } catch { $false } }
function Run-Installer($name, $exe, $have) {
if (Is-Inno $exe) { $script:Quiet += @{ name = $name; exe = $exe; have = $have }; return $true }
Say "  $name's own installer opens: click through it (the defaults are fine)."
Start-Process $exe -Wait
return $false
}
function Install-Quiet {
if ($script:Quiet.Count -eq 0) { return }
Say "Installing $($script:Quiet.Count) plug-in(s) without their setup windows: Windows asks for permission once."
$run = ($script:Quiet | ForEach-Object { "Start-Process -Wait -FilePath '$($_.exe -replace "'", "''")' -ArgumentList '/VERYSILENT','/SUPPRESSMSGBOXES','/NORESTART','/SP-'" }) -join "; "
$asked = $true
try { Start-Process powershell -Verb RunAs -Wait -WindowStyle Hidden -ArgumentList @("-NoProfile", "-Command", $run) } catch { $asked = $false }
foreach ($q in $script:Quiet) {
$there = @($q.have | Where-Object { Test-Path $_ }).Count -gt 0
if (-not $there -and -not $asked) {
Say "  $($q.name)'s own installer opens: click through it (the defaults are fine)."
Start-Process $q.exe -Wait
$there = @($q.have | Where-Object { Test-Path $_ }).Count -gt 0
}
if ($there) { Ok "$($q.name) installed" } else { Warn "$($q.name) : not found where expected afterwards ($($q.have -join ' or ')); check it in REAPER's FX browser" }
}
$script:Quiet = @()
}
function Install-Plugin($name, $url, $want, $have) {
if ($NoApps) { return }
$there = { @($have | Where-Object { Test-Path $_ }).Count -gt 0 }
if (& $there) { Ok "$name is already installed"; return }
if ($url -is [scriptblock]) { $url = & $url }
if (-not $url) { Warn "$name : no download found on github.com, skipped (install it by hand if you like)"; return }
$file = Join-Path $env:TEMP ([uri]::UnescapeDataString(($url -split '/')[-1]))
Say "Downloading $name ($(Split-Path $file -Leaf)) ..."
try { Get-Genuine $url $file $want } catch { Warn "$name didn't download: $_"; return }
$script:downloads += $file
if ($file -match '\.exe$') {
if (Run-Installer $name $file $have) { return }
} elseif ($file -match '\.msi$') {
Say "  $name's installer runs (it may ask for permission)."
Start-Process msiexec -ArgumentList "/i `"$file`" /passive" -Wait
} else {
$x = Join-Path $env:TEMP ("bandsync_" + [guid]::NewGuid().ToString("N"))
Expand-Archive $file $x -Force
$fx = Join-Path $res "UserPlugins\FX"
New-Item -ItemType Directory -Force $fx | Out-Null
$vst3 = @(Get-ChildItem $x -Recurse -Filter *.vst3 | Where-Object { $_.FullName.Substring($x.Length) -notmatch '\.vst3\\.' })
$vst3 | ForEach-Object { Copy-Item $_.FullName (Join-Path $fx $_.Name) -Recurse -Force }
$exe = Get-ChildItem $x -Recurse -Filter *.exe | Select-Object -First 1
if ($vst3.Count -eq 0 -and $exe -and (Run-Installer $name $exe.FullName $have)) { return }
Remove-Item $x -Recurse -Force -ErrorAction SilentlyContinue
}
if (& $there) { Ok "$name installed" } else { Warn "$name : not found where expected afterwards ($($have -join ' or ')); check it in REAPER's FX browser" }
}
function Install-Hop($from, $common) {
if (-not (Test-Path -LiteralPath (Join-Path $from "StudioSync Hop.clap"))) { Warn "The StudioSync Hop plug-in isn't in this StudioSync download (plugin\dist): playing a collaborator's plug-ins needs it."; return }
$n = 0
foreach ($k in @(@("CLAP", "StudioSync Hop.clap"), @("VST3", "StudioSync Hop.vst3"))) {
$s = Join-Path $from $k[1]; $d = Join-Path (Join-Path $common $k[0]) $k[1]
if (-not (Test-Path -LiteralPath $s)) { continue }
$hash = { param($p) @(Get-ChildItem -LiteralPath $p -Recurse -File | ForEach-Object { $_.Name + " " + (Get-FileHash -LiteralPath $_.FullName).Hash }) }
if ((Test-Path -LiteralPath $d) -and ((& $hash $s) -join "|") -eq ((& $hash $d) -join "|")) { continue }
try {
New-Item -ItemType Directory -Force (Split-Path $d) | Out-Null
if (Test-Path -LiteralPath $d) { Remove-Item -LiteralPath $d -Recurse -Force -ErrorAction Stop }
Copy-Item -LiteralPath $s $d -Recurse -Force -ErrorAction Stop
$n++
} catch { Warn "StudioSync Hop couldn't be put in $(Split-Path $d) (REAPER may be using it): close REAPER and run this again."; return }
}
foreach ($doc in "LICENSE", "THIRD-PARTY-NOTICES.md") {
$s = Join-Path $from "..\..\..\$doc"
if (Test-Path -LiteralPath $s) { Copy-Item -LiteralPath $s (Join-Path $common "CLAP\StudioSync Hop $doc") -Force -ErrorAction SilentlyContinue }
}
if ($n) { Ok "StudioSync Hop plug-in installed (restart REAPER, or rescan plug-ins, so it finds it)" } else { Ok "StudioSync Hop plug-in is already installed" }
}
if ($wantPlugins) {
$vst3 = Join-Path $env:CommonProgramFiles "VST3"
Install-App "SurgeSynth.SurgeXT" "Surge XT" @((Join-Path $vst3 "Surge XT.vst3"), (Join-Path $vst3 "Surge Synth Team\Surge XT.vst3"))
Install-Plugin "Dexed" "https://github.com/asb2m10/dexed/releases/download/v1.1.1/Dexed-1.1.1-win.exe" "e045a4fe415b6b60d096550025e06792ee932b34b9e08c8021625afb25a70a1f" (Join-Path $vst3 "Dexed*")
Install-Plugin "Airwindows Consolidated" { (Release-Asset "baconpaul/airwin2rack" '^(?!.*windows7).*Windows-64bit-setup\.exe$' "DAWPlugin").browser_download_url } "Paul Walker" (Join-Path $vst3 "Airwindows*")
Install-Plugin "Dragonfly Reverb" "https://github.com/michaelwillis/dragonfly-reverb/releases/download/3.2.10/dragonfly-reverb-3.2.10-win64.zip" "ca5f35f9dcd9a33f06490d3c92f04061a1a798cb81257d5ca5851bdda0824c66" (Join-Path $res "UserPlugins\FX\Dragonfly*")
Install-Plugin "Chow Tape Model" "https://github.com/jatinchowdhury18/AnalogTapeModel/releases/download/v2.11.4/ChowTapeModel-Win-64bit-2.11.4.exe" "8ba6e91196067244837877d9ca4a8e4a1f5bfad60cf33fa699c8a5b41f1211bf" (Join-Path $vst3 "CHOW*")
Install-Plugin "BYOD (guitar and bass amps, tuner)" "https://github.com/Chowdhury-DSP/BYOD/releases/download/v1.3.0/BYOD-Win-64bit-1.3.0.exe" "a53fb65cedf90f7673e21ac2d12f5b0778f003ae7f2e34e6c4301854a738c36c" (Join-Path $vst3 "BYOD*")
Install-Plugin "ZL Equalizer 2" "https://github.com/ZL-Audio/ZLEqualizer/releases/download/1.4.2/ZL.Equalizer.2-1.4.2-Windows-x86-64.msi" "fd890296db3887443d9a0dc1133df80b0b0c504d94dc30bcd4cb85a57ffad4a9" (Join-Path $vst3 "ZL Equalizer*")
Install-Plugin "ZL Compressor" "https://github.com/ZL-Audio/ZLCompressor/releases/download/0.6.1/ZL.Compressor-0.6.1-Windows-x86-64.msi" "4e6e14da03cbd4513d890fac01889982e3cd96b2cdeb73678507a09b0c463f7f" (Join-Path $vst3 "ZL Compressor*")
Install-Plugin "ChowMatrix (delay)" "https://github.com/Chowdhury-DSP/ChowMatrix/releases/download/v1.3.0/ChowMatrix-Win-1.3.0.exe" "b1e2451ae66362bf82112e77fccc48a1233780b6cbfb58fe1a588b17a77456c5" (Join-Path $vst3 "ChowMatrix*")
Install-Plugin "CloudReverb (ambient reverb)" "https://github.com/xunil-cloud/CloudReverb/releases/download/v0.5/CloudReverb-v0.5-Windows-x86_64.zip" "2674dab0c2dd58bb98cc9acdb612cc411b5baa7d896db20127b21fc6a22868a2" (Join-Path $res "UserPlugins\FX\CloudReverb*")
Install-Plugin "OB-Xf (analog poly synth)" "https://github.com/surge-synthesizer/OB-Xf/releases/download/v1.1.1/ob-xf-Windows-v1.1.1.exe" "0f6bf53e84156a641e81c02ddd8b5d72236ddfd4799afe60b0ef0b643aeffc9b" @((Join-Path $vst3 "OB-Xf*"), (Join-Path $vst3 "Surge Synth Team\OB-Xf*"))
if ($wantExtras) {
Install-Plugin "Neural Amp Modeler" "https://github.com/sdatkinson/NeuralAmpModelerPlugin/releases/download/v0.7.13/NeuralAmpModeler-v0.7.13-win.zip" "8da37afde1f0797c773d6b8709da89bdda40c0e45f67cf3e4d87291e9b5e9da5" @((Join-Path $res "UserPlugins\FX\NeuralAmpModeler*"), (Join-Path $env:CommonProgramFiles "VST3\NeuralAmpModeler*"))
Install-Plugin "AIDA-X" "https://github.com/AidaDSP/AIDA-X/releases/download/1.1.1/AIDA-X-1.1.1-win64-installer.exe" "026730466aad607e86e57ff9d440e9d959570956d9fb3b314a9372dc9e758e50" (Join-Path $vst3 "AIDA-X*")
Install-Plugin "Odin 2" "https://github.com/TheWaveWarden/odin2/releases/download/v2.4.2/Odin2.4.2WinInstaller.exe" "492178a13e9f4c88704b7d68fc23c946f9fb295d6b3499beae7acf4a35e994d1" (Join-Path $vst3 "Odin2*")
Install-Plugin "SnapTune (vocal tuning)" "https://github.com/NicoFerni/snaptune/releases/download/v2.6.1/SnapTune-2.6.1-Windows.zip" "ca1b5c9f5ed75b47ccf59b42fa074df9ffa65a0a54f513282124b486edd397d3" (Join-Path $res "UserPlugins\FX\SnapTune*")
Install-Plugin "JC303 (303 bass)" "https://github.com/midilab/jc303/releases/download/v0.14.1/jc303-0.14.1-windows_x64-plugins.zip" "0ce97c9b099b8d5cb9e16a7f04e8d8014c55e0b7793b66b9b6b9396eb1bacfb7" (Join-Path $res "UserPlugins\FX\JC303*")
Install-Plugin "RipplerX (mallets, bells, plucks)" "https://github.com/tiagolr/ripplerx/releases/download/v1.5.20/ripplerx-win-v1.5.20.zip" "92c77095c8f0881a1763307cea3aae7a1ffad23a1aae800e6f51aa056998bda3" (Join-Path $res "UserPlugins\FX\RipplerX*")
Install-Plugin "Monique (mono synth)" "https://github.com/surge-synthesizer/monique-monosynth/releases/download/Nightly/MoniqueMonosynth-2024-08-07-df7d339-Windows-64bit.zip" "483d957388e5655639a1a43092ce0f9677e512ee016186a3110909112d99b9f4" (Join-Path $res "UserPlugins\FX\Monique*")
Install-App "plogue.sforzando" "sforzando (plays the piano below)"
$piano = Join-Path ([Environment]::GetFolderPath("MyDocuments")) "StudioSync Instruments\Salamander Grand Piano"
if (Test-Path $piano) { Ok "Salamander Grand piano is already there" } elseif (-not $NoApps) {
Say "Downloading the Salamander Grand piano (about 715 MB) ..."
$zip = Join-Path $env:TEMP "salamander.zip"
try {
Invoke-WebRequest "https://github.com/sfzinstruments/SalamanderGrandPiano/archive/refs/heads/master.zip" -OutFile $zip -UseBasicParsing
Expand-Archive $zip (Split-Path $piano) -Force
Rename-Item (Join-Path (Split-Path $piano) "SalamanderGrandPiano-master") $piano -ErrorAction SilentlyContinue
Remove-Item $zip -ErrorAction SilentlyContinue
Ok "Salamander Grand piano in $piano (load its .sfz file in sforzando)"
} catch { Warn "the piano didn't download: $_" }
}
$drums = Join-Path ([Environment]::GetFolderPath("MyDocuments")) "StudioSync Instruments\MuldjordKit drums"
if (Test-Path $drums) { Ok "MuldjordKit drums are already there" } elseif (-not $NoApps) {
Say "Downloading the MuldjordKit drums (about 330 MB) ..."
$zip = Join-Path $env:TEMP "muldjordkit.zip"
try {
Invoke-WebRequest "https://github.com/sfzinstruments/DrumGizmo.MuldjordKit/archive/refs/heads/master.zip" -OutFile $zip -UseBasicParsing
Expand-Archive $zip (Split-Path $drums) -Force
Rename-Item (Join-Path (Split-Path $drums) "DrumGizmo.MuldjordKit-master") $drums -ErrorAction SilentlyContinue
Remove-Item $zip -ErrorAction SilentlyContinue
Ok "MuldjordKit drums in $drums (load its .sfz file in sforzando)"
} catch { Warn "the drums didn't download: $_" }
}
$tellDecent = $true
}
Install-Quiet
Ok "plug-in pack done: restart REAPER so it finds them (a re-scan in Preferences shows them, but the studio's 'everyone has' list only takes them after a restart)"
}
$userPlugins = Join-Path $res "UserPlugins"
$need = @()
if (-not (Test-Path (Join-Path $userPlugins "reaper_reapack-x64.dll"))) { $need += @{ file = "reaper_reapack-x64.dll"; url = "https://github.com/cfillion/reapack/releases/download/v1.2.6/reaper_reapack-x64.dll"; want = "820ac691f9444d7c49c69413ac3dc264cde5204b4dd9a07d13ad9fefaa1243df" } }
if (-not (Get-ChildItem $userPlugins -Filter "reaper_js_ReaScriptAPI*" -ErrorAction SilentlyContinue)) { $need += @{ file = "reaper_js_ReaScriptAPI64.dll"; url = "https://raw.githubusercontent.com/juliansader/ReaExtensions/2100b96d99b8621f6145a0f02000036c23b3d938/js_ReaScriptAPI/v1.310/reaper_js_ReaScriptAPI64.dll"; want = "7231862247efcd935f14a648364f7808631cb99b0fd55eb5ed6af1fbf7405072" } }
if (-not (Get-ChildItem $userPlugins -Filter "reaper_sws*" -ErrorAction SilentlyContinue)) { $need += @{ file = "reaper_sws-x64.dll"; url = "https://github.com/reaper-oss/sws/releases/download/v2.14.0.7/reaper_sws-x64.dll"; want = "b52156735b21e523a755535b1e6f19887c8701cbe8fa96fbf90b6e7b4749d5f8" } }
if ($need.Count -gt 0) {
if (Get-Reaper) {
Say "REAPER has to restart to load its new extensions. Press Enter and REAPER is asked to close (it asks to save"
Say "anything unsaved first; it reopens your project afterwards), or close it yourself."
Read-Host | Out-Null
Get-Reaper | ForEach-Object { [void]$_.CloseMainWindow() }
$script:Reopen = $true
$waited = 0
while (Get-Reaper) {
Start-Sleep 1; $waited++
if ($waited % 30 -eq 0) {
Get-Reaper | ForEach-Object { [void]$_.CloseMainWindow() }
Say "Still waiting for REAPER to close (it may be scanning plug-ins, or waiting on a question: answer it if it asked one) ..."
}
}
}
New-Item -ItemType Directory -Force $userPlugins | Out-Null
foreach ($n in $need) {
$dest = Join-Path $userPlugins $n.file
try { Get-Genuine $n.url "$dest.part" $n.want; Move-Item -Force "$dest.part" $dest -ErrorAction Stop; Ok "$($n.file) installed" }
catch { Remove-Item -Force "$dest.part" -ErrorAction SilentlyContinue; Warn "$($n.file) didn't download ($_)" }
}
} else { Ok "ReaPack, js_ReaScriptAPI and SWS are already installed" }
$st = if ($stFound) { $stFound.exe } else { Join-Path $env:LOCALAPPDATA "Microsoft\WinGet\Links\syncthing.exe" }
if (-not (Test-Path $st)) { $c = Get-Command syncthing -ErrorAction SilentlyContinue; if ($c) { $st = $c.Source } }
if (-not (Test-Path $st) -and (Test-Path (Join-Path $env:LOCALAPPDATA "Programs\Syncthing\syncthing.exe"))) { $st = Join-Path $env:LOCALAPPDATA "Programs\Syncthing\syncthing.exe" }
if (-not (Test-Path $st)) {
$found = Get-ChildItem (Join-Path $env:LOCALAPPDATA "Microsoft\WinGet\Packages\Syncthing.Syncthing_*\syncthing-windows-*\syncthing.exe") -ErrorAction SilentlyContinue |
Sort-Object { try { [version]($_.Directory.Name -replace '^.*-v', '') } catch { [version]"0.0" } } | Select-Object -Last 1
if ($found) { $st = $found.FullName }
}
if (-not (Test-Path $st)) { Warn "Syncthing wasn't found: install it from syncthing.net and run this again."; exit 1 }
$stHome = if ($SyncthingHome) { $SyncthingHome } elseif ($stFound -and $stFound.home) { $stFound.home } else { "" }
$stHomeTold = if (-not $SyncthingHome) { $stHome } else { "" }
$homeArg = @(); if ($stHome) { $homeArg = @("--home", $stHome) }
function ST { $ErrorActionPreference = "Continue"; & $st @args @homeArg 2>&1 }
function STcli { $ErrorActionPreference = "Continue"; & $st cli @homeArg @args 2>&1 }
$cfgDir = if ($stHome) { $stHome } else { Join-Path $env:LOCALAPPDATA "Syncthing" }
if (-not (Test-Path (Join-Path $cfgDir "config.xml"))) { ST generate | Out-Null; Ok "Syncthing set up for the first time" }
$running = if ($SyncthingHome) { $false } else { [bool](Get-Process syncthing -ErrorAction SilentlyContinue) }
if (-not $running) {
$sargs = @("serve", "--no-browser"); if ($stHome) { $sargs += @("--home", "`"$stHome`"") }
Start-Process $st -ArgumentList $sargs -WindowStyle Hidden
Ok "Syncthing started (StudioSync's Live sync starts it from now on)"
Say "Windows Firewall may ask about Syncthing: press Allow (it says Allow access on older Windows; private networks are enough). Without it, changes still sync, only slower."
}
$up = $false
$tray = $running -and $stFound -and $stFound.tray
for ($i = 0; $i -lt $(if ($tray) { 5 } else { 60 }) -and -not $up; $i++) { $null = STcli show system; $up = $LASTEXITCODE -eq 0; if (-not $up) { Start-Sleep 1 } }
if (-not $up -and $tray) {
Warn "Syncthing here is run by SyncTrayzor, which gives it a new secret key every time it starts, so StudioSync can't talk to it. Quit SyncTrayzor (its tray icon > Exit) and untick its start with Windows (its Settings), then run this again: StudioSync then runs the same Syncthing itself, with the same folders and identity."
exit 1
}
if (-not $up) { Warn "Syncthing didn't answer; finish its setup by hand (see installer/SKILL.md)"; exit 1 }
if ($stFound -and $stFound.tray) { $script:trayNote = $true }
$myId = "$(ST device-id | Select-Object -Last 1)".Trim()
if ($myId -notmatch $idPattern) { $myId = [regex]::Match("$(STcli show system | Out-String)", '"myID":\s*"([A-Z0-9-]+)"').Groups[1].Value }
if (-not $Root -and $folderId) {
$had = "$(STcli config folders $folderId path get | Select-Object -First 1)".Trim()
if ($LASTEXITCODE -eq 0 -and $had -and (Test-Path $had) -and $had -ne $root) { $root = $had; Say "$bandName's shared folder is already here: $root" }
}
$root = $root.TrimEnd('\', '/')
New-Item -ItemType Directory -Force $root | Out-Null
$bj = Join-Path $root "_band\band.json"
if ($isHost -and -not (Test-Path $bj)) {
New-Item -ItemType Directory -Force (Join-Path $root "_band") | Out-Null
[IO.File]::WriteAllText($bj, (@{ name = $bandName; id = $folderId; drive = $driveName; owner = $user } | ConvertTo-Json -Compress))
}
$ign = Join-Path $root ".stignore"
if ($joining -and -not ((Test-Path $ign) -and (Select-String -Path $ign -Pattern '^// (StudioSync|BandSync) end$' -Quiet))) {
[IO.File]::AppendAllText($ign, ((@('// StudioSync: what this computer downloads (written by StudioSync, up to the line below)', '!/_*', '!/plugins', '!/drummaps', '!/*/session.json', '!/*/folder.json', '!/*/live.json', '!/*/invites', '!/*/inbox', '!/*/rooms/*/room.json', '!/*/rooms/*/summary', '!/*/rooms/*/status', '(?d)/*/*', '// StudioSync end') -join "`n") + "`n"))
Ok "this computer gets each song in full once it's opened (the rest: their listing)"
}
$folders = @(STcli config folders list)
if (-not ($folders | Where-Object { $_ })) { STcli config defaults folder path set (Split-Path $root) | Out-Null }
$label = "StudioSync $bandName"
if ($later) { }
elseif ($folders -notcontains $folderId) {
STcli config folders add --id $folderId --label $label --path $root | Out-Null
Ok "$bandName's shared folder -> $root"
} else { Ok "$bandName's shared folder is already set up" }
if (-not $later) {
STcli config folders $folderId order set smallestFirst | Out-Null
STcli config folders $folderId fswatcher-delays set 1 | Out-Null
}
STcli config devices $myId name set $user | Out-Null
if ($joining) {
$devices = STcli config devices list
if ($devices -notcontains $hostId) {
STcli config devices add --device-id $hostId --name "Collaborator" --introducer | Out-Null
}
$shared = STcli config folders $folderId devices list
if ($shared -notcontains $hostId) { STcli config folders $folderId devices add --device-id $hostId | Out-Null }
Ok "paired with your collaborator"
}
if ($wantLive -and $TsKey -and (Test-Path "$env:ProgramFiles\Tailscale\tailscale.exe")) {
$gst = $null; try { $ErrorActionPreference = "Continue"; $gst = & "$env:ProgramFiles\Tailscale\tailscale.exe" status --json --peers=false 2>$null | ConvertFrom-Json } catch { } finally { $ErrorActionPreference = "Stop" }
if ($gst -and @($gst.Self.Tags) -contains "tag:bandsync-guest") { $code = -1; Ok "Tailscale is already on the studio's network as a guest" }
else { $ErrorActionPreference = "Continue"; & "$env:ProgramFiles\Tailscale\tailscale.exe" login "--authkey=$TsKey" --timeout=120s 2>$null | Out-Null; $code = $LASTEXITCODE; $ErrorActionPreference = "Stop" }
if ($code -eq -1) { } elseif ($code -eq 0) { Ok "Tailscale joined the studio's network as a guest, until your invitation ends" } else { Warn "Tailscale couldn't join with the invitation's key (it works once, within 2 days of the invitation): ask for a new invitation." }
}
$work = Join-Path $env:TEMP "studiosync_setup"
Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force $work | Out-Null
if ($Tag -eq "main") {
try {
$idx = (Invoke-WebRequest -UseBasicParsing "https://github.com/$Repo/raw/main/index.xml").Content
$own = [regex]::Match($idx, '(?s)<reapack name="StudioSync\.lua".*?</reapack>').Value
$vers = [regex]::Matches($own, 'version name="([0-9.]+)"') | ForEach-Object { $_.Groups[1].Value }
if ($vers) { $Tag = "v" + ($vers | Sort-Object { [version]$_ } | Select-Object -Last 1) }
} catch { }
if ($Tag -eq "main") { $Tag = [regex]::Match("github.com/FmsJay/studiosync/raw/v0.76.0/installer/install_windows.ps1", "raw/(v[0-9.]+)/").Groups[1].Value }
}
$zipRef = if ($Tag -match '^v[0-9]') { "tags/$Tag" } else { "heads/$Tag" }
try { Invoke-WebRequest -UseBasicParsing "https://codeload.github.com/$Repo/zip/refs/$zipRef" -OutFile (Join-Path $work "bandsync.zip") }
catch { Warn "StudioSync's scripts didn't download ($($_.Exception.Message)). Check the internet connection, then run this again."; exit 1 }
Expand-Archive (Join-Path $work "bandsync.zip") $work
$src = Get-ChildItem $work -Directory | Select-Object -First 1
$helper = Join-Path $src.FullName "installer\studiosync_setup.lua"
if (-not $NoApps) { Install-Hop (Join-Path $src.FullName "plugin\dist\windows-x64") (Join-Path $env:LOCALAPPDATA "Programs\Common") }
$utf8 = New-Object System.Text.UTF8Encoding($false)
function Request($mode) {
$req = @{ sync_root = ($root -replace '\\', '/'); user = $user; mode = $mode; repo_url = "https://github.com/$Repo/raw/main/index.xml"; open_panel = ($mode -eq "verify"); jsfx = [bool]$wantPlugins; reapersona = [bool]$wantPersona; persona = $persona
syncthing_path = ($st -replace '\\', '/'); syncthing_home = ($stHomeTold -replace '\\', '/'); band_id = $(if ($joining) { $folderId } else { "" }); band_name = $(if ($joining) { $bandName } else { "" }) }
if ($joining -and $TsInvite -match "^$tsLink$") { $req.ts_invite = $TsInvite }
if ($joining) { $req.host_id = $hostId }
$req = $req | ConvertTo-Json
[IO.File]::WriteAllText((Join-Path (Split-Path $helper) "studiosync_setup.json"), $req, $utf8)
$result = Join-Path (Split-Path $helper) "studiosync_setup_result.json"
Remove-Item $result -ErrorAction SilentlyContinue
if ($script:Reopen -and -not (Get-Reaper)) {
Start-Process $reaper
for ($i = 0; $i -lt 60 -and -not (Get-Reaper | Where-Object { $_.MainWindowHandle -ne 0 }); $i++) { Start-Sleep 1 }
Start-Sleep 5
}
$once = @(if ($ReaperExe) { "-newinst", "-cfgfile", "`"$res\reaper.ini`"" } else { "-nonewinst" })
$started = Join-Path (Split-Path $helper) "studiosync_setup_started"
Remove-Item $started -ErrorAction SilentlyContinue
$wasUp = -not $ReaperExe -and [bool](Get-Reaper | Where-Object { $_.MainWindowHandle -ne 0 })
Start-Process $reaper -ArgumentList ($once + "`"$helper`"")
$script:Gone = $false
$asked = 1
$at = $null
for ($i = 0; -not (Test-Path $result); $i++) {
Start-Sleep 1
if ($null -eq $at -and (Test-Path $started)) { $at = $i }
if ($null -ne $at) { if ($i - $at -gt 420) { break } } elseif ($i -gt 2700) { break }
if ($null -eq $at -and $i -gt 90 -and $i % 120 -eq 0) { Say "Still waiting ($([int]($i / 60)) minutes). A first start scans every plug-in on this PC before anything else runs: 10 minutes or more with a big collection (REAPER's window names each one), and its questions may be hidden behind other windows. Nothing is stuck while REAPER is open." }
if ($wasUp -and $asked -lt 4 -and $i -eq 20 * $asked -and -not (Test-Path $started)) {
Say "REAPER hasn't picked up the setup step yet: handing it over again."
Start-Process $reaper -ArgumentList ($once + "`"$helper`"")
$asked++
}
if ($i -gt 15 -and -not (Get-Reaper)) { $script:Gone = $true; break }
if ($i -eq 90) { Say "Still waiting for StudioSync to arrive through ReaPack. Look in REAPER for its first-start windows and answer them: 'select your audio device now?' (No is fine: Preferences > Audio later), then OK on ReaPack's Manage repositories, Notice and Transaction report. Tailscale's welcome window or a firewall question may be covering them: close or answer it." }
}
if (-not (Test-Path $result)) { return $null }
Start-Sleep -Milliseconds 300
return Get-Content $result -Raw | ConvertFrom-Json
}
if ($NoReaper) { Ok "stopping before REAPER, as asked. This computer's Syncthing ID: $myId"; exit 0 }
Say "Setting up StudioSync inside REAPER. REAPER opens now; the first time, it scans your plug-ins and asks a few things, which need answering:"
Say "  'Select your audio device now?': No is fine for now (pick your audio interface in Preferences > Audio before you play). ReaPack's 'Manage repositories' and 'Transaction report': OK."
Say "  If Tailscale's welcome window covers them, close it. This window carries on by itself once StudioSync has arrived."
$r = Request $Scripts
$pending = $false
if (-not $r) {
if ($script:Gone) { Warn "REAPER closed unexpectedly during setup. Open REAPER (and your project: File > Recent projects), then run this again."; exit 1 }
$pending = $true
if (Test-Path (Join-Path (Split-Path $helper) "studiosync_setup_started")) { Warn "StudioSync's setup step is still running inside REAPER (ReaPack is taking its time): it finishes by itself, and StudioSync's window opens when it's done." }
else { Warn "REAPER hasn't got to StudioSync's setup step yet: it's still on its first-start windows (the audio device, ReaPack's Manage repositories, Notice and Transaction report), which Tailscale's welcome window or a firewall question may be hiding. Answer them: setup then carries on by itself, and StudioSync's window opens when it's done." }
Warn "Run this again only if StudioSync's window never appears."
}
foreach ($s in $r.steps) { if ($s.ok) { Ok "$($s.name): $($s.detail)" } else { Warn "$($s.name): $($s.detail)" } }
$count = [int]$r.registered_actions
if ($pending) { } elseif ($count -ge 5) { Ok "StudioSync $($r.version) installed: $count actions (StudioSync's window opens in REAPER)" } else { Warn "StudioSync's scripts haven't arrived yet: in REAPER, Extensions > ReaPack > Synchronize packages" }
$left = @()
if ($r.persona_note) { $left += $r.persona_note }
if ($tellDecent) { $left += "Decent Sampler (free sampler with lots of free instruments) can't be installed for you: its maker asks for an email address first. Get it at decentsamples.com/product/decent-sampler-plugin." }
$peers = @()
try {
$x = [xml](Get-Content (Join-Path $cfgDir "config.xml"))
$c = Invoke-RestMethod -TimeoutSec 5 -Uri ("http://" + $x.configuration.gui.address + "/rest/system/connections") -Headers @{ "X-API-Key" = $x.configuration.gui.apikey }
$peers = @($c.connections.PSObject.Properties | Where-Object { $_.Value.connected } | ForEach-Object { $_.Name })
} catch { }
function Wait-Until($test) {
while (-not (& $test)) {
for ($i = 0; $i -lt 30; $i++) {
if ([Console]::KeyAvailable) { $null = [Console]::ReadKey($true); return [bool](& $test) }
Start-Sleep -Milliseconds 100
}
}
return $true
}
if ($isHost) {
$left += "To bring in a collaborator: StudioSync's Studio page > Invite collaborators, and send them what it copies (their installer is then already paired with you). When they've run it, a note in StudioSync's window says 'Let them in': press it."
$left += "(Your Syncthing device ID, if they ask for it:  $myId)"
}
if ($wantLive) {
$ts = "$env:ProgramFiles\Tailscale\tailscale.exe"
$tsSt = $null
$tagged = $false
if ((Test-Path $ts) -and $TsKey) {
$tagged = $true
} elseif (Test-Path $ts) {
try { $ErrorActionPreference = "Continue"; $tsSt = & $ts status --json 2>$null | ConvertFrom-Json } catch { } finally { $ErrorActionPreference = "Stop" }
$tagged = $tsSt -and (@($tsSt.Self.Tags) -contains "tag:bandsync" -or ($tsSt.BackendState -eq "Running" -and -not $tsSt.Self.KeyExpiry))
if ($tagged) { Ok "Tailscale signed in, and stays signed in" }
elseif ($tsSt -and $tsSt.BackendState -eq "Running") {
Ok "Tailscale is signed in (it signs out by itself every few months: see below to keep it signed in)"
} elseif (-not $isHost) {
$left += "Tailscale (optional: Hop, listening links and a few other extras need it): press Get Tailscale on StudioSync's Studio page. It opens your invitation to the studio's network and the sign-in."
$tagged = $true
} else {
function Ts-Up($argv) {
$out = Join-Path $env:TEMP "bandsync_ts_up.txt"
Set-Content $out ""
$p = Start-Process -FilePath $ts -ArgumentList (@("up") + $argv) -RedirectStandardError $out -NoNewWindow -PassThru
$null = $p.Handle
$url = $null
for ($i = 0; $i -lt 30 -and -not $url -and -not $p.HasExited; $i++) {
Start-Sleep 1
$m = Select-String -Path $out -Pattern 'https://login\.tailscale\.com/\S+' | Select-Object -First 1
if ($m) { $url = $m.Matches[0].Value }
}
if ($url) { Start-Process $url }
$p.WaitForExit()
return $p.ExitCode
}
Say "Signing in to Tailscale: a browser page opens; sign in there (a free account: the one your studio's Tailscale uses, if it has one)."
if ((Ts-Up @("--reset", "--timeout=300s")) -eq 0) { Ok "Tailscale signed in" }
else { Warn "Tailscale sign-in didn't finish: open Tailscale from the Start menu (or its taskbar icon) and sign in." }
}
}
if (Test-Path $ts) {
$tsNow = { try { $ErrorActionPreference = "Continue"; & $ts status --json 2>$null | ConvertFrom-Json } catch { $null } finally { $ErrorActionPreference = "Stop" } }
if (-not $tagged -and -not ((& $tsNow).BackendState -eq "Running")) {
Say "Sign in to Tailscale now (its taskbar icon > Log in). Waiting for it; press any key to skip and do it later."
if (Wait-Until { (& $tsNow).BackendState -eq "Running" }) { Ok "Tailscale signed in" }
}
$tsAsked = Join-Path $env:LOCALAPPDATA "StudioSync\tailscale-expiry-asked"
if (-not $tagged -and (& $tsNow).BackendState -eq "Running" -and (& $tsNow).Self.KeyExpiry -and -not (Test-Path $tsAsked)) {
New-Item -ItemType File -Force $tsAsked | Out-Null
Say "One click keeps this PC signed in to Tailscale for good. In the page that opens: this PC's ... menu >"
Say "Disable key expiry. Waiting for it; press any key to skip (it then signs out by itself every few months)."
Start-Process "https://login.tailscale.com/admin/machines"
if (Wait-Until { -not (& $tsNow).Self.KeyExpiry }) { Ok "Tailscale stays signed in"; $tagged = $true }
}
}
if (-not $tagged -and (Test-Path $ts) -and (& $tsNow).BackendState -eq "Running") {
$left += "Tailscale: at login.tailscale.com/admin/machines > this PC > ... > Disable key expiry (otherwise it signs out every few months, maybe right before a session)."
} elseif (-not $tagged) {
$left += "Tailscale (skipped above): sign in from its taskbar icon, then at login.tailscale.com/admin/machines > this PC > ... > Disable key expiry (otherwise it signs out every few months, maybe right before a session)."
}
if ($isHost) {
$left += "Tailscale, once for the whole studio (if not done yet): in REAPER, StudioSync's window > Settings > Advanced: add a Tailscale access token, then press Set up the tags (it adds the policy line for you)."
$left += "  Then each collaborator's installer signs their machine in as a studio machine that never has to sign in again."
}
}
if ($wantSolo) {
$myDrive = {
$all = @(foreach ($l in [char[]](67..90)) { $d = [string]$l + ":\My Drive"; if (Test-Path $d) { $d } })
$band = @($all | Where-Object { Test-Path "$_\$driveName" })
if ($band) { $band[0] } elseif ($all) { $all[0] } else { $null }
}
$driveOk = $false
if ($later) {
$driveOk = $true
}
elseif (-not $isHost -and -not ((& $myDrive) -and (Test-Path "$(& $myDrive)\$driveName"))) {
$driveOk = $true
$left += "Google Drive (the studio's backup copy, optional): once it's shared with you, at drive.google.com: Shared with me > right-click '$driveName' > Organize > Add shortcut > My Drive."
}
elseif (-not (& $myDrive)) {
Say "Sign in to Google Drive (its window, or its taskbar icon), with the Google account the studio's Drive folder is shared with (yours, or the studio's own account if you have one). Waiting for it; press any key to skip."
$null = Wait-Until { & $myDrive }
}
$md = & $myDrive
if ($driveOk) { }
elseif ($md -and (Test-Path "$md\$driveName")) { Ok "Google Drive: the studio's '$driveName' folder is there"; $driveOk = $true }
elseif ($md -and $isHost) { New-Item -ItemType Directory "$md\$driveName" | Out-Null; Ok "Google Drive: made '$driveName' in your My Drive"; $driveOk = $true }
elseif ($md) {
Say "Add the studio's Drive folder: in the page that opens, right-click '$driveName' > Organize > Add shortcut > My Drive."
Say "(If it isn't there yet, whoever set up first shares it with you.) Waiting; press any key to skip."
Start-Process "https://drive.google.com/drive/shared-with-me"
if (Wait-Until { Test-Path "$md\$driveName" }) { Ok "Google Drive: the studio's '$driveName' folder is there"; $driveOk = $true }
}
if ($isHost -and $driveOk) { $left += "Google Drive: share the '$driveName' folder in your My Drive with each collaborator (Editor), at drive.google.com." }
elseif (-not $driveOk) { $left += "Google Drive (skipped above): sign in, then at drive.google.com: Shared with me > right-click '$driveName' > Organize > Add shortcut > My Drive." }
}
if ($isHost) { $left += "In REAPER, open your song's project: StudioSync's Studio page offers to share it with your studio." }
elseif ($later) { $left += "When you want a studio: StudioSync's Studio page (in REAPER) has Start a studio, and Join a studio for an invitation someone sends you." }
elseif (Test-Path (Join-Path $root "_band\band.json")) { $left += "You're already in ${bandName}: nothing more to do here. In REAPER, open a project on StudioSync's Studio page." }
elseif ($peers -contains $hostId) { $left += "You're connected to whoever invited you: once they press 'Let you in', the studio's projects arrive by themselves: in REAPER, open one on StudioSync's Studio page." }
else { $left += "Tell whoever invited you that you're set up: they press 'Let $user in' in their StudioSync window (or add your Syncthing ID by hand: $myId). Then the studio's projects arrive by themselves: in REAPER, open one on StudioSync's Studio page." }
if ($script:trayNote) { $left += "SyncTrayzor is installed: if it starts with Windows, the Syncthing it runs has a secret key StudioSync can't read. In SyncTrayzor's Settings, untick its start with Windows: StudioSync starts the same Syncthing itself." }
foreach ($d in $script:downloads) { Remove-Item -Force $d -ErrorAction SilentlyContinue }
if (-not $pending) { Remove-Item -Recurse -Force (Join-Path $env:TEMP "studiosync_setup") -ErrorAction SilentlyContinue }
Write-Host ""
Say "Done. What's left (these need you):"
foreach ($l in $left) { Write-Host "  - $l" }
