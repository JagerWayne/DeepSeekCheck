# core: API key, shared state, themes, settings.ini, history.csv.  (dot-sourced by DSBalance.ps1)

# API key: api.txt (DPAPI-encrypted, current Windows user only), else env var DEEPSEEK_API_KEY.
$keyFile = Join-Path $root 'api.txt'
$key = $env:DEEPSEEK_API_KEY
if (Test-Path $keyFile) {
    try { $key = [Net.NetworkCredential]::new('', (Get-Content $keyFile | ConvertTo-SecureString)).Password } catch { $key = $null }
}
function Read-ApiKey {   # setup window: link button to the keys page + key field; returns '' if cancelled
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    $f = New-Object Windows.Forms.Form
    $f.Text = 'DeepSeekCheck setup'; $f.ClientSize = New-Object Drawing.Size 400, 195
    $f.FormBorderStyle = 'FixedDialog'; $f.MaximizeBox = $false; $f.MinimizeBox = $false
    $f.StartPosition = 'CenterScreen'; $f.TopMost = $true; $f.Font = New-Object Drawing.Font 'Segoe UI', ([single]9)
    $l = New-Object Windows.Forms.Label
    $l.SetBounds(14, 12, 372, 50)
    $l.Text = 'No API key found. Create one on the DeepSeek platform, then paste it below. It is saved encrypted in api.txt and only your Windows user can read it.'
    $b = New-Object Windows.Forms.Button
    $b.Text = 'Open API keys page'; $b.SetBounds(14, 70, 160, 28)
    $b.add_Click({ Start-Process 'https://platform.deepseek.com/api_keys' })
    $t = New-Object Windows.Forms.TextBox
    $t.SetBounds(14, 110, 372, 24); $t.UseSystemPasswordChar = $true
    $ok = New-Object Windows.Forms.Button
    $ok.Text = 'Save'; $ok.SetBounds(226, 152, 78, 28); $ok.DialogResult = 'OK'
    $no = New-Object Windows.Forms.Button
    $no.Text = 'Cancel'; $no.SetBounds(308, 152, 78, 28); $no.DialogResult = 'Cancel'
    $f.AcceptButton = $ok; $f.CancelButton = $no
    $f.Controls.AddRange(@($l, $b, $t, $ok, $no))
    $r = $f.ShowDialog(); $v = $t.Text.Trim(); $f.Dispose()
    if ($r -eq 'OK') { $v } else { '' }
}
if (-not $key) {
    # First run (or api.txt unreadable, e.g. copied from another PC): ask once and store it encrypted.
    $key = Read-ApiKey
    if (-not $key) { exit 1 }
    ConvertTo-SecureString $key -AsPlainText -Force | ConvertFrom-SecureString | Set-Content $keyFile -Encoding ascii
}

Add-Type -Namespace Win -Name Native -MemberDefinition '[DllImport("user32.dll")] public static extern bool DestroyIcon(IntPtr h);'

$inv = [Globalization.CultureInfo]::InvariantCulture
$script:d = $null       # last good API result: total/granted/topped/currency/available
$script:err = $null     # last error message, if any
$script:ms = 0          # last request latency
$script:stamp = $null   # last successful update time
$script:start = $null   # balance at first sample (for "spent this session")
$script:base = $null    # baseline sample for burn rate, reset on top-up
$script:trend = 0       # -1 last change was a spend, 1 a top-up
$script:pulse = $null   # 'down' / 'up' while the number briefly flashes after a change
$script:sparkPts = @()
$script:dailyV = $null; $script:dailyL = $null
$script:accent = [Drawing.Color]::FromArgb(30, 60, 160)

