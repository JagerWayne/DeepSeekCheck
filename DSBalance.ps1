# DeepSeekCheck launcher. Keeps lib\*.ps1 and run.vbs in sync with its own version, then runs the app.
# Older versions (v1.1.0+) auto-update by replacing ONLY this file; v1.0.0 is upgraded by replacing it by hand.
# Either way, the first start of a new launcher downloads whatever lib files are missing or stale.
Add-Type -AssemblyName System.Windows.Forms, System.Drawing

# Version line must stay exactly "$appVersion = 'x.y.z'" at line start: older versions' updaters read it from GitHub.
$appVersion = '1.4.0'
$updateUrl = 'https://raw.githubusercontent.com/JagerWayne/DeepSeekCheck/main/DSBalance.ps1'
$root = $PSScriptRoot
$entryPath = $PSCommandPath

$parts = 'core', 'view', 'alerts', 'update', 'api', 'menu'     # lib\<name>.ps1, loaded in this order
$files = @($parts | ForEach-Object { "lib/$_.ps1" }) + 'run.vbs'
$stampFile = Join-Path $root 'lib\version.txt'

$stale = -not (Test-Path $stampFile) -or ((Get-Content $stampFile -Raw).Trim() -ne $appVersion) -or
         [bool]($files | Where-Object { -not (Test-Path (Join-Path $root $_)) })
if ($stale) {
    try {
        $got = @{}
        foreach ($f in $files) {
            if ($env:DSCHECK_SOURCE) { $txt = [IO.File]::ReadAllText((Join-Path $env:DSCHECK_SOURCE $f)) }   # offline / testing: copy from a folder
            else {
                # files for this exact version come from its git tag; fall back to main if the tag is missing
                try { $txt = (Invoke-WebRequest "https://raw.githubusercontent.com/JagerWayne/DeepSeekCheck/v$appVersion/$f" -UseBasicParsing -TimeoutSec 20).Content }
                catch { $txt = (Invoke-WebRequest "https://raw.githubusercontent.com/JagerWayne/DeepSeekCheck/main/$f" -UseBasicParsing -TimeoutSec 20).Content }
            }
            if ($txt -is [byte[]]) { $txt = [Text.Encoding]::UTF8.GetString($txt) }
            if ($f -like '*.ps1') {
                $errs = $null; [void][Management.Automation.Language.Parser]::ParseInput($txt, [ref]$null, [ref]$errs)
                if ($errs) { throw "$f did not pass the syntax check" }
            }
            $got[$f] = $txt
        }
        # everything downloaded and valid: only now write (all or nothing)
        New-Item -ItemType Directory (Join-Path $root 'lib') -Force | Out-Null
        foreach ($f in $got.Keys) { [IO.File]::WriteAllText((Join-Path $root $f), $got[$f], (New-Object Text.UTF8Encoding $false)) }
        Set-Content $stampFile $appVersion -Encoding ascii
    } catch {
        [Windows.Forms.MessageBox]::Show("DeepSeekCheck could not get its files: $($_.Exception.Message)`nCheck your internet connection and start it again.", 'DeepSeekCheck') | Out-Null
        exit 1
    }
}

foreach ($p in $parts) { . (Join-Path $root "lib\$p.ps1") }

Set-Theme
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
