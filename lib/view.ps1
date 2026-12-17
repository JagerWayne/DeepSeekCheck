# view: tray icon drawing, floating window, layout, themes.  (dot-sourced by DSBalance.ps1)

function New-RoundPath([int]$w, [int]$h, [int]$r) {
    $p = New-Object Drawing.Drawing2D.GraphicsPath
    $d = $r * 2
    $p.AddArc(0, 0, $d, $d, 180, 90); $p.AddArc($w - $d, 0, $d, $d, 270, 90)
    $p.AddArc($w - $d, $h - $d, $d, $d, 0, 90); $p.AddArc(0, $h - $d, $d, $d, 90, 90)
    $p.CloseFigure()
    $p
}

# Tray icon: 'Number' = digits on a status-coloured square, 'Ring' = ring filled to % of the highest balance seen
function New-TextIcon([string]$text, [string]$status, [double]$pct) {
    $bmp = New-Object Drawing.Bitmap 32, 32
    $g = [Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'
    $g.TextRenderingHint = 'AntiAliasGridFit'
    $col = Get-Rgb $statusRgb[$status]
    if ($script:iconStyle -eq 'Ring') {
        $g.Clear([Drawing.Color]::Transparent)
        $g.FillEllipse((New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(24, 26, 32))), 0, 0, 31, 31)
        $pen = New-Object Drawing.Pen ([Drawing.Color]::FromArgb(75, 78, 90)), 4
        $g.DrawEllipse($pen, 3, 3, 25, 25)
        $pen.Color = $col
        if ($pct -gt 0) { $g.DrawArc($pen, 3, 3, 25, 25, -90, [single]([Math]::Max(6.0, 360.0 * [Math]::Min(1.0, $pct)))) }
        $pen.Dispose()
        $px = if ($text.Length -gt 3) { 9 } else { 12 }
    } else {
        $g.Clear($col)
        $px = if ($text.Length -le 3) { 16 } elseif ($text.Length -eq 4) { 13 } else { 10 }   # "10.9" must fit 32 px on one line
    }
    $font = New-Object Drawing.Font 'Segoe UI', ([single]$px), ([Drawing.FontStyle]::Bold), ([Drawing.GraphicsUnit]::Pixel)
    $fmt = New-Object Drawing.StringFormat
    $fmt.Alignment = 'Center'; $fmt.LineAlignment = 'Center'; $fmt.FormatFlags = 'NoWrap'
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
$form.StartPosition = 'Manual'; $form.Opacity = $opacity / 100
$dbl = [Windows.Forms.Control].GetProperty('DoubleBuffered', [Reflection.BindingFlags]'NonPublic,Instance')
$dbl.SetValue($form, $true)

$strip = New-Object Windows.Forms.Panel       # thin status-colour strip on the left edge ($script:accent is the colour)
$strip.Dock = 'Left'; $strip.Width = 5
$big = New-Object Windows.Forms.Label
$arr = New-Object Windows.Forms.Label         # trend arrow next to the number
$info = New-Object Windows.Forms.Label
$spark = New-Object Windows.Forms.Panel
$bars = New-Object Windows.Forms.Panel
$big.Text = '...'
$script:fonts = @()
foreach ($c in $big, $arr, $info) { $c.AutoSize = $false }
foreach ($c in $spark, $bars) { $dbl.SetValue($c, $true); $c.Visible = $false }
$peakIcon = New-Object Windows.Forms.Panel    # peak / off-peak badge, top-right; hover for the countdown
$peakIcon.Size = New-Object Drawing.Size 18, 18; $dbl.SetValue($peakIcon, $true)
$tip = New-Object Windows.Forms.ToolTip
foreach ($c in $strip, $big, $arr, $info, $spark, $bars, $peakIcon) { $form.Controls.Add($c) }

$peakIcon.add_Paint({ param($s, $e)
    $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'
    $col = if ($script:peak) { [Drawing.Color]::FromArgb(255, 150, 40) } else { [Drawing.Color]::FromArgb(40, 170, 160) }
    $br = New-Object Drawing.SolidBrush $col; $wh = New-Object Drawing.SolidBrush ([Drawing.Color]::White)
    $g.FillEllipse($br, 0, 0, 17, 17)
    if ($script:peak) {   # lightning bolt
        $pts = @(@(10,2.5), @(5,9.5), @(8.3,9.5), @(7,14.5), @(12.5,7.5), @(9.2,7.5)) | % { New-Object Drawing.PointF ([single]$_[0]), ([single]$_[1]) }
        $g.FillPolygon($wh, [Drawing.PointF[]]$pts)
    } else {              # crescent moon: white disc with a badge-coloured disc cut out
        $g.FillEllipse($wh, 4, 3.5, 10, 10); $g.FillEllipse($br, 7, 2, 9, 9)
    }
    $br.Dispose(); $wh.Dispose()
})

$form.add_Paint({ param($s, $e)   # thin themed border following the rounded corners
    $e.Graphics.SmoothingMode = 'AntiAlias'
    $pen = New-Object Drawing.Pen (Get-Rgb $themes[$script:theme].line)
    $path = New-RoundPath ($s.Width - 1) ($s.Height - 1) 10
    $e.Graphics.DrawPath($pen, $path); $path.Dispose(); $pen.Dispose()
})

$spark.add_Paint({ param($s, $e)
    $pts = $script:sparkPts
    if ($pts.Count -lt 2) { return }
    $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'
    $w = $s.Width - 1; $h = $s.Height - 1
    $lo = ($pts | Measure-Object v -Minimum).Minimum; $hi = ($pts | Measure-Object v -Maximum).Maximum
    if ($hi - $lo -lt 0.0001) { $lo -= 0.01; $hi += 0.01 }
    $t0 = $pts[0].t; $span = ([DateTime]::UtcNow - $t0).TotalSeconds
    if ($span -le 0) { return }
    $xy = New-Object Collections.Generic.List[Drawing.PointF]
    foreach ($p in $pts) {
        $x = [single](($p.t - $t0).TotalSeconds / $span * $w)
        $y = [single]($h - 2 - ($p.v - $lo) / ($hi - $lo) * ($h - 4))
        $xy.Add((New-Object Drawing.PointF $x, $y))
    }
    $xy.Add((New-Object Drawing.PointF ([single]$w), $xy[$xy.Count - 1].Y))   # extend to "now"
    $line = $xy.ToArray()
    $xy.Add((New-Object Drawing.PointF ([single]$w), ([single]$h))); $xy.Add((New-Object Drawing.PointF ([single]0), ([single]$h)))
    $acc = $script:accent
    $br = New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(50, $acc.R, $acc.G, $acc.B))
    $g.FillPolygon($br, $xy.ToArray())
    $pen = New-Object Drawing.Pen $acc, 1.6
    $g.DrawLines($pen, $line)
    $br.Dispose(); $pen.Dispose()
})

