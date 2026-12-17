# DeepSeek balance: tray icon + draggable floating window. Needs env var DEEPSEEK_API_KEY.
# Run hidden: powershell -WindowStyle Hidden -ExecutionPolicy Bypass -File DSBalance.ps1
Add-Type -AssemblyName System.Windows.Forms, System.Drawing

# Version line must stay exactly "$appVersion = 'x.y.z'" at line start: the updater reads it from GitHub.
$appVersion = '1.2.0'
$updateUrl = 'https://raw.githubusercontent.com/JagerWayne/DeepSeekCheck/main/DSBalance.ps1'

# Key comes from api.txt (DPAPI-encrypted, current Windows user only), else the env var.
$keyFile = Join-Path $PSScriptRoot 'api.txt'
$key = $env:DEEPSEEK_API_KEY
if (Test-Path $keyFile) {
    try { $key = [Net.NetworkCredential]::new('', (Get-Content $keyFile | ConvertTo-SecureString)).Password } catch { $key = $null }
}
if (-not $key) {
    # First run (or api.txt unreadable, e.g. copied from another PC): ask once and store it encrypted.
    Add-Type -AssemblyName Microsoft.VisualBasic
    $key = [Microsoft.VisualBasic.Interaction]::InputBox('Paste your DeepSeek API key (from platform.deepseek.com). It is saved encrypted in api.txt and only your Windows user can read it.', 'DeepSeekCheck setup').Trim()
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

# Window telemetry toggles (right-click menu)
$script:show = [ordered]@{ Split = $true; Session = $true; Burn = $true; Runway = $true; Api = $false }
$titles = @{ Split = 'Paid / granted split'; Session = 'Spent this session'; Burn = 'Burn rate (per hour)'; Runway = 'Estimated runway'; Api = 'API latency / last update' }

# --- settings.ini (next to the script; every change is saved) ---
$iniFile = Join-Path $PSScriptRoot 'settings.ini'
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

function Save-Settings {
    $o = @('[settings]')
    foreach ($k in $script:show.Keys) { $o += "$k=$([int]$script:show[$k])" }
    $o += "Interval=$($timer.Interval / 1000)", "Opacity=$($bar.Value)", "TopMost=$([int]$form.TopMost)", "AlertAt=$($script:alertAt)", "AlertSound=$([int]$script:alertSound)", "AlertVisual=$([int]$script:alertVisual)", "AutoUpdate=$([int]$script:autoUpdate)", "X=$($form.Left)", "Y=$($form.Top)"
    $o | Set-Content $iniFile -Encoding ascii
}

function New-TextIcon([string]$text, [bool]$low) {
    $bmp = New-Object Drawing.Bitmap 32, 32
    $g = [Drawing.Graphics]::FromImage($bmp)
    $g.TextRenderingHint = 'AntiAliasGridFit'
    $g.Clear($(if ($low) { [Drawing.Color]::FromArgb(200, 40, 40) } else { [Drawing.Color]::FromArgb(30, 60, 160) }))
    $font = New-Object Drawing.Font 'Segoe UI', ([single]$(if ($text.Length -gt 4) { 12 } else { 15 })), ([Drawing.FontStyle]::Bold), ([Drawing.GraphicsUnit]::Pixel)
    $fmt = New-Object Drawing.StringFormat
    $fmt.Alignment = 'Center'; $fmt.LineAlignment = 'Center'
    $g.DrawString($text, $font, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF 0, 0, 32, 32), $fmt)
    $g.Dispose()
    $h = $bmp.GetHicon()
    $icon = [Drawing.Icon]::FromHandle($h).Clone()
    [Win.Native]::DestroyIcon($h) | Out-Null
    $bmp.Dispose()
    $icon
}

# --- floating window ---
$form = New-Object Windows.Forms.Form
$form.FormBorderStyle = 'None'; $form.TopMost = $topmost; $form.ShowInTaskbar = $false
$form.StartPosition = 'Manual'; $form.BackColor = [Drawing.Color]::FromArgb(24, 26, 32); $form.Opacity = $opacity / 100

