# api: fetch the balance from DeepSeek and refresh tray + window.  (dot-sourced by DSBalance.ps1)

function Update-Balance {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $pct = 0
    try {
        $r = Invoke-RestMethod 'https://api.deepseek.com/user/balance' -Headers @{ Authorization = "Bearer $key" } -TimeoutSec 15
        $b = $r.balance_infos[0]
        $now = Get-Date
        $d = [pscustomobject]@{ total = [double]::Parse($b.total_balance, $inv); granted = $b.granted_balance; topped = $b.topped_up_balance; currency = $b.currency; available = [bool]$r.is_available }
        if ($script:d) {
            if ($d.total -lt $script:d.total - 1e-9) { $script:trend = -1; Start-Pulse 'down' }
            elseif ($d.total -gt $script:d.total + 1e-9) { $script:trend = 1; Start-Pulse 'up' }
        }
        if ($null -eq $script:start) { $script:start = $d.total }
        if ($null -eq $script:base) { $script:base = Get-Baseline $d.total $now }
        elseif ($d.total -gt $script:d.total) { $script:base = @{ t = $now; v = $d.total } }   # top-up
        $script:d = $d; $script:stamp = $now; $script:err = $null
        Test-Alert
        Add-History $d.total
        $amt = $d.total
        $ref = [Math]::Max($script:histMax, $amt); $pct = if ($ref -gt 0) { $amt / $ref } else { 0 }
        $label = if ($script:iconStyle -eq 'Ring') { if ($amt -ge 10) { '{0:0}' -f $amt } else { '{0:0.0}' -f $amt } }
                 elseif ($amt -ge 100) { '{0:0}' -f $amt } elseif ($amt -ge 10) { '{0:0.0}' -f $amt } else { '{0:0.00}' -f $amt }
        $tip = "DeepSeek: $($b.total_balance) $($b.currency)"
    } catch {
        $script:err = $_.Exception.Message
        $label = '!'; $tip = "DeepSeek: error - $($script:err)"
    }
    $script:ms = $sw.ElapsedMilliseconds
    $old = $tray.Icon
    $tray.Icon = New-TextIcon $label (Get-Status) $pct
    if ($old) { $old.Dispose() }
    $tray.Text = $tip.Substring(0, [Math]::Min(63, $tip.Length))
    Update-View
}