$bars.add_Paint({ param($s, $e)
    $v = $script:dailyV
    if (-not $v) { return }
    $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAliasGridFit'
    $n = $v.Count; $slot = $s.Width / $n; $top = 12; $plotH = $s.Height - $top - 12
    $max = ($v | Measure-Object -Maximum).Maximum; if ($max -le 0) { $max = 1 }
    $f = New-Object Drawing.Font 'Segoe UI', ([single]9), ([Drawing.FontStyle]::Regular), ([Drawing.GraphicsUnit]::Pixel)
    $sub = New-Object Drawing.SolidBrush (Get-Rgb $themes[$script:theme].sub)
    $acc = New-Object Drawing.SolidBrush $script:accent
    $dim = New-Object Drawing.SolidBrush (Get-Rgb $themes[$script:theme].line)
    for ($i = 0; $i -lt $n; $i++) {
        $bh = if ($v[$i] -gt 0) { [Math]::Max(2.0, $v[$i] / $max * $plotH) } else { 1 }
        $g.FillRectangle($(if ($i -eq $n - 1) { $acc } else { $dim }), [single]($i * $slot + $slot * 0.2), [single]($top + $plotH - $bh), [single]($slot * 0.6), [single]$bh)
        $g.DrawString($script:dailyL[$i], $f, $sub, [single]($i * $slot + $slot / 2 - 6), [single]($s.Height - 11))
    }
    $g.DrawString(('7d {0:0.00}   today {1:0.000}' -f ($v | Measure-Object -Sum).Sum, $v[$n - 1]), $f, $sub, [single]0, [single]0)
    $f.Dispose(); $sub.Dispose(); $acc.Dispose(); $dim.Dispose()
})