# Window telemetry toggles (right-click menu)
$script:show = [ordered]@{ Split = $true; Session = $true; Burn = $true; Runway = $true; Rate = $true; Api = $false; Spark = $true; Bars = $false }
$titles = @{ Split = 'Paid / granted split'; Session = 'Spent this session'; Burn = 'Burn rate (per hour)'; Runway = 'Estimated runway'; Rate = 'Peak / off-peak icon'; Api = 'API latency / last update'; Spark = 'Balance graph (24 h)'; Bars = 'Daily spend bars (7 days)' }

# Themes (RGB) and status colours
$themes = [ordered]@{
    Dark   = @{ bg = 24, 26, 32;   fg = 255, 255, 255; sub = 192, 192, 192; line = 70, 74, 86 }
    Light  = @{ bg = 242, 244, 247; fg = 20, 22, 26;    sub = 80, 86, 96;    line = 190, 196, 206 }
    Blue   = @{ bg = 14, 30, 62;   fg = 255, 255, 255; sub = 170, 190, 230; line = 50, 80, 140 }
    Purple = @{ bg = 34, 20, 54;   fg = 255, 255, 255; sub = 200, 180, 235; line = 90, 60, 140 }
    Green  = @{ bg = 8, 22, 12;    fg = 110, 255, 140; sub = 90, 200, 110;  line = 30, 90, 45 }
}
$statusRgb = @{ none = 30, 60, 160; ok = 34, 150, 80; warn = 214, 150, 20; low = 200, 40, 40 }
function Get-Rgb($a) { [Drawing.Color]::FromArgb($a[0], $a[1], $a[2]) }

# --- settings.ini (next to the script; every change is saved; unknown/missing keys fall back to defaults) ---
$iniFile = Join-Path $root 'settings.ini'
$cfg = @{}
if (Test-Path $iniFile) {
    foreach ($l in Get-Content $iniFile) { if ($l -match '^\s*([^=;\[]+?)\s*=\s*(.*?)\s*$') { $cfg[$Matches[1]] = $Matches[2] } }
}
function Get-Int($name, $def, $min, $max) {
    $v = 0
    if ([int]::TryParse($cfg[$name], [ref]$v)) { [Math]::Min($max, [Math]::Max($min, $v)) } else { $def }
}
foreach ($k in @($script:show.Keys)) { if ($cfg.ContainsKey($k)) { $script:show[$k] = ($cfg[$k] -eq '1') } }
$interval = Get-Int 'Interval' 60 15 300; if ($interval -notin 15, 30, 60, 300) { $interval = 60 }
$opacity = Get-Int 'Opacity' 95 10 100   # percent, minimum 10
$topmost = (Get-Int 'TopMost' 1 0 1) -eq 1
$script:alertAt = Get-Int 'AlertAt' 2 0 100000          # alert when balance <= this; 0 = off
$script:alertSound = (Get-Int 'AlertSound' 1 0 1) -eq 1
$script:alertVisual = (Get-Int 'AlertVisual' 1 0 1) -eq 1
$script:autoUpdate = (Get-Int 'AutoUpdate' 1 0 1) -eq 1
$script:alerted = $false   # already alerted for the current low-balance spell
$script:low = $false
$script:theme = if ($cfg.ContainsKey('Theme') -and $themes.Contains($cfg['Theme'])) { $cfg['Theme'] } else { 'Dark' }
$script:fontSize = Get-Int 'FontSize' 2 1 3
$script:compact = (Get-Int 'Compact' 0 0 1) -eq 1
$script:fade = (Get-Int 'Fade' 0 0 1) -eq 1
$script:lock = (Get-Int 'Lock' 0 0 1) -eq 1
$script:iconStyle = if ($cfg['IconStyle'] -eq 'Ring') { 'Ring' } else { 'Number' }