$big = New-Object Windows.Forms.Label
$big.Font = New-Object Drawing.Font 'Segoe UI', ([single]18), ([Drawing.FontStyle]::Bold)
$big.ForeColor = [Drawing.Color]::White; $big.Location = '10,6'; $big.Text = '...'
$info = New-Object Windows.Forms.Label
$info.Font = New-Object Drawing.Font 'Consolas', ([single]9), ([Drawing.FontStyle]::Regular)
$info.ForeColor = [Drawing.Color]::Silver
foreach ($c in $big, $info) { $c.AutoSize = $false; $form.Controls.Add($c) }

# Drag anywhere on the window
$script:grab = $null
$down = { param($s, $e) if ($e.Button -eq 'Left') { $p = [Windows.Forms.Cursor]::Position; $script:grab = New-Object Drawing.Point ($p.X - $form.Left), ($p.Y - $form.Top) } }
$move = { param($s, $e) if ($e.Button -eq 'Left' -and $script:grab) { $p = [Windows.Forms.Cursor]::Position; $form.Location = New-Object Drawing.Point ($p.X - $script:grab.X), ($p.Y - $script:grab.Y) } }
$up = { param($s, $e) if ($script:grab) { $script:grab = $null; Save-Settings } }
foreach ($c in $form, $big, $info) { $c.add_MouseDown($down); $c.add_MouseMove($move); $c.add_MouseUp($up) }

function Format-Span([double]$h) {
    if ($h -ge 48) { '{0:0.0} days' -f ($h / 24) } elseif ($h -ge 1) { '{0:0.0} h' -f $h } else { '{0:0} min' -f ($h * 60) }
}

function Update-View {
    $d = $script:d
    if (-not $d) { $big.Text = if ($script:err) { 'error' } else { '...' }; $info.Text = [string]$script:err }
    else {
        $big.Text = '{0:0.00} {1}' -f $d.total, $d.currency
        $big.ForeColor = if ($d.available -and -not $script:low) { [Drawing.Color]::White } else { [Drawing.Color]::Tomato }
        $lines = @()
        $el = ($script:stamp - $script:base.t).TotalHours
        $rate = if ($el -ge 0.05) { ($script:base.v - $d.total) / $el } else { $null }
        if ($script:show.Split) { $lines += 'Paid {0} / Free {1}' -f $d.topped, $d.granted }
        if ($script:show.Session) { $lines += 'Spent    {0:0.0000}' -f ($script:start - $d.total) }
        if ($script:show.Burn) { $lines += 'Burn     ' + $(if ($null -ne $rate) { '{0:0.0000}/h' -f [Math]::Max($rate, 0) } else { 'collecting...' }) }
        if ($script:show.Runway) { $lines += 'Runway   ' + $(if ($rate -gt 0) { '~' + (Format-Span ($d.total / $rate)) } else { 'n/a' }) }
        if ($script:show.Api) { $lines += 'API {0} ms @ {1:HH:mm:ss}' -f $script:ms, $script:stamp }
        if ($script:err) { $lines += 'last refresh failed' }
        if (-not $d.available) { $lines += 'balance insufficient' }
        if ($script:low) { $lines += 'LOW CREDIT (alert at {0})' -f $script:alertAt }
        $info.Text = $lines -join "`n"
    }
    $bs = $big.GetPreferredSize([Drawing.Size]::Empty)
    $is = if ($info.Text) { $info.GetPreferredSize([Drawing.Size]::Empty) } else { New-Object Drawing.Size 0, 0 }
    $big.Size = $bs
    $info.Location = New-Object Drawing.Point 12, ($big.Bottom + 2)
    $info.Size = $is
    $w = [Math]::Max($bs.Width + 20, $is.Width + 24)
    $form.ClientSize = New-Object Drawing.Size $w, ($(if ($is.Height) { $info.Bottom + 8 } else { $big.Bottom + 6 }))
}