# Drag anywhere (unless locked); snaps to screen edges
$script:grab = $null
$down = { param($s, $e) if ($e.Button -eq 'Left' -and -not $script:lock) { $p = [Windows.Forms.Cursor]::Position; $script:grab = New-Object Drawing.Point ($p.X - $form.Left), ($p.Y - $form.Top) } }
$move = { param($s, $e)
    if ($e.Button -eq 'Left' -and $script:grab) {
        $p = [Windows.Forms.Cursor]::Position
        $nx = $p.X - $script:grab.X; $ny = $p.Y - $script:grab.Y
        $wa = [Windows.Forms.Screen]::FromPoint($p).WorkingArea
        if ([Math]::Abs($nx - $wa.Left) -lt 14) { $nx = $wa.Left } elseif ([Math]::Abs($nx + $form.Width - $wa.Right) -lt 14) { $nx = $wa.Right - $form.Width }
        if ([Math]::Abs($ny - $wa.Top) -lt 14) { $ny = $wa.Top } elseif ([Math]::Abs($ny + $form.Height - $wa.Bottom) -lt 14) { $ny = $wa.Bottom - $form.Height }
        $form.Location = New-Object Drawing.Point $nx, $ny
    }
}
$up = { param($s, $e) if ($script:grab) { $script:grab = $null; Save-Settings } }
foreach ($c in $form, $big, $arr, $info, $spark, $bars, $strip, $peakIcon) { $c.add_MouseDown($down); $c.add_MouseMove($move); $c.add_MouseUp($up) }

# DeepSeek peak hours (UTC, Mon-Fri): 01-04 and 06-10; all else is half price.
# shortcut: Chinese public holidays (off-peak all day per the price page) are not known here, so they show as peak.
function Test-PeakAt([DateTime]$u) {
    $wd = $u.DayOfWeek -ne 'Saturday' -and $u.DayOfWeek -ne 'Sunday'
    $wd -and (($u.Hour -ge 1 -and $u.Hour -lt 4) -or ($u.Hour -ge 6 -and $u.Hour -lt 10))
}
function Get-RateText {
    $now = [DateTime]::UtcNow; $peak = Test-PeakAt $now
    $t = $now.Date.AddHours($now.Hour + 1)
    for ($i = 0; $i -lt 200 -and (Test-PeakAt $t) -eq $peak; $i++) { $t = $t.AddHours(1) }
    $h = ($t - $now).TotalHours
    if ($peak) { 'PEAK (off-peak in {0})' -f (Format-Span $h) } else { 'OFF-PEAK -50% (peak in {0})' -f (Format-Span $h) }
}

function Format-Span([double]$h) {
    if ($h -ge 48) { '{0:0.0} days' -f ($h / 24) } elseif ($h -ge 1) { '{0:0.0} h' -f $h } else { '{0:0} min' -f ($h * 60) }
}