function Save-Settings {
    $o = @('[settings]')
    foreach ($k in $script:show.Keys) { $o += "$k=$([int]$script:show[$k])" }
    $o += "Interval=$($timer.Interval / 1000)", "Opacity=$($bar.Value)", "TopMost=$([int]$form.TopMost)", "AlertAt=$($script:alertAt)", "AlertSound=$([int]$script:alertSound)", "AlertVisual=$([int]$script:alertVisual)", "AutoUpdate=$([int]$script:autoUpdate)"
    $o += "Theme=$($script:theme)", "FontSize=$($script:fontSize)", "Compact=$([int]$script:compact)", "Fade=$([int]$script:fade)", "Lock=$([int]$script:lock)", "IconStyle=$($script:iconStyle)"
    $o += "X=$($form.Left)", "Y=$($form.Top)"
    $o | Set-Content $iniFile -Encoding ascii
}

# --- history.csv: balance samples (UTC time, value) for the graph, spend bars and burn rate across restarts ---
$histFile = Join-Path $root 'history.csv'
$script:hist = New-Object Collections.Generic.List[object]
if (Test-Path $histFile) {
    foreach ($l in Get-Content $histFile) {
        $f = $l -split ','
        if ($f.Count -eq 2) { try { $script:hist.Add([pscustomobject]@{ t = [DateTime]::Parse($f[0], $inv, 'RoundtripKind'); v = [double]::Parse($f[1], $inv) }) } catch {} }
    }
}
function Update-HistMax { $script:histMax = 0.0; foreach ($p in $script:hist) { if ($p.v -gt $script:histMax) { $script:histMax = $p.v } } }
Update-HistMax

function Add-History([double]$v) {
    $now = [DateTime]::UtcNow
    $last = if ($script:hist.Count) { $script:hist[$script:hist.Count - 1] } else { $null }
    # store on change, or at least every 15 minutes
    if ($last -and [Math]::Abs($last.v - $v) -lt 1e-9 -and ($now - $last.t).TotalMinutes -lt 15) { return }
    $script:hist.Add([pscustomobject]@{ t = $now; v = $v })
    if ($v -gt $script:histMax) { $script:histMax = $v }
    try {
        Add-Content $histFile ('{0},{1}' -f $now.ToString('o'), $v.ToString('R', $inv)) -Encoding ascii
        if ($script:hist.Count -gt 6000) {   # keep the file bounded
            $script:hist.RemoveRange(0, 2000); Update-HistMax
            $script:hist | ForEach-Object { '{0},{1}' -f $_.t.ToString('o'), $_.v.ToString('R', $inv) } | Set-Content $histFile -Encoding ascii
        }
    } catch {}
}

# Burn-rate baseline from history: walk back until a top-up or 24 h
function Get-Baseline([double]$total, [datetime]$now) {
    $b = @{ t = $now; v = $total }
    $cut = [DateTime]::UtcNow.AddHours(-24)
    for ($i = $script:hist.Count - 1; $i -ge 0; $i--) {
        $p = $script:hist[$i]
        if ($p.t -lt $cut -or $p.v -lt $b.v - 1e-9) { break }
        $b = @{ t = $p.t.ToLocalTime(); v = $p.v }
    }
    $b
}

function Get-Daily {   # spend per day for the last 7 days (sum of balance drops)
    $days = @{}
    for ($i = 1; $i -lt $script:hist.Count; $i++) {
        $a = $script:hist[$i - 1]; $b = $script:hist[$i]
        if ($b.v -lt $a.v) { $k = $b.t.ToLocalTime().Date; $days[$k] = [double]$days[$k] + ($a.v - $b.v) }
    }
    $vals = @(); $lbl = @()
    foreach ($n in 6..0) {
        $day = (Get-Date).Date.AddDays(-$n)
        $vals += [double]$days[$day]; $lbl += $day.ToString('ddd').Substring(0, 2)
    }
    $script:dailyV = $vals; $script:dailyL = $lbl
}

function Get-Status {
    $d = $script:d
    if (-not $d -or $script:alertAt -le 0) { return 'none' }
    if ($d.total -le $script:alertAt) { return 'low' }
    if ($d.total -le $script:alertAt * 2) { return 'warn' }
    'ok'
}
