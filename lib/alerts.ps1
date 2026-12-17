# alerts: change flash and low-credit alerts (sound and/or popup + window flash, once per low-balance spell).  (dot-sourced by DSBalance.ps1)

$script:normalBg = $form.BackColor
$script:flash = 0
$flashTimer = New-Object Windows.Forms.Timer
$flashTimer.Interval = 400
$flashTimer.add_Tick({
    $script:flash--
    $form.BackColor = if ($script:flash -gt 0 -and $script:flash % 2) { [Drawing.Color]::FromArgb(170, 30, 30) } else { $script:normalBg }
    if ($script:flash -le 0) { $flashTimer.Stop() }
})
$chgTimer = New-Object Windows.Forms.Timer      # one-shot: ends the number flash after a change
$chgTimer.Interval = 1500
$chgTimer.add_Tick({ $chgTimer.Stop(); $script:pulse = $null; Update-View })
function Start-Pulse([string]$dir) { $script:pulse = $dir; $chgTimer.Stop(); $chgTimer.Start() }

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