function Update-View {
    $d = $script:d
    $th = $themes[$script:theme]
    $status = Get-Status
    $script:accent = Get-Rgb $statusRgb[$status]
    $strip.BackColor = $script:accent
    $arr.Text = ''
    $script:peak = Test-PeakAt ([DateTime]::UtcNow)
    $peakIcon.Visible = $script:show.Rate
    $tip.SetToolTip($peakIcon, (Get-RateText))
    if (-not $d) { $big.Text = if ($script:err) { 'error' } else { '...' }; $info.Text = [string]$script:err }
    else {
        $big.Text = '{0:0.00} {1}' -f $d.total, $d.currency
        $big.ForeColor = if (-not $d.available -or $script:low) { [Drawing.Color]::Tomato }
                         elseif ($script:pulse -eq 'down') { [Drawing.Color]::FromArgb(255, 160, 60) }
                         elseif ($script:pulse -eq 'up') { [Drawing.Color]::FromArgb(110, 230, 130) }
                         else { Get-Rgb $th.fg }
        if ($script:trend -lt 0) { $arr.Text = [string][char]0x25BC; $arr.ForeColor = [Drawing.Color]::FromArgb(255, 140, 60) }
        elseif ($script:trend -gt 0) { $arr.Text = [string][char]0x25B2; $arr.ForeColor = [Drawing.Color]::FromArgb(80, 210, 120) }
        $lines = @()
        $el = ($script:stamp - $script:base.t).TotalHours
        $rate = if ($el -ge 0.05) { ($script:base.v - $d.total) / $el } else { $null }
        if ($script:show.Split) { $lines += 'Paid {0} / Free {1}' -f $d.topped, $d.granted }
        if ($script:show.Session) { $lines += 'Spent    {0:0.0000}' -f ($script:start - $d.total) }
        if ($script:show.Burn) { $lines += 'Burn     ' + $(if ($null -ne $rate) { '{0:0.0000}/h' -f [Math]::Max($rate, 0.0) } else { 'collecting...' }) }
        if ($script:show.Runway) { $lines += 'Runway   ' + $(if ($rate -gt 0) { '~' + (Format-Span ($d.total / $rate)) } else { 'n/a' }) }
        if ($script:show.Api) { $lines += 'API {0} ms @ {1:HH:mm:ss}' -f $script:ms, $script:stamp }
        if ($script:err) { $lines += 'last refresh failed' }
        if (-not $d.available) { $lines += 'balance insufficient' }
        if ($script:low) { $lines += 'LOW CREDIT (alert at {0})' -f $script:alertAt }
        $info.Text = $lines -join "`n"
    }

    # layout, top to bottom
    $bs = $big.GetPreferredSize([Drawing.Size]::Empty)
    $big.Location = New-Object Drawing.Point 14, 6; $big.Size = $bs
    $as = if ($arr.Text) { $arr.GetPreferredSize([Drawing.Size]::Empty) } else { New-Object Drawing.Size 0, 0 }
    $arr.Size = $as; $arr.Location = New-Object Drawing.Point ($big.Right), ($big.Top + $bs.Height - $as.Height - 1)
    $y = $big.Bottom + 2
    $showInfo = ($info.Text -ne '') -and -not $script:compact
    $is = if ($showInfo) { $info.GetPreferredSize([Drawing.Size]::Empty) } else { New-Object Drawing.Size 0, 0 }
    $info.Visible = $showInfo
    $info.Location = New-Object Drawing.Point 16, $y; $info.Size = $is
    if ($showInfo) { $y = $info.Bottom + 4 }
    $cut = [DateTime]::UtcNow.AddHours(-24)
    $script:sparkPts = @($script:hist | Where-Object { $_.t -ge $cut })
    $showSpark = $script:show.Spark -and -not $script:compact -and $script:sparkPts.Count -ge 2
    $showBars = $script:show.Bars -and -not $script:compact
    if ($showBars) { Get-Daily }
    $pad = if ($script:show.Rate) { 24 } else { 0 }
    $w = [Math]::Max([Math]::Max($bs.Width + $as.Width + 28 + $pad, $is.Width + 32), $(if ($showSpark -or $showBars) { 210 } else { 0 }))
    $peakIcon.Location = New-Object Drawing.Point ($w - 26), 9; $peakIcon.Invalidate()
    $spark.Visible = $showSpark
    if ($showSpark) { $spark.SetBounds(16, $y, $w - 26, 34); $y += 38 }
    $bars.Visible = $showBars
    if ($showBars) { $bars.SetBounds(16, $y, $w - 26, 46); $y += 50 }
    $form.ClientSize = New-Object Drawing.Size $w, ($y + 6)

    if ($script:lastSize -ne "$($form.Width)x$($form.Height)") {   # rounded corners
        $script:lastSize = "$($form.Width)x$($form.Height)"
        $path = New-RoundPath $form.Width $form.Height 10
        $old = $form.Region; $form.Region = New-Object Drawing.Region $path
        if ($old) { $old.Dispose() }; $path.Dispose()
    }
    $spark.Invalidate(); $bars.Invalidate(); $form.Invalidate()
}

# Theme + font size
function Set-Theme {
    $th = $themes[$script:theme]
    $script:normalBg = Get-Rgb $th.bg
    $form.BackColor = $script:normalBg
    $info.ForeColor = Get-Rgb $th.sub
    foreach ($c in $spark, $bars) { $c.BackColor = $script:normalBg }
    $sz = @{ 1 = 14, 8; 2 = 18, 9; 3 = 24, 11 }[[int]$script:fontSize]
    # WinForms keeps the OLD font object when the new one is equal by value, so only dispose fonts
    # the labels no longer hold (and never the form's shared default font).
    $made = @((New-Object Drawing.Font 'Segoe UI', ([single]$sz[0]), ([Drawing.FontStyle]::Bold)),
              (New-Object Drawing.Font 'Segoe UI', ([single]($sz[0] * 0.6)), ([Drawing.FontStyle]::Bold)),
              (New-Object Drawing.Font 'Consolas', ([single]$sz[1]), ([Drawing.FontStyle]::Regular)))
    $big.Font = $made[0]; $arr.Font = $made[1]; $info.Font = $made[2]
    $held = @($big.Font, $arr.Font, $info.Font)
    foreach ($f in @($script:fonts) + $made) {
        if ($f -and -not ($held | Where-Object { [object]::ReferenceEquals($_, $f) })) { $f.Dispose() }
    }
    $script:fonts = $held
    $script:lastSize = ''
    Update-View
}

# Tray icon
$tray = New-Object Windows.Forms.NotifyIcon
$tray.Visible = $true