# --- low-credit alerts: sound and/or popup + window flash, once per low-balance spell ---
$normalBg = $form.BackColor
$script:flash = 0
$flashTimer = New-Object Windows.Forms.Timer
$flashTimer.Interval = 400
$flashTimer.add_Tick({
    $script:flash--
    $form.BackColor = if ($script:flash -gt 0 -and $script:flash % 2) { [Drawing.Color]::FromArgb(170, 30, 30) } else { $normalBg }
    if ($script:flash -le 0) { $flashTimer.Stop() }
})
function Send-Alert([string]$title, [string]$msg) {
    if ($script:alertSound) { [Media.SystemSounds]::Exclamation.Play() }
    if ($script:alertVisual) {
        $tray.ShowBalloonTip(8000, $title, $msg, 'Warning')
        if (-not $form.Visible) { $form.Show() }
        $script:flash = 8; $flashTimer.Start()
    }
}
function Test-Alert {
    $d = $script:d
    $script:low = [bool]($script:alertAt -gt 0 -and $d -and $d.total -le $script:alertAt)
    if ($script:low -and -not $script:alerted) {
        $script:alerted = $true
        try { Send-Alert 'DeepSeek credit low' ('Balance {0:0.00} {1} (alert level {2})' -f $d.total, $d.currency, $script:alertAt) } catch {}
    } elseif (-not $script:low) { $script:alerted = $false }
}

