# Jharokha v1.2 - Phase 2 theek se: music color, beat, charging, hide text - Bina Install wala notch (khud-update button ke saath)
# Windows ke apne PowerShell par chalta hai. Kuch download/install nahi karna.
# Band karna ho to khule panel me upar daayein X dabao.

$ErrorActionPreference = 'Stop'
$script:JharokhaVersion = '1.2'
$script:UpdateBase = 'https://raw.githubusercontent.com/aihellping-del/jharokha-notch/main/'

try {
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
    [System.Windows.Forms.Application]::EnableVisualStyles()

    # Media keys ke liye chhota sa Windows function
    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class JharokhaKeys {
    [DllImport("user32.dll")]
    public static extern void keybd_event(byte bVk, byte bScan, uint dwFlags, UIntPtr dwExtraInfo);
    public static void Send(byte key) {
        keybd_event(key, 0, 0, UIntPtr.Zero);
        keybd_event(key, 0, 0x0002, UIntPtr.Zero);
    }
}
"@

    # Ek hi Jharokha chale, do-do nahi
    $created = $false
    $mutex = New-Object System.Threading.Mutex($true, 'JharokhaNotchSingle', [ref]$created)
    if (-not $created) { return }

    $notesDir = Join-Path $env:APPDATA 'Jharokha'
    if (-not (Test-Path $notesDir)) { New-Item -ItemType Directory -Path $notesDir | Out-Null }
    $notesPath = Join-Path $notesDir 'notes.txt'
    $settingsPath = Join-Path $notesDir 'settings.json'
    $script:theme = 'Notch'
    $script:live = @{ nowPlaying=$true; browserMedia=$true; lyrics=$true; charging=$true; bluetooth=$true; lowBattery=$true; clipCopied=$true; hideClip=$false; runningTimers=$true; timers=$true; calendar=$true; musicColor='Green'; beat='Simple' }
    if (Test-Path $settingsPath) {
        try {
            $saved = Get-Content $settingsPath -Raw | ConvertFrom-Json
            if ($saved.theme) { $script:theme = $saved.theme }
            if ($saved.live) { foreach ($p in $saved.live.PSObject.Properties) { $script:live[$p.Name] = $p.Value } }
        } catch { }
    }
    function Save-Settings {
        try { @{ theme = $script:theme; live = $script:live } | ConvertTo-Json -Depth 4 | Set-Content $settingsPath } catch { }
    }

    $script:expanded = $false
    $script:mouseOutSince = $null
    $script:countdownLeft = [TimeSpan]::Zero
    $script:countdownRunning = $false
    $script:stopwatchMode = $false
    $script:stopwatch = New-Object System.Diagnostics.Stopwatch
    $script:lastTick = Get-Date
    $script:lastClip = ''
    $script:copyingFromHistory = $false
    $script:clipHistory = New-Object System.Collections.ArrayList

    function New-Btn($text, $x, $y, $w, $h) {
        $b = New-Object System.Windows.Forms.Button
        $b.Text = $text
        $b.Location = New-Object System.Drawing.Point($x, $y)
        $b.Size = New-Object System.Drawing.Size($w, $h)
        $b.FlatStyle = 'Flat'
        $b.FlatAppearance.BorderSize = 0
        $b.BackColor = [System.Drawing.Color]::FromArgb(28, 28, 30)
        $b.ForeColor = [System.Drawing.Color]::White
        $b.Font = New-Object System.Drawing.Font('Segoe UI', 10)
        $b.Cursor = 'Hand'
        return $b
    }

    function Format-Time($t) {
        if ($t.TotalHours -ge 1) { return ('{0}:{1:00}:{2:00}' -f [int]$t.TotalHours, $t.Minutes, $t.Seconds) }
        return ('{0:00}:{1:00}' -f [int]$t.TotalMinutes, $t.Seconds)
    }

    # ---------- Main window ----------
    $form = New-Object System.Windows.Forms.Form
    $form.FormBorderStyle = 'None'
    $form.StartPosition = 'Manual'
    $form.TopMost = $true
    $form.ShowInTaskbar = $false
    $form.BackColor = [System.Drawing.Color]::FromArgb(0, 0, 0)
    $form.Opacity = 1.0
    $form.Size = New-Object System.Drawing.Size(190, 34)
    $screen = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
    $form.Location = New-Object System.Drawing.Point([int](($screen.Width - $form.Width) / 2), 0)

    # Band notch par ghadi / timer
    $collapsed = New-Object System.Windows.Forms.Label
    $collapsed.Dock = 'Fill'
    $collapsed.TextAlign = 'MiddleCenter'
    $collapsed.ForeColor = [System.Drawing.Color]::White
    $collapsed.Font = New-Object System.Drawing.Font('Segoe UI', 11, [System.Drawing.FontStyle]::Bold)
    $collapsed.Text = (Get-Date).ToString('hh:mm tt')
    $form.Controls.Add($collapsed)

    # Khula panel
    $panel = New-Object System.Windows.Forms.Panel
    $panel.Dock = 'Fill'
    $panel.BackColor = [System.Drawing.Color]::FromArgb(0, 0, 0)
    $panel.Visible = $false
    $form.Controls.Add($panel)

    $title = New-Object System.Windows.Forms.Label
    $title.Text = 'Jharokha v' + $script:JharokhaVersion
    $title.Location = New-Object System.Drawing.Point(14, 8)
    $title.Size = New-Object System.Drawing.Size(200, 24)
    $title.ForeColor = [System.Drawing.Color]::White
    $title.Font = New-Object System.Drawing.Font('Segoe UI', 12, [System.Drawing.FontStyle]::Bold)
    $panel.Controls.Add($title)

    $closeBtn = New-Btn 'X' 382 6 30 26
    $closeBtn.Add_Click({ $form.Close() })
    $panel.Controls.Add($closeBtn)

    $updateBtn = New-Btn 'Update' 296 6 80 26
    $updateBtn.Font = New-Object System.Drawing.Font('Segoe UI', 9)
    $panel.Controls.Add($updateBtn)
    $updateBtn.Add_Click({
        $updateBtn.Text = 'Dekh raha...'
        $updateBtn.Enabled = $false
        try {
            [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
            $remote = (Invoke-WebRequest -Uri ($script:UpdateBase + 'version.txt') -UseBasicParsing -TimeoutSec 15).Content.Trim()
            if ([version]$remote -le [version]$script:JharokhaVersion) {
                [System.Windows.Forms.MessageBox]::Show("Tumhare paas sabse naya version hai (v$script:JharokhaVersion).", 'Jharokha') | Out-Null
            } else {
                $yes = [System.Windows.Forms.MessageBox]::Show("Naya version v$remote aa gaya hai.`nAbhi update karun? Jharokha band hokar naye version se khulega.", 'Jharokha Update', 'YesNo')
                if ($yes -eq 'Yes') {
                    $tmpFile = Join-Path $env:TEMP 'Jharokha-naya.ps1'
                    Invoke-WebRequest -Uri ($script:UpdateBase + 'Jharokha.ps1') -UseBasicParsing -TimeoutSec 30 -OutFile $tmpFile
                    $code = [System.IO.File]::ReadAllText($tmpFile)
                    if ($code -notmatch 'JharokhaVersion') { throw 'Download ki file sahi nahi lagi, update rok diya.' }
                    $self = $PSCommandPath
                    Copy-Item $self ($self + '.purana') -Force
                    Copy-Item $tmpFile $self -Force
                    $relaunch = "Start-Sleep -Seconds 1; & '$self'"
                    Start-Process 'powershell.exe' -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-WindowStyle','Hidden','-Command', $relaunch)
                    $form.Close()
                    return
                }
            }
        } catch {
            [System.Windows.Forms.MessageBox]::Show("Update nahi ho paya. Internet check karo.`n`n" + $_.Exception.Message, 'Jharokha') | Out-Null
        }
        $updateBtn.Text = 'Update'
        $updateBtn.Enabled = $true
    })

    # Tabs
    $tabNames = @('Timer', 'Clipboard', 'Music', 'Notes', 'Theme', 'Live')
    $tabBtns = @{}
    $panels = @{}
    $x = 14
    foreach ($name in $tabNames) {
        $tb = New-Btn $name $x 38 61 30
        $tb.Font = New-Object System.Drawing.Font('Segoe UI', 9)
        $tb.Tag = $name
        $tabBtns[$name] = $tb
        $panel.Controls.Add($tb)
        $x += 66

        $p = New-Object System.Windows.Forms.Panel
        $p.Location = New-Object System.Drawing.Point(14, 76)
        $p.Size = New-Object System.Drawing.Size(392, 168)
        $p.BackColor = [System.Drawing.Color]::Black
        $p.Visible = $false
        $panels[$name] = $p
        $panel.Controls.Add($p)
    }

    function Select-Tab($name) {
        foreach ($n in $tabNames) {
            $panels[$n].Visible = ($n -eq $name)
            if ($n -eq $name) {
                $tabBtns[$n].BackColor = [System.Drawing.Color]::FromArgb(10, 132, 255)
            } else {
                $tabBtns[$n].BackColor = [System.Drawing.Color]::FromArgb(28, 28, 30)
            }
        }
    }
    foreach ($name in $tabNames) {
        $tabBtns[$name].Add_Click({ param($sender,$e) Select-Tab $sender.Tag })
    }

    # ---------- Timer tab ----------
    $tp = $panels['Timer']
    $timerDisplay = New-Object System.Windows.Forms.Label
    $timerDisplay.Text = '00:00'
    $timerDisplay.Location = New-Object System.Drawing.Point(0, 2)
    $timerDisplay.Size = New-Object System.Drawing.Size(392, 44)
    $timerDisplay.TextAlign = 'MiddleCenter'
    $timerDisplay.ForeColor = [System.Drawing.Color]::White
    $timerDisplay.Font = New-Object System.Drawing.Font('Segoe UI', 26, [System.Drawing.FontStyle]::Bold)
    $tp.Controls.Add($timerDisplay)

    $timerHint = New-Object System.Windows.Forms.Label
    $timerHint.Text = 'Minute chuno, phir Start dabao.'
    $timerHint.Location = New-Object System.Drawing.Point(0, 140)
    $timerHint.Size = New-Object System.Drawing.Size(392, 22)
    $timerHint.TextAlign = 'MiddleCenter'
    $timerHint.ForeColor = [System.Drawing.Color]::FromArgb(170, 170, 170)
    $timerHint.Font = New-Object System.Drawing.Font('Segoe UI', 9)
    $tp.Controls.Add($timerHint)

    function Set-Countdown($minutes) {
        $script:stopwatchMode = $false
        $script:stopwatch.Reset()
        $script:countdownLeft = [TimeSpan]::FromMinutes($minutes)
        $script:countdownRunning = $false
        $startBtn.Text = 'Start'
        $timerDisplay.Text = Format-Time $script:countdownLeft
        $timerHint.Text = 'Timer set ho gaya. Ab Start dabao.'
    }

    $px = 26
    foreach ($m in @(1, 5, 10, 25)) {
        $pb = New-Btn "$m min" $px 52 78 32
        $pb.Tag = $m
        $pb.Add_Click({ param($sender,$e) Set-Countdown ([double]$sender.Tag) })
        $tp.Controls.Add($pb)
        $px += 86
    }

    $customBox = New-Object System.Windows.Forms.TextBox
    $customBox.Location = New-Object System.Drawing.Point(26, 94)
    $customBox.Size = New-Object System.Drawing.Size(70, 30)
    $customBox.Font = New-Object System.Drawing.Font('Segoe UI', 11)
    $tp.Controls.Add($customBox)

    $setBtn = New-Btn 'Set' 102 94 56 30
    $setBtn.Add_Click({
        $v = 0.0
        if ([double]::TryParse($customBox.Text.Trim(), [ref]$v) -and $v -gt 0) {
            Set-Countdown $v
        } else {
            $timerHint.Text = 'Minute sahi likho, jaise 7 ya 2.5'
        }
    })
    $tp.Controls.Add($setBtn)

    $startBtn = New-Btn 'Start' 166 94 84 30
    $startBtn.BackColor = [System.Drawing.Color]::FromArgb(10, 132, 255)
    $startBtn.Add_Click({
        if ($script:stopwatchMode) {
            if ($script:stopwatch.IsRunning) {
                $script:stopwatch.Stop(); $startBtn.Text = 'Start'
            } else {
                $script:stopwatch.Start(); $startBtn.Text = 'Pause'
            }
            return
        }
        if ($script:countdownLeft -le [TimeSpan]::Zero) {
            $timerHint.Text = 'Pehle minute chuno ya Set karo.'
            return
        }
        $script:countdownRunning = -not $script:countdownRunning
        $script:lastTick = Get-Date
        if ($script:countdownRunning) { $startBtn.Text = 'Pause' } else { $startBtn.Text = 'Start' }
    })
    $tp.Controls.Add($startBtn)

    $resetBtn = New-Btn 'Reset' 258 94 70 30
    $resetBtn.Add_Click({
        $script:countdownRunning = $false
        $script:countdownLeft = [TimeSpan]::Zero
        $script:stopwatch.Reset()
        $startBtn.Text = 'Start'
        $timerDisplay.Text = '00:00'
    })
    $tp.Controls.Add($resetBtn)

    $swBtn = New-Btn 'Stopwatch' 334 94 58 30
    $swBtn.Font = New-Object System.Drawing.Font('Segoe UI', 8)
    $swBtn.Add_Click({
        $script:stopwatchMode = -not $script:stopwatchMode
        $script:countdownRunning = $false
        $script:stopwatch.Reset()
        $startBtn.Text = 'Start'
        $timerDisplay.Text = '00:00'
        if ($script:stopwatchMode) {
            $timerHint.Text = 'Stopwatch mode: Start dabao.'
        } else {
            $timerHint.Text = 'Minute chuno, phir Start dabao.'
        }
    })
    $tp.Controls.Add($swBtn)

    # ---------- Clipboard tab ----------
    $cp = $panels['Clipboard']
    $clipList = New-Object System.Windows.Forms.ListBox
    $clipList.Location = New-Object System.Drawing.Point(0, 0)
    $clipList.Size = New-Object System.Drawing.Size(392, 132)
    $clipList.BackColor = [System.Drawing.Color]::FromArgb(18, 18, 20)
    $clipList.ForeColor = [System.Drawing.Color]::White
    $clipList.Font = New-Object System.Drawing.Font('Segoe UI', 10)
    $clipList.BorderStyle = 'None'
    $cp.Controls.Add($clipList)

    $clipHint = New-Object System.Windows.Forms.Label
    $clipHint.Text = 'Jo copy karoge wo yahan aayega. Item par click = wapas copy.'
    $clipHint.Location = New-Object System.Drawing.Point(0, 138)
    $clipHint.Size = New-Object System.Drawing.Size(300, 22)
    $clipHint.ForeColor = [System.Drawing.Color]::FromArgb(170, 170, 170)
    $clipHint.Font = New-Object System.Drawing.Font('Segoe UI', 8)
    $cp.Controls.Add($clipHint)

    $clearBtn = New-Btn 'Saaf karo' 306 134 86 28
    $clearBtn.Add_Click({
        $script:clipHistory.Clear()
        $clipList.Items.Clear()
    })
    $cp.Controls.Add($clearBtn)

    $clipList.Add_SelectedIndexChanged({
        if ($clipList.SelectedIndex -lt 0) { return }
        try {
            $item = [string]$script:clipHistory[$clipList.SelectedIndex]
            $script:copyingFromHistory = $true
            $script:lastClip = $item
            [System.Windows.Forms.Clipboard]::SetText($item)
        } catch { }
        $clipList.ClearSelected()
    })

    function Looks-LikePassword($t) {
        $t = $t.Trim()
        if ($t.Length -eq 0) { return $true }
        if ($t.Contains(' ') -or $t.Contains("`n")) { return $false }
        if ($t -match '^\d{4,8}$') { return $true }
        if ($t.Length -ge 8 -and $t.Length -le 64 -and
            $t -cmatch '[A-Z]' -and $t -cmatch '[a-z]' -and $t -match '\d') { return $true }
        return $false
    }

    # ---------- Music tab ----------
    $mp = $panels['Music']
    $musicHint = New-Object System.Windows.Forms.Label
    $musicHint.Text = 'Jo gaana chal raha hai, usee ko control karo'
    $musicHint.Location = New-Object System.Drawing.Point(0, 18)
    $musicHint.Size = New-Object System.Drawing.Size(392, 24)
    $musicHint.TextAlign = 'MiddleCenter'
    $musicHint.ForeColor = [System.Drawing.Color]::FromArgb(170, 170, 170)
    $musicHint.Font = New-Object System.Drawing.Font('Segoe UI', 10)
    $mp.Controls.Add($musicHint)

    $prevBtn = New-Btn '<< Pichla' 36 66 100 48
    $prevBtn.Add_Click({ [JharokhaKeys]::Send(0xB1) })
    $mp.Controls.Add($prevBtn)

    $playBtn = New-Btn 'Play / Pause' 146 66 100 48
    $playBtn.BackColor = [System.Drawing.Color]::FromArgb(10, 132, 255)
    $playBtn.Add_Click({ [JharokhaKeys]::Send(0xB3) })
    $mp.Controls.Add($playBtn)

    $nextBtn = New-Btn 'Agla >>' 256 66 100 48
    $nextBtn.Add_Click({ [JharokhaKeys]::Send(0xB0) })
    $mp.Controls.Add($nextBtn)

    # ---------- Notes tab ----------
    $np = $panels['Notes']
    $notesBox = New-Object System.Windows.Forms.TextBox
    $notesBox.Multiline = $true
    $notesBox.ScrollBars = 'Vertical'
    $notesBox.Location = New-Object System.Drawing.Point(0, 0)
    $notesBox.Size = New-Object System.Drawing.Size(392, 132)
    $notesBox.BackColor = [System.Drawing.Color]::FromArgb(18, 18, 20)
    $notesBox.ForeColor = [System.Drawing.Color]::White
    $notesBox.Font = New-Object System.Drawing.Font('Segoe UI', 11)
    $notesBox.BorderStyle = 'None'
    if (Test-Path $notesPath) {
        try { $notesBox.Text = [System.IO.File]::ReadAllText($notesPath) } catch { }
    }
    $np.Controls.Add($notesBox)

    $notesStatus = New-Object System.Windows.Forms.Label
    $notesStatus.Text = 'Likho, apne aap save ho jayega (sirf is PC par).'
    $notesStatus.Location = New-Object System.Drawing.Point(0, 140)
    $notesStatus.Size = New-Object System.Drawing.Size(392, 22)
    $notesStatus.ForeColor = [System.Drawing.Color]::FromArgb(170, 170, 170)
    $notesStatus.Font = New-Object System.Drawing.Font('Segoe UI', 8)
    $np.Controls.Add($notesStatus)

    $saveTimer = New-Object System.Windows.Forms.Timer
    $saveTimer.Interval = 700
    $saveTimer.Add_Tick({
        $saveTimer.Stop()
        try {
            [System.IO.File]::WriteAllText($notesPath, $notesBox.Text)
            $notesStatus.Text = 'Save ho gaya (sirf is PC par).'
        } catch {
            $notesStatus.Text = 'Save nahi ho paya, phir likh kar dekho.'
        }
    })
    $notesBox.Add_TextChanged({
        $notesStatus.Text = 'Save ho raha hai...'
        $saveTimer.Stop(); $saveTimer.Start()
    })



    # ---------- Theme tab ----------
    $thp = $panels['Theme']
    $themeHint = New-Object System.Windows.Forms.Label
    $themeHint.Text = 'Design chuno, turant badal jayega. Yaad bhi rahega.'
    $themeHint.Location = New-Object System.Drawing.Point(0, 2)
    $themeHint.Size = New-Object System.Drawing.Size(392, 22)
    $themeHint.TextAlign = 'MiddleCenter'
    $themeHint.ForeColor = [System.Drawing.Color]::FromArgb(170, 170, 170)
    $themeHint.Font = New-Object System.Drawing.Font('Segoe UI', 9)
    $thp.Controls.Add($themeHint)
    $themeBtns = @{}
    $tx = 6; $ty = 34
    foreach ($tn in @('Pure Black', 'Notch', 'Jade', 'Breathe')) {
        $b = New-Btn $tn $tx $ty 186 52
        $b.Tag = $tn
        $b.Font = New-Object System.Drawing.Font('Segoe UI', 11, [System.Drawing.FontStyle]::Bold)
        $b.Add_Click({ param($sender,$e) Apply-Theme $sender.Tag })
        $thp.Controls.Add($b)
        $themeBtns[$tn] = $b
        $tx += 194
        if ($tx -gt 300) { $tx = 6; $ty += 60 }
    }
    function Apply-Theme($name) {
        $script:theme = $name
        Save-Settings
        switch ($name) {
            'Pure Black' { $form.BackColor = [System.Drawing.Color]::Black; $panel.BackColor = [System.Drawing.Color]::Black; $form.Opacity = 1.0 }
            'Notch'      { $form.BackColor = [System.Drawing.Color]::Black; $panel.BackColor = [System.Drawing.Color]::Black; $form.Opacity = 1.0 }
            'Jade'       { $form.BackColor = [System.Drawing.Color]::Black; $panel.BackColor = [System.Drawing.Color]::Black; $form.Opacity = 1.0 }
            'Breathe'    { $form.BackColor = [System.Drawing.Color]::Black; $panel.BackColor = [System.Drawing.Color]::Black; $form.Opacity = 1.0 }
        }
        foreach ($k in $themeBtns.Keys) {
            if ($k -eq $name) { $themeBtns[$k].BackColor = [System.Drawing.Color]::FromArgb(10, 132, 255) }
            else { $themeBtns[$k].BackColor = [System.Drawing.Color]::FromArgb(28, 28, 30) }
        }
        $collapsed.Visible = ($name -ne 'Jade') -and (-not $script:expanded)
        $form.Invalidate()
    }


    # ---------- Live Activities settings ----------
    $lp = $panels['Live']
    $liveTitle = New-Object System.Windows.Forms.Label
    $liveTitle.Text = 'Live Activities - kaun si ghatna notch khole'
    $liveTitle.Location = New-Object System.Drawing.Point(0, 0)
    $liveTitle.Size = New-Object System.Drawing.Size(392, 20)
    $liveTitle.TextAlign = 'MiddleCenter'
    $liveTitle.ForeColor = [System.Drawing.Color]::White
    $liveTitle.Font = New-Object System.Drawing.Font('Segoe UI', 9, [System.Drawing.FontStyle]::Bold)
    $lp.Controls.Add($liveTitle)
    $liveScroll = New-Object System.Windows.Forms.Panel
    $liveScroll.Location = New-Object System.Drawing.Point(0, 22)
    $liveScroll.Size = New-Object System.Drawing.Size(392, 146)
    $liveScroll.AutoScroll = $true
    $liveScroll.BackColor = [System.Drawing.Color]::Black
    $lp.Controls.Add($liveScroll)
    $liveItems = @(
        @('nowPlaying','Now Playing','Chal raha gaana notch me'),
        @('browserMedia','Browser Media','Browser ka video/gaana notch me'),
        @('lyrics','Lyrics','Gaane ke bol, jab milein'),
        @('charging','Battery Charging','Charger lage/hate/full ho to batao'),
        @('bluetooth','Bluetooth Devices','Juda device batao'),
        @('lowBattery','Low Battery 30%','Device battery kam ho to ek baar batao'),
        @('clipCopied','Clipboard Copied','Copy karne par chhoti pushti'),
        @('hideClip','Hide Copied Text','Asli text ki jagah sirf Text/Image'),
        @('runningTimers','Running Timers','Chalta timer band notch par'),
        @('timers','Timers','Timer poora ho to batao'),
        @('calendar','Calendar Alerts','Aane wale event ki chetaavni')
    )
    $ly = 2
    foreach ($item in $liveItems) {
        $key = $item[0]
        $lab = New-Object System.Windows.Forms.Label
        $lab.Text = $item[1] + ' - ' + $item[2]
        $lab.Location = New-Object System.Drawing.Point(4, ($ly + 4))
        $lab.Size = New-Object System.Drawing.Size(300, 20)
        $lab.ForeColor = [System.Drawing.Color]::White
        $lab.Font = New-Object System.Drawing.Font('Segoe UI', 8)
        $liveScroll.Controls.Add($lab)
        $tog = New-Btn '' 312 $ly 62 26
        $tog.Tag = $key
        $tog.Font = New-Object System.Drawing.Font('Segoe UI', 9, [System.Drawing.FontStyle]::Bold)
        if ($script:live[$key]) { $tog.Text = 'ON'; $tog.BackColor = [System.Drawing.Color]::FromArgb(48, 209, 88) }
        else { $tog.Text = 'OFF'; $tog.BackColor = [System.Drawing.Color]::FromArgb(58, 58, 62) }
        $tog.Add_Click({ param($sender,$e)
            $k = $sender.Tag
            $script:live[$k] = -not $script:live[$k]
            Save-Settings
            if ($script:live[$k]) { $sender.Text = 'ON'; $sender.BackColor = [System.Drawing.Color]::FromArgb(48, 209, 88) }
            else { $sender.Text = 'OFF'; $sender.BackColor = [System.Drawing.Color]::FromArgb(58, 58, 62) }
        })
        $liveScroll.Controls.Add($tog)
        $ly += 30
    }


    # Music color + Beat, Live list ke neeche
    $colorLab = New-Object System.Windows.Forms.Label
    $colorLab.Text = 'Music Color'
    $colorLab.Location = New-Object System.Drawing.Point(4, ($ly + 6))
    $colorLab.Size = New-Object System.Drawing.Size(200, 20)
    $colorLab.ForeColor = [System.Drawing.Color]::White
    $colorLab.Font = New-Object System.Drawing.Font('Segoe UI', 9, [System.Drawing.FontStyle]::Bold)
    $liveScroll.Controls.Add($colorLab)
    $ly += 28
    $colorMap = @{ 'White'='255,255,255'; 'Red'='255,59,48'; 'Pink'='255,45,120'; 'Purple'='175,82,222'; 'Blue'='10,132,255'; 'Cyan'='100,210,255'; 'Green'='48,209,88'; 'Yellow'='255,214,10' }
    $cx2 = 4
    foreach ($cn in @('White','Red','Pink','Purple','Blue','Cyan','Green','Yellow')) {
        $parts = $colorMap[$cn].Split(',')
        $cb = New-Btn '' $cx2 $ly 34 26
        $cb.BackColor = [System.Drawing.Color]::FromArgb([int]$parts[0], [int]$parts[1], [int]$parts[2])
        $cb.Tag = $cn
        $cb.Add_Click({ param($sender,$e) $script:live.musicColor = $sender.Tag; Save-Settings; $colorLab.Text = 'Music Color: ' + $sender.Tag })
        $liveScroll.Controls.Add($cb)
        $cx2 += 40
    }
    $customBtn = New-Btn 'Custom...' 326 $ly 52 26
    $customBtn.Font = New-Object System.Drawing.Font('Segoe UI', 8)
    $customBtn.Add_Click({
        $dlg = New-Object System.Windows.Forms.ColorDialog
        if ($dlg.ShowDialog() -eq 'OK') {
            $script:live.musicColor = ('{0},{1},{2}' -f $dlg.Color.R, $dlg.Color.G, $dlg.Color.B)
            Save-Settings
            $colorLab.Text = 'Music Color: Custom'
        }
    })
    $liveScroll.Controls.Add($customBtn)
    $ly += 34
    $beatLab = New-Object System.Windows.Forms.Label
    $beatLab.Text = 'Beat'
    $beatLab.Location = New-Object System.Drawing.Point(4, ($ly + 4))
    $beatLab.Size = New-Object System.Drawing.Size(80, 20)
    $beatLab.ForeColor = [System.Drawing.Color]::White
    $beatLab.Font = New-Object System.Drawing.Font('Segoe UI', 9, [System.Drawing.FontStyle]::Bold)
    $liveScroll.Controls.Add($beatLab)
    foreach ($bn in @('Simple','Live')) {
        $bb = New-Btn $bn (90 + $(if ($bn -eq 'Live') { 84 } else { 0 })) $ly 80 26
        $bb.Tag = $bn
        if ($script:live.beat -eq $bn) { $bb.BackColor = [System.Drawing.Color]::FromArgb(10, 132, 255) }
        $bb.Add_Click({ param($sender,$e) $script:live.beat = $sender.Tag; Save-Settings })
        $liveScroll.Controls.Add($bb)
    }

    # Notch ki shakal - screen ke kinare se nikla hua, ghumaavdaar
    function Set-NotchShape {
        $w = $form.Width; $h = $form.Height
        if ($h -lt 60) { $flare = 22; $r = 12; $curve = 16 }
        else { $flare = 26; $r = 20; $curve = 34 }
        $path = New-Object System.Drawing.Drawing2D.GraphicsPath
        $path.StartFigure()
        $path.AddLine(0, 0, $w, 0)
        $path.AddBezier($w, 0, ($w - 4), [int]($curve * 0.7), ($w - $flare), $curve, ($w - $flare), ($curve + 4))
        $path.AddLine(($w - $flare), ($curve + 4), ($w - $flare), ($h - $r))
        $path.AddArc(($w - $flare - 2 * $r), ($h - 2 * $r), (2 * $r), (2 * $r), 0, 90)
        $path.AddLine(($w - $flare - $r), $h, ($flare + $r), $h)
        $path.AddArc($flare, ($h - 2 * $r), (2 * $r), (2 * $r), 90, 90)
        $path.AddLine($flare, ($h - $r), $flare, ($curve + 4))
        $path.AddBezier($flare, ($curve + 4), $flare, $curve, 4, [int]($curve * 0.7), 0, 0)
        $path.CloseFigure()
        $script:notchPath = $path
        $form.Region = New-Object System.Drawing.Region($path)
        $form.Invalidate()
    }

    # ---------- Khulna / band hona ----------
    function Expand-Panel {
        if ($script:expanded) { return }
        $script:expanded = $true
        $collapsed.Visible = $false
        $panel.Visible = $true
        $form.Size = New-Object System.Drawing.Size(420, 262)
        $s = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
        $form.Location = New-Object System.Drawing.Point([int](($s.Width - $form.Width) / 2), 0)
        Set-NotchShape
    }
    function Collapse-Panel {
        if (-not $script:expanded) { return }
        $script:expanded = $false
        $panel.Visible = $false
        $collapsed.Visible = ($script:theme -ne 'Jade')
        $form.Size = New-Object System.Drawing.Size(190, 34)
        $s = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
        $form.Location = New-Object System.Drawing.Point([int](($s.Width - $form.Width) / 2), 0)
        Set-NotchShape
    }
    $collapsed.Add_Click({ Expand-Panel })
    $form.Add_Click({ if (-not $script:expanded) { Expand-Panel } })


    # Kinare par halki safed rekha, photo jaisi
    $form.Add_Paint({
        param($sender, $e)
        if ($script:notchPath) {
            $e.Graphics.SmoothingMode = 'AntiAlias'
            if ($script:theme -eq 'Breathe') {
                $glow = [int](120 + 100 * [Math]::Sin((Get-Date).TimeOfDay.TotalSeconds * 2.2))
                $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb($glow, 120, 180, 255), 2)
            } elseif ($script:theme -eq 'Pure Black') {
                $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(40, 255, 255, 255), 1)
            } else {
                $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(90, 255, 255, 255), 1)
            }
            $e.Graphics.DrawPath($pen, $script:notchPath)
            $pen.Dispose()
            if ($script:theme -eq 'Jade' -and -not $script:expanded) {
                $pos = [System.Windows.Forms.Cursor]::Position
                $dist = [Math]::Abs($pos.X - ($form.Left + $form.Width / 2)) + [Math]::Abs($pos.Y - 20)
                $open = [Math]::Max(0.15, [Math]::Min(1.0, 1.4 - $dist / 500.0))
                foreach ($ex in @(($form.Width / 2 - 34), ($form.Width / 2 + 12))) {
                    $eh = 16 * $open
                    $eyeBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(80, 230, 140))
                    $e.Graphics.FillEllipse($eyeBrush, $ex, (17 - $eh / 2), 22, $eh)
                    $eyeBrush.Dispose()
                    $pw = 3 + 5 * $open
                    $pupilBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::Black)
                    $e.Graphics.FillEllipse($pupilBrush, ($ex + 11 - $pw / 2), (17 - $eh / 2), $pw, $eh)
                    $pupilBrush.Dispose()
                }
            }
        }
    })

    Select-Tab 'Timer'
    Set-NotchShape
    Apply-Theme $script:theme

    # Har 200ms: mouse kahan hai, timer, ghadi, clipboard
    $tick = New-Object System.Windows.Forms.Timer
    $tick.Interval = 200
    $tick.Add_Tick({
        try {
            $pos = [System.Windows.Forms.Cursor]::Position
            $inside = $form.Bounds.Contains($pos)
            if ($inside) {
                $script:mouseOutSince = $null
                if (-not $script:expanded) { Expand-Panel }
            } elseif ($script:expanded -and -not $form.ContainsFocus) {
                if ($null -eq $script:mouseOutSince) { $script:mouseOutSince = Get-Date }
                elseif (((Get-Date) - $script:mouseOutSince).TotalMilliseconds -gt 700) {
                    Collapse-Panel
                    $script:mouseOutSince = $null
                }
            }

            if ($script:theme -eq 'Breathe' -or ($script:theme -eq 'Jade' -and -not $script:expanded)) { $form.Invalidate() }
            if ($script:live.charging) {
                $ps = [System.Windows.Forms.SystemInformation]::PowerStatus
                $chargingNow = ($ps.PowerLineStatus -eq 'Online')
                if ($null -ne $script:wasCharging -and $chargingNow -ne $script:wasCharging) {
                    $pct = [int]($ps.BatteryLifePercent * 100)
                    if ($chargingNow) { $collapsed.Text = "Charging $pct%" } else { $collapsed.Text = "Charger hata $pct%" }
                    Expand-Panel
                }
                $script:wasCharging = $chargingNow
            }
            $now = Get-Date
            if ($script:stopwatchMode -and $script:stopwatch.IsRunning) {
                $timerDisplay.Text = Format-Time $script:stopwatch.Elapsed
            } elseif ($script:countdownRunning) {
                $elapsed = $now - $script:lastTick
                if ($elapsed.TotalSeconds -gt 2) { $elapsed = [TimeSpan]::FromMilliseconds(200) }
                $script:countdownLeft = $script:countdownLeft - $elapsed
                if ($script:countdownLeft -le [TimeSpan]::Zero) {
                    $script:countdownLeft = [TimeSpan]::Zero
                    $script:countdownRunning = $false
                    $startBtn.Text = 'Start'
                    $timerDisplay.Text = '00:00'
                    $timerHint.Text = 'Samay poora!'
                    [System.Media.SystemSounds]::Exclamation.Play()
                    Expand-Panel
                
    # Kinare par halki safed rekha, photo jaisi
    $form.Add_Paint({
        param($sender, $e)
        if ($script:notchPath) {
            $e.Graphics.SmoothingMode = 'AntiAlias'
            if ($script:theme -eq 'Breathe') {
                $glow = [int](120 + 100 * [Math]::Sin((Get-Date).TimeOfDay.TotalSeconds * 2.2))
                $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb($glow, 120, 180, 255), 2)
            } elseif ($script:theme -eq 'Pure Black') {
                $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(40, 255, 255, 255), 1)
            } else {
                $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(90, 255, 255, 255), 1)
            }
            $e.Graphics.DrawPath($pen, $script:notchPath)
            $pen.Dispose()
            if ($script:theme -eq 'Jade' -and -not $script:expanded) {
                $pos = [System.Windows.Forms.Cursor]::Position
                $dist = [Math]::Abs($pos.X - ($form.Left + $form.Width / 2)) + [Math]::Abs($pos.Y - 20)
                $open = [Math]::Max(0.15, [Math]::Min(1.0, 1.4 - $dist / 500.0))
                foreach ($ex in @(($form.Width / 2 - 34), ($form.Width / 2 + 12))) {
                    $eh = 16 * $open
                    $eyeBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(80, 230, 140))
                    $e.Graphics.FillEllipse($eyeBrush, $ex, (17 - $eh / 2), 22, $eh)
                    $eyeBrush.Dispose()
                    $pw = 3 + 5 * $open
                    $pupilBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::Black)
                    $e.Graphics.FillEllipse($pupilBrush, ($ex + 11 - $pw / 2), (17 - $eh / 2), $pw, $eh)
                    $pupilBrush.Dispose()
                }
            }
        }
    })

    Select-Tab 'Timer'
    Set-NotchShape
    Apply-Theme $script:theme
                } else {
                    $timerDisplay.Text = Format-Time $script:countdownLeft
                }
            }
            $script:lastTick = $now

            if ($script:countdownRunning -or $script:countdownLeft -gt [TimeSpan]::Zero) {
                $collapsed.Text = 'Timer ' + (Format-Time $script:countdownLeft)
            } elseif ($script:stopwatchMode -and $script:stopwatch.IsRunning) {
                $collapsed.Text = Format-Time $script:stopwatch.Elapsed
            } else {
                $collapsed.Text = $now.ToString('hh:mm tt')
            }

            # Clipboard history (password/OTP jaisi cheez nahi rakhi jati)
            if ([System.Windows.Forms.Clipboard]::ContainsText()) {
                $text = [System.Windows.Forms.Clipboard]::GetText()
                if ($text -and $text.Trim().Length -gt 0 -and $text -ne $script:lastClip) {
                    $script:lastClip = $text
                    if ($script:copyingFromHistory) {
                        $script:copyingFromHistory = $false
                    } elseif (-not (Looks-LikePassword $text)) {
                        $item = $text.Trim()
                        if ($item.Length -gt 500) { $item = $item.Substring(0, 500) }
                        [void]$script:clipHistory.Remove($item)
                        $script:clipHistory.Insert(0, $item)
                        while ($script:clipHistory.Count -gt 30) {
                            $script:clipHistory.RemoveAt($script:clipHistory.Count - 1)
                        }
                        if ($script:live.clipCopied) { $collapsed.Text = 'Copy ho gaya' }
                        $clipList.Items.Clear()
                        foreach ($h in $script:clipHistory) {
                            if ($script:live.hideClip) { $oneLine = 'Text' } else { $oneLine = ($h -replace '\s+', ' ') }
                            if ($oneLine.Length -gt 60) { $oneLine = $oneLine.Substring(0, 60) + '...' }
                            [void]$clipList.Items.Add($oneLine)
                        }
                    }
                }
            }
        } catch { }
    })
    $tick.Start()

    [void]$form.ShowDialog()
}
catch {
    try {
        Add-Type -AssemblyName System.Windows.Forms
        [System.Windows.Forms.MessageBox]::Show(
            "Jharokha chalne me atka.`n`n" + $_.Exception.Message + "`n`nIs window ki screenshot Minu ko bhej do.",
            'Jharokha') | Out-Null
    } catch { }
}
