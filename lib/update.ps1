# update: pulls the newer DSBalance.ps1 from the GitHub repo, keeps a .bak and restarts.  (dot-sourced by DSBalance.ps1)
# Only the launcher is replaced here; on restart it re-syncs lib\*.ps1 and run.vbs for the new version.
# Same contract as v1.1.0/v1.2.0: they replace DSBalance.ps1 only, so the launcher must stay self-sufficient.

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
        Copy-Item $entryPath "$entryPath.bak" -Force
        [IO.File]::WriteAllText($entryPath, $raw, (New-Object Text.UTF8Encoding $false))
        $tray.Visible = $false
        Start-Process wscript.exe -ArgumentList "`"$root\run.vbs`""
        [Windows.Forms.Application]::Exit()
    } catch {
        if ($manual) { [Windows.Forms.MessageBox]::Show("Update check failed: $($_.Exception.Message)", 'DeepSeekCheck') | Out-Null }
    }
}