# --- auto update: pulls DSBalance.ps1 from the GitHub repo, keeps a .bak, restarts ---
$script:notified = $null
function Invoke-UpdateCheck([bool]$manual) {
    try {
        $raw = (Invoke-WebRequest $updateUrl -UseBasicParsing -TimeoutSec 15).Content
        if ($raw -is [byte[]]) { $raw = [Text.Encoding]::UTF8.GetString($raw) }
        if (-not ($raw -match '(?m)^\$appVersion = ''([\d.]+)''')) { throw 'no version found in downloaded script' }
        $new = [version]$Matches[1]
        if ($new -le [version]$appVersion) {
            if ($manual) { $tray.ShowBalloonTip(4000, 'DeepSeekCheck', "You are up to date (v$appVersion).", 'Info') }
            return
        }
        $errs = $null
        [void][Management.Automation.Language.Parser]::ParseInput($raw, [ref]$null, [ref]$errs)
        if ($errs) { throw 'downloaded script has syntax errors' }
        if ($manual) {
            if ([Windows.Forms.MessageBox]::Show("Update from v$appVersion to v$new and restart?", 'DeepSeekCheck', 'YesNo', 'Question') -ne 'Yes') { return }
        } elseif (-not $script:autoUpdate) {
            if ($script:notified -ne $new) { $script:notified = $new; $tray.ShowBalloonTip(6000, 'DeepSeekCheck', "v$new is available. Right-click > Check for updates now.", 'Info') }
            return
        }
        Copy-Item $PSCommandPath "$PSCommandPath.bak" -Force
        [IO.File]::WriteAllText($PSCommandPath, $raw, (New-Object Text.UTF8Encoding $false))
        $tray.Visible = $false
        Start-Process wscript.exe -ArgumentList "`"$PSScriptRoot\run.vbs`""
        [Windows.Forms.Application]::Exit()
    } catch {
        if ($manual) { [Windows.Forms.MessageBox]::Show("Update check failed: $($_.Exception.Message)", 'DeepSeekCheck') | Out-Null }
    }
}

# --- tray + data ---
$tray = New-Object Windows.Forms.NotifyIcon
$tray.Visible = $true

function Update-Balance {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    try {
        $r = Invoke-RestMethod 'https://api.deepseek.com/user/balance' -Headers @{ Authorization = "Bearer $key" } -TimeoutSec 15
        $b = $r.balance_infos[0]
        $p = { param($s) [double]::Parse($s, $inv) }
        $now = Get-Date
        $d = [pscustomobject]@{ total = & $p $b.total_balance; granted = $b.granted_balance; topped = $b.topped_up_balance; currency = $b.currency; available = [bool]$r.is_available }
        if ($null -eq $script:start) { $script:start = $d.total }
        if ($null -eq $script:base -or $d.total -gt $script:d.total) { $script:base = @{ t = $now; v = $d.total } }  # first sample or top-up
        $script:d = $d; $script:stamp = $now; $script:err = $null
        Test-Alert
        $amt = $d.total
        $label = if ($amt -ge 100) { '{0:0}' -f $amt } elseif ($amt -ge 10) { '{0:0.0}' -f $amt } else { '{0:0.00}' -f $amt }
        $tip = "DeepSeek: $($b.total_balance) $($b.currency)"
    } catch {
        $script:err = $_.Exception.Message
        $label = '!'; $tip = "DeepSeek: error - $($script:err)"
    }
    $script:ms = $sw.ElapsedMilliseconds
    $old = $tray.Icon
    $tray.Icon = New-TextIcon $label $script:low
    if ($old) { $old.Dispose() }
    $tray.Text = $tip.Substring(0, [Math]::Min(63, $tip.Length))
    Update-View
}

# --- right-click menu (shared by tray and window) ---
$menu = New-Object Windows.Forms.ContextMenuStrip
$ver = $menu.Items.Add("DeepSeekCheck v$appVersion"); $ver.Enabled = $false
$menu.Items.Add('-') | Out-Null
$menu.Items.Add('Refresh now', $null, { Update-Balance }) | Out-Null
$menu.Items.Add('Open Web Console', $null, { Start-Process 'https://platform.deepseek.com/' }) | Out-Null
$menu.Items.Add('-') | Out-Null
foreach ($k in @($script:show.Keys)) {
    $mi = New-Object Windows.Forms.ToolStripMenuItem $titles[$k]
    $mi.CheckOnClick = $true; $mi.Checked = $script:show[$k]; $mi.Tag = $k
    $mi.add_Click({ param($s, $e) $script:show[$s.Tag] = $s.Checked; Update-View; Save-Settings })
    $menu.Items.Add($mi) | Out-Null
}
$menu.Items.Add('-') | Out-Null
$every = New-Object Windows.Forms.ToolStripMenuItem 'Refresh every'
foreach ($sec in 15, 30, 60, 300) {
    $mi = New-Object Windows.Forms.ToolStripMenuItem $(if ($sec -lt 60) { "$sec s" } else { "$($sec / 60) min" })
    $mi.Tag = $sec; $mi.Checked = ($sec -eq $interval)
    $mi.add_Click({ param($s, $e) $timer.Interval = $s.Tag * 1000; foreach ($o in $every.DropDownItems) { $o.Checked = ($o -eq $s) }; Save-Settings })
    $every.DropDownItems.Add($mi) | Out-Null
}
$menu.Items.Add($every) | Out-Null
$vis = New-Object Windows.Forms.ToolStripMenuItem "Visibility: $opacity%"
$bar = New-Object Windows.Forms.TrackBar
$bar.Minimum = 10; $bar.Maximum = 100; $bar.TickFrequency = 10; $bar.LargeChange = 10; $bar.Width = 160; $bar.Value = $opacity
$bar.add_ValueChanged({ $form.Opacity = $bar.Value / 100; $vis.Text = "Visibility: $($bar.Value)%"; Save-Settings })
$vis.DropDownItems.Add((New-Object Windows.Forms.ToolStripControlHost $bar)) | Out-Null
$menu.Items.Add($vis) | Out-Null
# Start with Windows: per-user Run key (the registry is the source of truth, not settings.ini)
$runKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$runCmd = "wscript.exe `"$PSScriptRoot\run.vbs`""
$auto = New-Object Windows.Forms.ToolStripMenuItem 'Start with Windows'
$auto.CheckOnClick = $true
$auto.Checked = [bool](Get-ItemProperty $runKey -Name DeepSeekCheck -ErrorAction SilentlyContinue)
if ($auto.Checked) { Set-ItemProperty $runKey -Name DeepSeekCheck -Value $runCmd }   # keeps the path right if the folder moved
$auto.add_Click({ param($s, $e)
    if ($s.Checked) { Set-ItemProperty $runKey -Name DeepSeekCheck -Value $runCmd }
    else { Remove-ItemProperty $runKey -Name DeepSeekCheck -ErrorAction SilentlyContinue }
})
$menu.Items.Add($auto) | Out-Null
$alerts = New-Object Windows.Forms.ToolStripMenuItem 'Alerts'
$hdr = New-Object Windows.Forms.ToolStripMenuItem 'Alert when balance is at or below:'; $hdr.Enabled = $false
$alerts.DropDownItems.Add($hdr) | Out-Null
foreach ($lv in 0, 1, 2, 5, 10, 20) {
    $mi = New-Object Windows.Forms.ToolStripMenuItem $(if ($lv) { "$lv" } else { 'Off' })
    $mi.Tag = $lv; $mi.Checked = ($lv -eq $script:alertAt)
    $mi.add_Click({ param($s, $e)
        $script:alertAt = [int]$s.Tag; $script:alerted = $false
        foreach ($o in $alerts.DropDownItems) { if ($null -ne $o.Tag) { $o.Checked = ($o -eq $s) } }
        Test-Alert; Update-View; Save-Settings
    })
    $alerts.DropDownItems.Add($mi) | Out-Null
}
$alerts.DropDownItems.Add('-') | Out-Null
$snd = New-Object Windows.Forms.ToolStripMenuItem 'Play sound'
$snd.CheckOnClick = $true; $snd.Checked = $script:alertSound
$snd.add_Click({ param($s, $e) $script:alertSound = $s.Checked; Save-Settings })
$vsl = New-Object Windows.Forms.ToolStripMenuItem 'Show popup and flash window'
$vsl.CheckOnClick = $true; $vsl.Checked = $script:alertVisual
$vsl.add_Click({ param($s, $e) $script:alertVisual = $s.Checked; Save-Settings })
$alerts.DropDownItems.Add($snd) | Out-Null
$alerts.DropDownItems.Add($vsl) | Out-Null
$alerts.DropDownItems.Add('Test alert', $null, { Send-Alert 'DeepSeek alert test' 'This is how a low-credit alert looks.' }) | Out-Null
$menu.Items.Add($alerts) | Out-Null
$upd = New-Object Windows.Forms.ToolStripMenuItem 'Auto-update'
$upd.CheckOnClick = $true; $upd.Checked = $script:autoUpdate
$upd.add_Click({ param($s, $e) $script:autoUpdate = $s.Checked; Save-Settings })
$menu.Items.Add($upd) | Out-Null
$menu.Items.Add('Check for updates now', $null, { Invoke-UpdateCheck $true }) | Out-Null
$top = New-Object Windows.Forms.ToolStripMenuItem 'Always on top'
$top.CheckOnClick = $true; $top.Checked = $topmost
$top.add_Click({ param($s, $e) $form.TopMost = $s.Checked; Save-Settings })
$menu.Items.Add($top) | Out-Null
$menu.Items.Add('Hide window (click tray icon to show)', $null, { $form.Hide() }) | Out-Null
$menu.Items.Add('Exit', $null, { $tray.Visible = $false; [Windows.Forms.Application]::Exit() }) | Out-Null
foreach ($c in $tray, $form, $big, $info) { $c.ContextMenuStrip = $menu }
$tray.add_MouseClick({ param($s, $e) if ($e.Button -eq 'Left') { if ($form.Visible) { $form.Hide() } else { $form.Show() } } })

$timer = New-Object Windows.Forms.Timer
$timer.Interval = $interval * 1000
$timer.add_Tick({ Update-Balance })
$timer.Start()

# First update check 20 s after start (inside the message loop), then every 6 h.
$updTimer = New-Object Windows.Forms.Timer
$updTimer.Interval = 20 * 1000
$updTimer.add_Tick({ $updTimer.Interval = 6 * 3600 * 1000; Invoke-UpdateCheck $false })
$updTimer.Start()

Update-Balance
$wa = [Windows.Forms.Screen]::PrimaryScreen.WorkingArea
$pos = New-Object Drawing.Point ($wa.Right - $form.Width - 16), ($wa.Bottom - $form.Height - 16)
if ($cfg.ContainsKey('X') -and $cfg.ContainsKey('Y')) {
    $saved = New-Object Drawing.Point (Get-Int 'X' 0 -100000 100000), (Get-Int 'Y' 0 -100000 100000)
    # only reuse the saved spot if it is still on a connected screen
    if ([Windows.Forms.Screen]::AllScreens | Where-Object { $_.WorkingArea.Contains($saved.X + 20, $saved.Y + 20) }) { $pos = $saved }
}
$form.Location = $pos
$form.Show()
Save-Settings
[Windows.Forms.Application]::Run()
