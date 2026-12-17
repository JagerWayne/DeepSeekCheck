# menu: right-click menu (shared by tray and window) and the timers.  (dot-sourced by DSBalance.ps1)

$menu = New-Object Windows.Forms.ContextMenuStrip
$ver = $menu.Items.Add("DeepSeekCheck v$appVersion"); $ver.Enabled = $false
$menu.Items.Add('-') | Out-Null
$menu.Items.Add('Refresh now', $null, { Update-Balance }) | Out-Null
$menu.Items.Add('Open Web Console', $null, { Start-Process 'https://platform.deepseek.com/' }) | Out-Null
$menu.Items.Add('Open GitHub page', $null, { Start-Process 'https://github.com/JagerWayne/DeepSeekCheck' }) | Out-Null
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

# Appearance submenu. Radio helper keeps its data in each item's Tag (no closures, so script scope stays visible).
function Add-Radio($parent, [string]$title, $options, $current, [scriptblock]$onPick) {
    $sub = New-Object Windows.Forms.ToolStripMenuItem $title
    foreach ($o in $options) {
        $mi = New-Object Windows.Forms.ToolStripMenuItem $o[0]
        $mi.Tag = @{ v = $o[1]; pick = $onPick; sub = $sub }
        $mi.Checked = ($o[1] -eq $current)
        $mi.add_Click({ param($s, $e)
            foreach ($x in $s.Tag.sub.DropDownItems) { $x.Checked = ($x -eq $s) }
            & $s.Tag.pick $s.Tag.v
            Save-Settings
        })
        $sub.DropDownItems.Add($mi) | Out-Null
    }
    $parent.DropDownItems.Add($sub) | Out-Null
}
$look = New-Object Windows.Forms.ToolStripMenuItem 'Appearance'
Add-Radio $look 'Theme' @($themes.Keys | ForEach-Object { , @($_, $_) }) $script:theme { param($v) $script:theme = $v; Set-Theme }
Add-Radio $look 'Font size' @(@('Small', 1), @('Medium', 2), @('Large', 3)) $script:fontSize { param($v) $script:fontSize = [int]$v; Set-Theme }
Add-Radio $look 'Tray icon' @(@('Number', 'Number'), @('Ring (% of highest balance)', 'Ring')) $script:iconStyle { param($v) $script:iconStyle = $v; Update-Balance }
$look.DropDownItems.Add('-') | Out-Null
$cmp = New-Object Windows.Forms.ToolStripMenuItem 'Compact (number only)'
$cmp.CheckOnClick = $true; $cmp.Checked = $script:compact
$cmp.add_Click({ param($s, $e) $script:compact = $s.Checked; Update-View; Save-Settings })
$fad = New-Object Windows.Forms.ToolStripMenuItem 'Fade when mouse is away'
$fad.CheckOnClick = $true; $fad.Checked = $script:fade
$fad.add_Click({ param($s, $e) $script:fade = $s.Checked; Save-Settings })
$lck = New-Object Windows.Forms.ToolStripMenuItem 'Lock position'
$lck.CheckOnClick = $true; $lck.Checked = $script:lock
$lck.add_Click({ param($s, $e) $script:lock = $s.Checked; Save-Settings })
foreach ($i in $cmp, $fad, $lck) { $look.DropDownItems.Add($i) | Out-Null }
$menu.Items.Add($look) | Out-Null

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
# Start with Windows: per-user Run key (the registry is the source of truth, not settings.ini)
$runKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$runCmd = "wscript.exe `"$root\run.vbs`""
$auto = New-Object Windows.Forms.ToolStripMenuItem 'Start with Windows'
$auto.CheckOnClick = $true
$auto.Checked = [bool](Get-ItemProperty $runKey -Name DeepSeekCheck -ErrorAction SilentlyContinue)
if ($auto.Checked) { Set-ItemProperty $runKey -Name DeepSeekCheck -Value $runCmd }   # keeps the path right if the folder moved
$auto.add_Click({ param($s, $e)
    if ($s.Checked) { Set-ItemProperty $runKey -Name DeepSeekCheck -Value $runCmd }
    else { Remove-ItemProperty $runKey -Name DeepSeekCheck -ErrorAction SilentlyContinue }
})
$menu.Items.Add($auto) | Out-Null
$top = New-Object Windows.Forms.ToolStripMenuItem 'Always on top'
$top.CheckOnClick = $true; $top.Checked = $topmost
$top.add_Click({ param($s, $e) $form.TopMost = $s.Checked; Save-Settings })
$menu.Items.Add($top) | Out-Null
$menu.Items.Add('Hide window (click tray icon to show)', $null, { $form.Hide() }) | Out-Null
$menu.Items.Add('Exit', $null, { $tray.Visible = $false; [Windows.Forms.Application]::Exit() }) | Out-Null
foreach ($c in $tray, $form, $big, $arr, $info, $spark, $bars, $strip, $peakIcon) { $c.ContextMenuStrip = $menu }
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

# Fade when the mouse is away (menu open counts as "here"); also applies the Visibility slider smoothly
$fadeTimer = New-Object Windows.Forms.Timer
$fadeTimer.Interval = 80
$fadeTimer.add_Tick({
    if (-not $form.Visible) { return }
    $full = $bar.Value / 100
    $target = $full
    if ($script:fade -and -not $menu.Visible -and -not $form.Bounds.Contains([Windows.Forms.Cursor]::Position)) { $target = [Math]::Max(0.1, $full * 0.3) }
    $cur = $form.Opacity
    if ([Math]::Abs($cur - $target) -gt 0.005) { $form.Opacity = if ([Math]::Abs($cur - $target) -lt 0.03) { $target } else { $cur + ($target - $cur) * 0.35 } }
})
$fadeTimer.Start()
