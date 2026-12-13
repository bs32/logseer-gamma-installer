#requires -Version 5.1
<#
.SYNOPSIS
  v1.4: WinForms GUI + interactive verbose progress installer for Anomaly 1.5.3 + GAMMA RC3 + xrRazom 1.5 Slim on A:\STALKER.
  DirectX: offline June 2010 redist instead of dxwebsetup.exe.
  Uses the existing Anomaly archive. No backups, game tests or AV exclusions.
  Run as the normal Windows user; UAC is requested only for system dependencies.
  Official guides:
  https://github.com/Grokitach/Stalker_GAMMA/wiki/Installing-GAMMA
  https://www.moddb.com/mods/stalker-anomaly/addons/xrrazom-stalker-anomaly-co-op-slim
.EXAMPLE
  powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File .\Install-STALKER-GAMMA-Coop-v1.4.ps1
.EXAMPLE
  .\Install-STALKER-GAMMA-Coop-v1.4.ps1 -AnomalyArchive 'A:\Downloads\Anomaly-1.5.3-Full.2.7z'
#>
[CmdletBinding()]
param(
    [string]$AnomalyArchive,
    [string]$GammaArchive,
    [string]$CoopArchive,
    [string]$LauncherArchive,
    [string]$VcInstaller,
    [string]$DirectXInstaller,
    [string]$SevenZipExe,
    [switch]$SkipDependencies,
    [string]$ArtPath,
    [string]$MusicFile,
    [switch]$NoOnlineArt,
    [switch]$GuiOnly,
    [switch]$NoShow,
    [string]$InstallDirectory = 'A:\STALKER'
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'Continue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
# The portable wrapper sets this to the EXE directory; normal PS1 launches use PSScriptRoot.
$PortableHome = $PSScriptRoot
if ($env:LOGSEER_GAMMA_PORTABLE_HOME -and (Test-Path -LiteralPath $env:LOGSEER_GAMMA_PORTABLE_HOME -PathType Container)) {
    $PortableHome = $env:LOGSEER_GAMMA_PORTABLE_HOME
}
$Root = $InstallDirectory
$Anomaly = [IO.Path]::Combine($Root, 'Anomaly')
$Gamma = [IO.Path]::Combine($Root, 'GAMMA')
$Downloads = [IO.Path]::Combine($Root, 'Downloads')
$Work = [IO.Path]::Combine($Root, 'Installer')
$State = [IO.Path]::Combine($Work, 'state')
$GammaPage = 'https://www.mediafire.com/file_premium/xgldcs2qbzpcz20/GAMMA_RC3.7z/file'
$GammaMirror = 'https://gofile.io/d/Y8NnGS'
$LauncherPage = 'https://www.mediafire.com/file_premium/j0utbeejnxcdku7/G.A.M.M.A._Launcher_v8.6.7z/file'
$CoopPage = 'https://www.moddb.com/mods/stalker-anomaly/addons/xrrazom-stalker-anomaly-co-op-slim'
$CoopStart = 'https://www.moddb.com/addons/start/314090'
$BrowserAgent = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/131.0.0.0 Safari/537.36'
$script:Stage = 0
$script:StageCount = 6
$script:StageName = 'Подготовка'
$script:Operation = ''
$script:OperationStarted = Get-Date
$script:LastPercent = -1
$script:LastLoggedPercent = -10
$script:TranscriptStarted = $false
# WinForms front end. Console output remains available and is transcribed.
$script:Ui = $null
$script:UiFinished = $false
$script:UiImageClient = $null
$script:Music = $null
$script:MusicOn = $false
$script:MusicPath = ''
$script:InitWatch = $false
$script:SeenEngine = @{}
$script:SeenLauncher = @{}
$script:WatchGameDir = ''
$script:StartTime = Get-Date
$script:StopRequested = $false
function Ui-Pump { if ($script:Ui) { [System.Windows.Forms.Application]::DoEvents() } }
function Ui-Log([string]$Text,[ConsoleColor]$Color = 'Gray') {
    if (-not $script:Ui) { return }
    $box = $script:Ui.Log
    $palette = @{ Red='#ff8375'; Yellow='#efc66c'; Green='#a3c78b'; Cyan='#b5d5cc'; DarkCyan='#90b7af'; DarkGray='#a1aaa2'; Gray='#d0d5c9'; White='#ffffff' }
    $hex = $palette[[string]$Color]; if (-not $hex) { $hex = '#d0d5c9' }
    if ($box.TextLength -gt 300000) { $box.Select(0,100000); $box.SelectedText = '' }
    $box.SelectionStart = $box.TextLength; $box.SelectionLength = 0
    $box.SelectionColor = [Drawing.ColorTranslator]::FromHtml($hex)
    $box.AppendText($Text + [Environment]::NewLine)
    if ($script:Ui.AutoScroll.Checked) { $box.ScrollToCaret() }
    Ui-Pump
}
function Write-Host {
    param([Parameter(Position=0,ValueFromRemainingArguments=$true)][object[]]$Object,[ConsoleColor]$ForegroundColor='Gray')
    $line = ($Object -join ' ')
    Microsoft.PowerShell.Utility\Write-Host $line -ForegroundColor $ForegroundColor
    Ui-Log $line $ForegroundColor
}
function Write-Warning([string]$Message) { Microsoft.PowerShell.Utility\Write-Warning $Message; Ui-Log "WARNING: $Message" Yellow }
function Ui-Color([string]$Hex) { [Drawing.ColorTranslator]::FromHtml($Hex) }
function Ui-Button([string]$Text,[int]$X,[int]$Y,[int]$W,[int]$H=34) {
    $b = New-Object System.Windows.Forms.Button
    $b.Text=$Text; $b.SetBounds($X,$Y,$W,$H); $b.FlatStyle='Flat'; $b.FlatAppearance.BorderColor=(Ui-Color '#66705e'); $b.BackColor=(Ui-Color '#303a30'); $b.ForeColor=(Ui-Color '#e6e5d7'); $b.UseVisualStyleBackColor=$false
    return $b
}
function Ui-Label([string]$Text,[int]$X,[int]$Y,[int]$W,[int]$H=25) {
    $l=New-Object System.Windows.Forms.Label; $l.Text=$Text; $l.SetBounds($X,$Y,$W,$H); $l.ForeColor=(Ui-Color '#d9ddcc'); return $l
}
function Ui-SetArt([string]$Path) {
    $stream=[IO.File]::OpenRead($Path)
    try { $img=[Drawing.Image]::FromStream($stream); try { $copy=[Drawing.Bitmap]::new($img) } finally { $img.Dispose() } } finally { $stream.Dispose() }
    $old=$script:Ui.Art.Image; $script:Ui.Art.Image=$copy; if ($old) { $old.Dispose() }
    Write-Host "Оформление: $Path" -ForegroundColor Green
}
function Ui-PlayMusic {
    if (-not $script:Music -or -not $script:MusicPath) { return }
    $script:Music.Open([uri]$script:MusicPath); $script:Music.Volume=($script:Ui.Volume.Value / 100.0); $script:Music.Play(); $script:MusicOn=$true; $script:Ui.MusicButton.Text='Музыка: ВКЛ'
}
function Get-GameProcesses([string]$Directory) {
    foreach ($p in @(Get-Process -Name 'AnomalyLauncher','AnomalyDX*','Anomaly*','xrEngine' -ErrorAction SilentlyContinue | Sort-Object Id -Unique)) {
        try { $path=$p.Path; if ($path -and $path.StartsWith(($Directory.TrimEnd('\')+'\'),[StringComparison]::OrdinalIgnoreCase)) { $p } } catch { }
    }
}
function Watch-Game {
    if (-not $script:InitWatch) { return }
    foreach ($p in @(Get-GameProcesses $script:WatchGameDir)) {
        if ($p.ProcessName -eq 'AnomalyLauncher') { $map=$script:SeenLauncher } else { $map=$script:SeenEngine }
        if (-not $map.ContainsKey($p.Id)) { $map[$p.Id]=$p.ProcessName; Microsoft.PowerShell.Utility\Write-Host "[INIT] PID $($p.Id): $($p.ProcessName)"; $script:Ui.Log.AppendText("[INIT] PID $($p.Id): $($p.ProcessName)`r`n") }
    }
}
function Initialize-UI([switch]$DeferArt) {
    Add-Type -AssemblyName System.Windows.Forms,System.Drawing,PresentationCore,WindowsBase
    [Windows.Forms.Application]::EnableVisualStyles()
    $f=New-Object System.Windows.Forms.Form; $f.Text='LOGSEER / G.A.M.M.A. CO-OP DEPLOYMENT 1.4.2'; $f.StartPosition='CenterScreen'; $f.ClientSize=New-Object System.Drawing.Size(1060,730); $f.FormBorderStyle='FixedDialog'; $f.MaximizeBox=$false; $f.BackColor=(Ui-Color '#171e19'); $f.ForeColor=(Ui-Color '#d9ddcc'); $f.Font=New-Object System.Drawing.Font('Segoe UI',10)
    $art=New-Object System.Windows.Forms.PictureBox; $art.SetBounds(14,14,300,140); $art.SizeMode='Zoom'; $art.BackColor=(Ui-Color '#232c23'); $f.Controls.Add($art)
    $title=Ui-Label 'G.A.M.M.A. / CO-OP' 330 20 700 45; $title.Font=New-Object System.Drawing.Font('Segoe UI Semibold',27); $title.ForeColor=(Ui-Color '#e8d18c'); $f.Controls.Add($title)
    $sub=Ui-Label "LOGSEER  //  НЕОФИЦИАЛЬНЫЙ УСТАНОВЩИК  //  $Root" 334 70 700 28; $sub.AutoEllipsis=$true; $f.Controls.Add($sub)
    $meta=Ui-Label 'ANOMALY 1.5.3   |   GAMMA RC3   |   xrRazom 1.5 Slim' 334 101 700 26; $f.Controls.Add($meta)
    $artCredit=Ui-Label 'Арт: репозиторий Grokitach / GAMMA' 14 155 315 22; $artCredit.Font=New-Object System.Drawing.Font('Segoe UI',8); $f.Controls.Add($artCredit)
    $musicButton=Ui-Button 'Музыка: ВЫКЛ' 334 135 145; $f.Controls.Add($musicButton)
    $volumeLabel=Ui-Label 'Громкость' 495 141 90 24; $f.Controls.Add($volumeLabel)
    $volume=New-Object System.Windows.Forms.TrackBar; $volume.SetBounds(584,132,170,40); $volume.Minimum=0; $volume.Maximum=100; $volume.Value=28; $volume.TickStyle='None'; $f.Controls.Add($volume)
    $clock=Ui-Label '00:00:00' 860 140 180 24; $f.Controls.Add($clock)
    $stage=Ui-Label 'Подготовка' 14 187 1028 27; $stage.Font=New-Object System.Drawing.Font('Segoe UI Semibold',12); $f.Controls.Add($stage)
    $overall=New-Object System.Windows.Forms.ProgressBar; $overall.SetBounds(14,216,1032,18); $f.Controls.Add($overall)
    $op=Ui-Label 'Ожидание запуска' 14 242 1032 25; $f.Controls.Add($op)
    $current=New-Object System.Windows.Forms.ProgressBar; $current.SetBounds(14,269,1032,16); $current.MarqueeAnimationSpeed=28; $f.Controls.Add($current)
    $detail=Ui-Label '' 14 292 1032 24; $f.Controls.Add($detail)
    $steps=New-Object System.Windows.Forms.ListBox; $steps.SetBounds(14,324,245,342); $steps.BackColor=(Ui-Color '#232c23'); $steps.ForeColor=(Ui-Color '#d9ddcc'); $steps.BorderStyle='FixedSingle'; $steps.IntegralHeight=$false
    foreach($s in @('01  Зависимости','02  Anomaly / распаковка','03  Anomaly / первый запуск','04  GAMMA RC3','05  GAMMA Launcher','06  xrRazom / MO2')) { [void]$steps.Items.Add($s) }; $f.Controls.Add($steps)
    $box=New-Object System.Windows.Forms.RichTextBox; $box.SetBounds(270,324,776,342); $box.BackColor=(Ui-Color '#101510'); $box.ForeColor=(Ui-Color '#d0d5c9'); $box.Font=New-Object System.Drawing.Font('Consolas',9); $box.ReadOnly=$true; $box.WordWrap=$false; $box.DetectUrls=$false; $box.BorderStyle='FixedSingle'; $f.Controls.Add($box)
    $auto=New-Object System.Windows.Forms.CheckBox; $auto.Text='Автопрокрутка'; $auto.Checked=$true; $auto.SetBounds(14,678,145,35); $f.Controls.Add($auto)
    $copy=Ui-Button 'Копировать лог' 165 678 145; $f.Controls.Add($copy)
    $logs=Ui-Button 'Папка логов' 320 678 130; $f.Controls.Add($logs)
    $folder=Ui-Button 'Папка игры' 460 678 125; $f.Controls.Add($folder)
    $stop=Ui-Button 'Остановить' 886 678 160; $f.Controls.Add($stop)
    $script:Ui=@{Form=$f;Art=$art;PathLabel=$sub;Stage=$stage;Overall=$overall;Operation=$op;Current=$current;Detail=$detail;Steps=$steps;Log=$box;AutoScroll=$auto;MusicButton=$musicButton;Clock=$clock;Stop=$stop;ArtCredit=$artCredit;Volume=$volume}
    try { $script:Music=New-Object System.Windows.Media.MediaPlayer; $script:Music.Volume=0.28 } catch { $musicButton.Enabled=$false; $volume.Enabled=$false; $box.AppendText("[AUDIO] Медиаплеер Windows недоступен. Установка продолжится без музыки.`r`n") }
    $volume.Add_ValueChanged({ if ($script:Music) { $script:Music.Volume=($script:Ui.Volume.Value / 100.0) } })
    if ($script:Music) {
    $script:Music.add_MediaEnded({ if ($script:MusicOn) { $script:Music.Position=[TimeSpan]::Zero; $script:Music.Play() } })
    $script:Music.add_MediaFailed({ $script:MusicOn=$false; $script:Ui.MusicButton.Text='Музыка: ВЫКЛ'; $script:Ui.Log.AppendText("[AUDIO] Не удалось воспроизвести встроенную музыку. Установка может продолжаться без неё.`r`n") })
    }
    $musicButton.Add_Click({ if ($script:MusicOn) { $script:Music.Pause(); $script:MusicOn=$false; $script:Ui.MusicButton.Text='Музыка: ВЫКЛ' } elseif ($script:MusicPath) { Ui-PlayMusic } })
    $copy.Add_Click({ try { [Windows.Forms.Clipboard]::SetText($script:Ui.Log.Text) } catch {} })
    $logs.Add_Click({ if (Test-Path (Join-Path $Work 'Logs')) { Start-Process explorer.exe -ArgumentList ('"'+(Join-Path $Work 'Logs')+'"') } })
    $folder.Add_Click({ if (Test-Path $Root) { Start-Process explorer.exe -ArgumentList ('"'+$Root+'"') } })
    $stop.Add_Click({ if ($script:UiFinished) { $script:Ui.Form.Close() } else { $script:StopRequested=$true; $script:Ui.Stop.Text='Остановка ожидает'; $script:Ui.Stop.Enabled=$false; $script:Ui.Log.AppendText("[STOP] Остановка перед следующей безопасной операцией; активный процесс не прерывается.`r`n") } })
    $f.Add_FormClosing({ param($sender,$e) if (-not $script:UiFinished) { $e.Cancel=$true; $script:StopRequested=$true; $script:Ui.Stop.Text='Остановка ожидает'; $script:Ui.Stop.Enabled=$false } })
    $script:UiTimer=New-Object System.Windows.Forms.Timer; $script:UiTimer.Interval=500
    $script:UiTimer.Add_Tick({ $script:Ui.Clock.Text=('Время: {0:hh\:mm\:ss}' -f ((Get-Date)-$script:StartTime)); Watch-Game; if ($script:ArtTask -and $script:ArtTask.IsCompleted) { $t=$script:ArtTask; $script:ArtTask=$null; try { $t.GetAwaiter().GetResult(); Ui-SetArt $script:ArtCache } catch { $script:Ui.Log.AppendText("[ART] Загрузка оформления недоступна.`r`n") } finally { if ($script:UiImageClient) { $script:UiImageClient.Dispose(); $script:UiImageClient=$null } } } })
    $f.Show(); $script:UiTimer.Start(); Ui-Pump
    $script:ArtTask=$null
    if (-not $DeferArt) { Ui-LoadArt }
    if ($MusicFile) { if (Test-Path -LiteralPath $MusicFile -PathType Leaf) { $script:MusicPath=(Get-Item -LiteralPath $MusicFile).FullName; Write-Host "Музыка готова (по умолчанию выключена): $script:MusicPath" } else { Write-Warning "Музыка не найдена: $MusicFile" } }
    elseif ($env:LOGSEER_GAMMA_EMBEDDED_MUSIC -and (Test-Path -LiteralPath $env:LOGSEER_GAMMA_EMBEDDED_MUSIC -PathType Leaf)) {
        $script:MusicPath=$env:LOGSEER_GAMMA_EMBEDDED_MUSIC
        Write-Host '[AUDIO] Встроенная музыка выключена. Нажмите «Музыка: ВЫКЛ» для включения; громкость 28%.'
    }
    elseif (Test-Path -LiteralPath (Join-Path $PortableHome 'menu.mp3')) { $script:MusicPath=Join-Path $PortableHome 'menu.mp3' }
    if (-not $script:MusicPath) { $musicButton.Enabled=$false; $volume.Enabled=$false }
}
function Ui-LoadArt {
    $script:ArtCache=Join-Path $Work 'gamma-official-banner.png'
    if ($ArtPath) { try { Ui-SetArt $ArtPath; $script:Ui.ArtCredit.Text='Локальный арт пользователя' } catch { Write-Warning $_.Exception.Message } }
    elseif (Test-Path -LiteralPath $script:ArtCache) { try { Ui-SetArt $script:ArtCache } catch { Write-Warning $_.Exception.Message } }
    elseif (-not $NoOnlineArt) { try { $url='https://github.com/user-attachments/assets/84c1bc08-f957-4372-bc98-3bef29f666d1'; $script:UiImageClient=New-Object System.Net.WebClient; $script:UiImageClient.Headers['User-Agent']=$BrowserAgent; $script:ArtTask=$script:UiImageClient.DownloadFileTaskAsync([uri]$url,$script:ArtCache) } catch { Write-Warning $_.Exception.Message } }
}
function New-UiPrompt([string]$Title,[string]$Message,[object[]]$Actions,[switch]$TextInput,[string]$InitialText='', [string]$DefaultValue='') {
    $d=New-Object Windows.Forms.Form
    $d.Text='LOGSEER / '+$Title; $d.StartPosition='CenterParent'; $d.FormBorderStyle='FixedDialog'; $d.MaximizeBox=$false; $d.MinimizeBox=$false
    $d.BackColor=Ui-Color '#232c23'; $d.ForeColor=Ui-Color '#e6e5d7'; $d.Font=$script:Ui.Form.Font; $d.KeyPreview=$true
    $descriptions=@($Actions | ForEach-Object { $_.Text+' — '+$_.Description })
    $body=$Message+"`r`n`r`n"+($descriptions -join "`r`n")
    $measured=[Windows.Forms.TextRenderer]::MeasureText($body,$d.Font,(New-Object Drawing.Size(660,0)),[Windows.Forms.TextFormatFlags]::WordBreak)
    $textHeight=[Math]::Max(100,$measured.Height+12)
    $panelHeight=[Math]::Min($textHeight,[Math]::Max(160,[Windows.Forms.Screen]::PrimaryScreen.WorkingArea.Height-220))
    $content=New-Object Windows.Forms.Panel; $content.SetBounds(18,18,684,$panelHeight); $content.AutoScroll=$true; $d.Controls.Add($content)
    $label=Ui-Label $body 0 0 660 $textHeight; $content.Controls.Add($label)
    $y=18+$panelHeight+14
    $inputBox=$null
    if ($TextInput) {
        $inputBox=New-Object Windows.Forms.TextBox; $inputBox.Text=$InitialText; $inputBox.BackColor=Ui-Color '#101510'; $inputBox.ForeColor=Ui-Color '#e6e5d7'; $inputBox.SetBounds(18,$y,684,28); $d.Controls.Add($inputBox); $y+=40
    }
    $errorLabel=Ui-Label '' 18 $y 684 38; $errorLabel.ForeColor=Ui-Color '#ff8375'; $d.Controls.Add($errorLabel)
    $y+=42
    $d.Tag=@{Result=$null;Input=$inputBox;Error=$errorLabel;ValidateRoot=$false}
    $buttons=@(); $width=[int][Math]::Floor((684-10*($Actions.Count-1))/$Actions.Count)
    for($i=0;$i -lt $Actions.Count;$i++) {
        $action=$Actions[$i]; $button=Ui-Button $action.Text (18+($width+10)*$i) $y $width 36; $button.Tag=$action.Value
        $button.Add_Click({
            param($sender,$eventArgs)
            $form=$sender.FindForm(); $value=[string]$sender.Tag
            if ($form.Tag.ValidateRoot -and $value -eq 'START') {
                try { $value=Resolve-InstallRoot $form.Tag.Input.Text } catch { $form.Tag.Error.Text=$_.Exception.Message; return }
            } elseif ($value -eq 'TEXT') { $value=$form.Tag.Input.Text }
            $form.Tag.Result=$value; $form.DialogResult='OK'
        })
        $d.Controls.Add($button); $buttons+=$button
        if ($action.Value -eq $DefaultValue) { $d.AcceptButton=$button }
        if ($action.Value -eq 'STOP' -or $action.Value -eq 'EXIT') { $d.CancelButton=$button }
    }
    $d.Add_KeyDown({param($sender,$e) if($e.KeyCode -eq 'Escape'){$sender.Close();$e.Handled=$true}})
    $d.ClientSize=New-Object Drawing.Size(720,($y+54))
    if($inputBox){$d.ActiveControl=$inputBox}
    return @{Form=$d;Input=$inputBox;Message=$label;Buttons=$buttons;AllowExit=$false}
}
function Show-UiPrompt($Prompt) {
    try {
        $result=$Prompt.Form.ShowDialog($script:Ui.Form)
        $value=$Prompt.Form.Tag.Result
        if ($result -ne 'OK' -or $value -eq 'STOP') {
            if ($Prompt.AllowExit) { return 'EXIT' }
            $script:StopRequested=$true; throw 'STOP_BY_USER'
        }
        return [string]$value
    } finally { $Prompt.Form.Dispose() }
}
function Resolve-InstallRoot([string]$Path) {
    $expanded=[Environment]::ExpandEnvironmentVariables($Path.Trim().Trim('"'))
    if ($expanded -notmatch '^[A-Za-z]:[\\/]') { throw 'Укажите абсолютный путь на локальном диске, например D:\STALKER.' }
    if ($expanded.IndexOfAny([IO.Path]::GetInvalidPathChars()) -ge 0 -or $expanded -match '[*?]' -or $expanded.Substring(2).Contains(':')) { throw 'В пути есть недопустимые символы.' }
    $full=[IO.Path]::GetFullPath($expanded)
    $driveRoot=[IO.Path]::GetPathRoot($full)
    if (-not (Test-Path -LiteralPath $driveRoot -PathType Container)) { throw "Диск $driveRoot недоступен. Выберите другой диск." }
    if ($full.TrimEnd('\') -eq $driveRoot.TrimEnd('\')) { throw 'Выберите отдельную папку, например D:\STALKER, а не корень диска.' }
    if (Test-Path -LiteralPath $full -PathType Leaf) { throw 'Этот путь указывает на файл. Выберите папку.' }
    return $full.TrimEnd('\')
}
function Set-InstallRoot([string]$Path) {
    $script:Root=Resolve-InstallRoot $Path
    $script:Anomaly=[IO.Path]::Combine($script:Root,'Anomaly'); $script:Gamma=[IO.Path]::Combine($script:Root,'GAMMA')
    $script:Downloads=[IO.Path]::Combine($script:Root,'Downloads'); $script:Work=[IO.Path]::Combine($script:Root,'Installer'); $script:State=[IO.Path]::Combine($script:Work,'state')
    if($script:Ui){$script:Ui.PathLabel.Text="LOGSEER  //  НЕОФИЦИАЛЬНЫЙ УСТАНОВЩИК  //  $script:Root"}
}
function Get-InstallFreeSpace {
    $drive=New-Object IO.DriveInfo ([IO.Path]::GetPathRoot($Root))
    return $drive.AvailableFreeSpace
}
function New-InstallRootPrompt {
    $actions=@(
        @{Value='START';Text='Начать установку';Description='подтвердить папку ниже, создать в ней рабочие каталоги и перейти к проверке зависимостей.'},
        @{Value='EXIT';Text='Выход';Description='закрыть установщик без создания установочных папок и запуска установки.'}
    )
    $prompt=New-UiPrompt 'Папка установки' "Выберите общую папку для установки. Внутри будут созданы Anomaly, GAMMA, Downloads и Installer. При повторном запуске выберите ту же папку для продолжения.`r`n`r`nПеред началом закройте другие установщики, 7-Zip, игру, GAMMA Launcher и MO2.`r`nВведите путь или нажмите «Обзор…»." $actions -TextInput -InitialText $Root
    $prompt.AllowExit=$true; $prompt.Form.Tag.ValidateRoot=$true; $prompt.Input.Width=565
    $browse=Ui-Button 'Обзор…' 592 $prompt.Input.Top 110 28
    $browse.Add_Click({
        param($sender,$eventArgs)
        $form=$sender.FindForm(); $picker=New-Object Windows.Forms.FolderBrowserDialog
        $picker.Description='Выберите общую папку для Anomaly, GAMMA, загрузок и состояния установки.'; $picker.ShowNewFolderButton=$false
        if(Test-Path -LiteralPath $form.Tag.Input.Text -PathType Container){$picker.SelectedPath=$form.Tag.Input.Text}
        try { if($picker.ShowDialog($form) -eq 'OK'){$form.Tag.Input.Text=$picker.SelectedPath;$form.Tag.Error.Text=''} } finally {$picker.Dispose()}
    })
    $prompt.Form.Controls.Add($browse)
    return $prompt
}
function New-YesNoPrompt([string]$Question,[bool]$Default,[string]$YesAction,[string]$NoAction) {
    $actions=@(@{Value='Y';Text='Да';Description=$YesAction},@{Value='N';Text='Нет';Description=$NoAction})
    $value=if($Default){'Y'}else{'N'}
    return (New-UiPrompt 'Подтверждение' ($Question+"`r`nЗакрыть окно или нажать Esc — остановить мастер.") $actions -DefaultValue $value)
}
function New-ContinuePrompt([string]$Message) {
    $actions=@(
        @{Value='OK';Text='Готово, продолжить';Description='подтвердить выполнение описанного действия и перейти к следующей проверке. Это ваше подтверждение, а не автоматическая проверка результата.'},
        @{Value='STOP';Text='Остановить';Description='завершить мастер; ранее законченные этапы сохранятся для следующего запуска в той же папке.'}
    )
    return (New-UiPrompt 'Ручное действие' $Message $actions)
}
function New-FileChoicePrompt([string]$Title) {
    $actions=@(
        @{Value='2';Text='Выбрать файл…';Description='открыть Проводник и указать уже скачанный файл; путь также можно вставить в окне выбора.'},
        @{Value='3';Text='Найти файл';Description='поискать в папке установки, рядом с EXE и в загрузках; найденный файл потребует подтверждения.'},
        @{Value='4';Text='Нет файла';Description='перейти к выбору способа загрузки; скачивание начнётся только после отдельного согласия.'},
        @{Value='STOP';Text='Остановить';Description='завершить мастер с сохранением ранее законченных этапов.'}
    )
    return (New-UiPrompt 'Источник файла' $Title $actions)
}
function Read-Host([string]$Prompt) {
    if (-not $script:Ui) { return (Microsoft.PowerShell.Utility\Read-Host $Prompt) }
    if ($script:StopRequested) { throw 'Установка остановлена пользователем.' }
    if($Prompt -like 'Есть ли у тебя*'){return (Show-UiPrompt (New-FileChoicePrompt $Prompt))}
    $actions=@(@{Value='TEXT';Text='Применить';Description='использовать введённый путь.'},@{Value='STOP';Text='Остановить';Description='завершить мастер, сохранив ранее законченные этапы.'})
    return (Show-UiPrompt (New-UiPrompt 'Введите путь' $Prompt $actions -TextInput))
}
function Write-Progress {
    param([int]$Id,[int]$ParentId,[string]$Activity,[string]$Status,[int]$PercentComplete=-1,[switch]$Completed)
    Microsoft.PowerShell.Utility\Write-Progress @PSBoundParameters
    if (-not $script:Ui) { return }
    if ($Id -eq 1) { if (-not $Completed) { $script:Ui.Overall.Value=[Math]::Max(0,$PercentComplete); $script:Ui.Stage.Text="$($script:StageName) | $PercentComplete% | $Status"; if ($script:Stage -ge 1 -and $script:Stage -le 6) { $script:Ui.Steps.SelectedIndex=$script:Stage-1 } } }
    if ($Id -eq 2) { if ($Completed) { $script:Ui.Current.Style='Continuous'; $script:Ui.Current.Value=0 } else { $script:Ui.Operation.Text=$Activity; $script:Ui.Detail.Text=$Status; if ($PercentComplete -lt 0) { $script:Ui.Current.Style='Marquee' } else { $script:Ui.Current.Style='Continuous'; $script:Ui.Current.Value=[Math]::Min(100,$PercentComplete) } } }
    Ui-Pump
}
function Finish-UI([bool]$Success) {
    if (-not $script:Ui) { return }
    $script:UiFinished=$true; $script:Ui.Stop.Enabled=$true; $script:Ui.Stop.Text='Закрыть'; $script:Ui.Stage.Text=if ($Success) {'Установка завершена по подтверждённым этапам'} else {'Установка остановлена / ошибка — см. журнал'}
    $script:Ui.Current.Style='Continuous'; if ($Success) { $script:Ui.Current.Value=100 }
    while (-not $script:Ui.Form.IsDisposed) { Ui-Pump; Start-Sleep -Milliseconds 80 }
    if ($script:UiTimer) { $script:UiTimer.Stop(); $script:UiTimer.Dispose() }; if ($script:Music) { $script:Music.Close() }; if ($script:UiImageClient) { try { $script:UiImageClient.CancelAsync() } catch {}; $script:UiImageClient.Dispose() }
}

function Log([string]$Message, [ConsoleColor]$Color = 'Gray') {
    Write-Host ('[{0:HH:mm:ss}] {1}' -f (Get-Date), $Message) -ForegroundColor $Color
}
function Say([string]$Message) { Log ">>> $Message" Cyan }
function Begin-Stage([int]$Number, [string]$Name) {
    if ($script:StopRequested) { throw 'Установка остановлена пользователем перед следующим этапом.' }
    Write-Progress -Id 2 -ParentId 1 -Activity 'Текущая операция' -Completed
    $script:Stage = $Number
    $script:StageName = $Name
    $overall = [int][Math]::Floor(100 * ($Number - 1) / $script:StageCount)
    Say "ЭТАП $Number/$script:StageCount | Общий прогресс: $overall% | $Name"
    Write-Progress -Id 1 -Activity 'STALKER GAMMA + xrRazom: этапы' -Status "$Number/$script:StageCount - $Name (завершено $($Number-1) из $script:StageCount)" -PercentComplete $overall
}
function Finish-Stage {
    Write-Progress -Id 2 -ParentId 1 -Activity 'Текущая операция' -Completed
    $overall = [int][Math]::Floor(100 * $script:Stage / $script:StageCount)
    Log "Этап $script:Stage/$script:StageCount завершён. Общий прогресс: $overall% (по этапам)." Green
    Write-Progress -Id 1 -Activity 'STALKER GAMMA + xrRazom: этапы' -Status "Завершено $script:Stage из $script:StageCount" -PercentComplete $overall
}
function Show-Operation([int]$Percent = -1, [string]$Detail = '') {
    $elapsed = (Get-Date) - $script:OperationStarted
    $status = 'Время: {0:hh\:mm\:ss}' -f $elapsed
    if ($Percent -ge 0) { $status += " | $Percent%" } else { $status += ' | точный процент недоступен' }
    if ($Detail) { $status += " | $Detail" }
    Write-Progress -Id 2 -ParentId 1 -Activity $script:Operation -Status $status -PercentComplete $Percent
}
function Begin-Operation([string]$Name) {
    if ($script:StopRequested) { throw 'Установка остановлена пользователем перед следующей операцией.' }
    $script:Operation = $Name
    $script:OperationStarted = Get-Date
    $script:LastPercent = -1
    $script:LastLoggedPercent = -10
    Log "Операция: $Name" Cyan
    Show-Operation
}
function Done([string]$Name) {
    $marker = Join-Path $State $Name
    New-Item -ItemType File -Path $marker -Force | Out-Null
    Log "Сохранён маркер завершения: $marker" Green
}
function IsDone([string]$Name) {
    $marker = Join-Path $State $Name
    $exists = Test-Path -LiteralPath $marker -PathType Leaf
    if ($exists) { Log "Пропуск уже выполненного действия: $marker" Green }
    else { Log "Маркер отсутствует: $marker" DarkGray }
    return $exists
}
# Windows CreateProcess argument quoting (including paths with spaces and trailing backslashes).
function Quote-NativeArgument([string]$Value) {
    if ($Value.Length -gt 0 -and $Value -notmatch '[\s"]') { return $Value }
    $escaped = [regex]::Replace($Value, '(\\*)"', '$1$1\"')
    $escaped = [regex]::Replace($escaped, '(\\+)$', '$1$1')
    return ('"' + $escaped + '"')
}
function Report-NativeLine([string]$Line, [string]$Mode, [string]$Channel) {
    $line = $Line.Trim()
    if (-not $line) { return }
    $match = [regex]::Match($line, '^\s*[#\s]*(\d{1,3})(?:[.,]\d+)?%')
    if ($Mode -in @('Download','Extract') -and $match.Success) {
        $percent = [Math]::Min(100,[int]$match.Groups[1].Value)
        $script:LastPercent = $percent
        if ($percent -ge ($script:LastLoggedPercent + 5) -or ($percent -eq 100 -and $script:LastLoggedPercent -ne 100)) {
            Log "${script:Operation}: $percent%" DarkCyan
            $script:LastLoggedPercent = $percent
        }
        # 7-Zip sometimes appends the current file to a progress line.
        if ($Mode -eq 'Extract' -and $line.Length -gt $match.Length) {
            $detail = $line.Substring($match.Length).Trim()
            if ($detail) { Log "7-Zip: $detail" DarkGray }
        }
        return
    }
    Log "[$Channel] $line"
}
function Invoke-NativeProgress([string]$Exe,[string[]]$Arguments,[string]$Mode = 'Other',[string]$MonitorFile = '') {
    $resolved = (Get-Command $Exe -ErrorAction Stop).Source
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $resolved
    $psi.Arguments = (($Arguments | ForEach-Object { Quote-NativeArgument $_ }) -join ' ')
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    Log "Команда: $resolved $($psi.Arguments)" DarkGray
    $proc = New-Object System.Diagnostics.Process
    $proc.StartInfo = $psi
    $outBuf = New-Object 'char[]' 4096
    $errBuf = New-Object 'char[]' 4096
    $outTail = ''; $errTail = ''
    try {
        [void]$proc.Start()
        Log "PID: $($proc.Id)" DarkGray
        $outTask = $proc.StandardOutput.ReadAsync($outBuf,0,$outBuf.Length)
        $errTask = $proc.StandardError.ReadAsync($errBuf,0,$errBuf.Length)
        $lastRefresh = [datetime]::MinValue
        $lastSample = Get-Date
        $lastBytes = 0L
        $transferDetail = ''
        while ($null -ne $outTask -or $null -ne $errTask -or -not $proc.HasExited) {
            if ($null -ne $outTask -and $outTask.IsCompleted) {
                $n = $outTask.GetAwaiter().GetResult()
                if ($n -eq 0) { $outTask = $null }
                else {
                    $outTail += [string]::new($outBuf,0,$n)
                    $parts = [regex]::Split($outTail, '[\r\n\x08]+')
                    for ($i=0; $i -lt $parts.Length-1; $i++) { Report-NativeLine $parts[$i] $Mode 'stdout' }
                    $outTail = $parts[-1]
                    $outTask = $proc.StandardOutput.ReadAsync($outBuf,0,$outBuf.Length)
                }
            }
            if ($null -ne $errTask -and $errTask.IsCompleted) {
                $n = $errTask.GetAwaiter().GetResult()
                if ($n -eq 0) { $errTask = $null }
                else {
                    $errTail += [string]::new($errBuf,0,$n)
                    $parts = [regex]::Split($errTail, '[\r\n\x08]+')
                    for ($i=0; $i -lt $parts.Length-1; $i++) { Report-NativeLine $parts[$i] $Mode 'stderr' }
                    $errTail = $parts[-1]
                    $errTask = $proc.StandardError.ReadAsync($errBuf,0,$errBuf.Length)
                }
            }
            if (((Get-Date) - $lastRefresh).TotalMilliseconds -ge 500) {
                # Partial line may hold the latest percentage before a CR/backspace arrives.
                foreach ($tail in @($outTail,$errTail)) {
                    if ($Mode -in @('Download','Extract') -and $tail -match '^\s*[#\s]*(\d{1,3})(?:[.,]\d+)?%') {
                        $script:LastPercent = [Math]::Min(100,[int]$Matches[1])
                    }
                }
                if ($MonitorFile -and ((Get-Date) - $lastSample).TotalSeconds -ge 5) {
                    $sampleTime = Get-Date
                    $item = Get-Item -LiteralPath $MonitorFile -ErrorAction SilentlyContinue
                    if ($item) {
                        $bytes = [long]$item.Length
                        $rate = [Math]::Max(0, ($bytes - $lastBytes) / ($sampleTime - $lastSample).TotalSeconds)
                        $transferDetail = ('{0:N1} MiB | ~{1:N2} MiB/s' -f ($bytes / 1MB), ($rate / 1MB))
                        Log "Загрузка: $transferDetail | $MonitorFile" DarkCyan
                        $lastBytes = $bytes
                    }
                    $lastSample = $sampleTime
                }
                Show-Operation $script:LastPercent $transferDetail
                $lastRefresh = Get-Date
            }
            # Keep draining immediately if output is ready; otherwise avoid busy looping.
            if (($null -eq $outTask -or -not $outTask.IsCompleted) -and ($null -eq $errTask -or -not $errTask.IsCompleted)) { Start-Sleep -Milliseconds 80 }
        }
        Report-NativeLine $outTail $Mode 'stdout'
        Report-NativeLine $errTail $Mode 'stderr'
        $proc.WaitForExit()
        $code = $proc.ExitCode
        Log "Код завершения процесса: $code"
        return $code
    } finally { $proc.Dispose() }
}
function File-Details([string]$Path) {
    $item = Get-Item -LiteralPath $Path -ErrorAction Stop
    Log ('Файл: {0} | размер: {1:N2} GiB ({2:N0} байт) | изменён: {3}' -f $item.FullName, ($item.Length / 1GB), $item.Length, $item.LastWriteTime)
}
function Continue-Step([string]$Message) {
    Log $Message Yellow
    Begin-Operation 'Ожидание ручного действия'
    Log 'Ожидание ручного действия. Процент этой операции недоступен.' Yellow
    if ($script:Ui) { $null=Show-UiPrompt (New-ContinuePrompt $Message); return }
    if ((Read-Host "$Message`r`nПосле выполнения введи OK (или любое другое значение для остановки)") -ne 'OK') { throw 'Установка остановлена. Повтори запуск этого же файла для продолжения.' }
}
function Pick-File([string]$Title, [string]$Filter) {
    Add-Type -AssemblyName System.Windows.Forms
    $dialog = New-Object System.Windows.Forms.OpenFileDialog
    $dialog.Title = $Title; $dialog.Filter = $Filter; $dialog.CheckFileExists = $true
    $dialog.InitialDirectory = $Downloads
    Begin-Operation 'Ручной выбор архива'
    Log "Открываю окно выбора: $Title | начальная папка: $Downloads" Yellow
    try {
        if ($dialog.ShowDialog($script:Ui.Form) -ne [System.Windows.Forms.DialogResult]::OK) { throw 'Файл не выбран.' }
        Log "Вручную выбран файл: $($dialog.FileName)" Green
        return $dialog.FileName
    } finally { $dialog.Dispose() }
}
function Find-Archive([string[]]$Patterns) {
    Begin-Operation 'Поиск локального архива'
    $knownDownloads = $null
    try {
        $reg = Get-ItemProperty -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders' -ErrorAction Stop
        $value = $reg.'{374DE290-123F-4565-9164-39C4925E467B}'
        if ($value) { $knownDownloads = [Environment]::ExpandEnvironmentVariables([string]$value) }
    } catch { Log "Не удалось прочитать расположение системной папки Downloads: $($_.Exception.Message)" DarkGray }
    $volumeRoot=[IO.Path]::GetPathRoot($Root)
    $dirs = @($Downloads, $PortableHome, $PSScriptRoot, (Get-Location).Path, $Root, ([IO.Path]::Combine($volumeRoot,'Downloads')), $volumeRoot, $knownDownloads, (Join-Path $env:USERPROFILE 'Downloads')) | Where-Object { $_ } | Select-Object -Unique
    Log "Маски поиска: $($Patterns -join ', ')"
    Log 'Поиск без рекурсии; приоритет каталогов сверху вниз, внутри каталога - самый свежий файл.'
    foreach ($dir in $dirs) { Log "  Каталог поиска: $dir" DarkGray }
    $checked = 0
    foreach ($dir in $dirs) {
        $checked++
        Show-Operation ([int][Math]::Floor(100*$checked/@($dirs).Count)) "Каталог $checked/$(@($dirs).Count): $dir"
        if (-not (Test-Path -LiteralPath $dir -PathType Container)) { Log "Каталог отсутствует: $dir" DarkGray; continue }
        Log "Сканирую: $dir"
        try {
            $files = @(Get-ChildItem -LiteralPath $dir -File -ErrorAction Stop | Where-Object {
                $name = $_.Name
                @($Patterns | Where-Object { $name -like $_ }).Count -gt 0
            } | Sort-Object LastWriteTime -Descending)
        } catch { Log "Ошибка чтения $dir : $($_.Exception.Message)" Yellow; continue }
        if ($files.Count -eq 0) { Log 'Совпадений нет.' DarkGray; continue }
        foreach ($f in $files) { File-Details $f.FullName }
        if ($files.Count -gt 1) { Log 'Несколько совпадений; предлагаю самое свежее в этом каталоге. Можно отказаться и указать другой файл.' Yellow }
        Log "Выбран архив: $($files[0].FullName)" Green
        Show-Operation 100 'Архив найден'
        return $files[0].FullName
    }
    Log 'Автоматический поиск завершён: архив не найден.' Yellow
    return $null
}
function Resolve-Archive([string]$Path) {
    $item = Get-Item -LiteralPath $Path -ErrorAction Stop
    if ($item.PSIsContainer) { throw "Ожидался файл архива, получен каталог: $Path" }
    File-Details $item.FullName
    return $item.FullName
}
function Fetch([string]$Url, [string]$Target, [string]$Referer = '') {
    Begin-Operation "Загрузка $(Split-Path $Target -Leaf)"
    $partial = "$Target.partial"
    Log "Источник: $Url"
    if ($Referer) { Log "Referer: $Referer" }
    Log "Временный файл: $partial"
    Log "Конечный файл: $Target"
    $argsCurl = @('--fail','--location','--retry','2','--connect-timeout','30','--proto','=https','--proto-redir','=https','--user-agent',$BrowserAgent,'--progress-bar','--output',$partial,'--write-out','\nHTTP %{http_code}; effective URL: %{url_effective}; bytes: %{size_download}; speed: %{speed_download} B/s\n')
    if ($Referer) { $argsCurl += @('--referer',$Referer) }
    $argsCurl += @('--',$Url)
    if (Test-Path -LiteralPath $partial) { Log 'Остаток прежней загрузки будет перезаписан; докачка не выполняется.' Yellow }
    $code = Invoke-NativeProgress 'curl.exe' $argsCurl 'Download' $partial
    if ($code -ne 0) { throw "Ошибка загрузки: $Url (curl $code)" }
    Move-Item -LiteralPath $partial -Destination $Target -Force
    File-Details $Target
    Show-Operation 100 'Загрузка завершена'
}
function Download-MediaFire([string]$Page,[string]$Target) {
    # Resolve only links from the official MediaFire file page, never ads.
    Begin-Operation 'Получение ссылки MediaFire'
    Log "Запрашиваю страницу через Invoke-WebRequest: $Page"
    $html = (Invoke-WebRequest -Uri $Page -UseBasicParsing -UserAgent $BrowserAgent -TimeoutSec 60).Content
    $match = [regex]::Match($html, 'https://download[0-9]+\.mediafire\.com/[^"''\s<>]+', 'IgnoreCase')
    if (-not $match.Success) { throw 'MediaFire не предоставил прямую ссылку.' }
    $url = [System.Net.WebUtility]::HtmlDecode($match.Value)
    if (-not ([uri]$url).AbsolutePath.EndsWith('.7z',[StringComparison]::OrdinalIgnoreCase)) { throw 'MediaFire вернул неожиданный тип файла.' }
    Log "Найдена прямая ссылка: $url" Green
    Fetch $url $Target $Page
}
function Download-ModDB([string]$Target) {
    Begin-Operation 'Получение зеркала ModDB'
    Log "Запрашиваю страницу: $CoopStart"
    $html = (Invoke-WebRequest -Uri $CoopStart -UseBasicParsing -UserAgent $BrowserAgent -TimeoutSec 60).Content
    $match = [regex]::Match($html, '(?:https://www\.moddb\.com)?/downloads/mirror/314090/[0-9]+/[a-fA-F0-9]+')
    if (-not $match.Success) { throw 'ModDB не предоставил ссылку на зеркало.' }
    $url = $match.Value
    if ($url.StartsWith('/')) { $url = 'https://www.moddb.com' + $url }
    Log "Найдена ссылка зеркала: $url" Green
    Fetch $url $Target $CoopStart
}
# Every file acquisition goes through a human decision, unless explicitly supplied by parameter.
function Ask-YesNo([string]$Question, [bool]$Default = $false, [string]$YesAction='выполнить действие, описанное в вопросе.', [string]$NoAction='отказаться от этого действия.') {
    if ($script:Ui) {
        if ($script:StopRequested) { throw 'STOP_BY_USER' }
        $answer=Show-UiPrompt (New-YesNoPrompt $Question $Default $YesAction $NoAction)
        Log "Ответ: $answer" DarkGray
        return ($answer -eq 'Y')
    }
    $hint = if ($Default) { 'Y/n' } else { 'y/N' }
    while ($true) {
        $answer = (Read-Host "$Question [$hint]").Trim().ToLowerInvariant()
        if (-not $answer) { Log "Ответ по умолчанию: $Default" DarkGray; return $Default }
        if ($answer -in @('y','yes','д','да')) { Log 'Ответ: да' DarkGray; return $true }
        if ($answer -in @('n','no','н','нет')) { Log 'Ответ: нет' DarkGray; return $false }
        Log 'Введи Y/Д или N/Н.' Yellow
    }
}
function Select-LocalFile([string]$Title,[string]$Provided,[string[]]$Patterns,[string]$Filter,[string[]]$Extensions) {
    Begin-Operation "Выбор источника: $Title"
    if ($Provided) {
        Log "Явно заданный параметр: $Provided"
        $file = Resolve-Archive $Provided
        if ([IO.Path]::GetExtension($file) -notin $Extensions) { throw "Неподходящий тип файла: $file" }
        return $file
    }
    Log "Компонент: $Title | допустимые типы: $($Extensions -join ', ')" Cyan
    while ($true) {
        Write-Host '  1 - Уже скачано: ввести полный путь к файлу (можно UNC или другой диск)'
        Write-Host '  2 - Уже скачано: выбрать файл через Проводник'
        Write-Host '  3 - Поиск в стандартных папках, с подтверждением результата (Enter)'
        Write-Host '  4 - Локального файла нет: перейти к выбору способа загрузки'
        Write-Host '  0 - Остановить установку'
        $choice = (Read-Host "Есть ли у тебя $Title").Trim()
        if (-not $choice) { $choice = '3' }
        $candidate = $null
        try {
            switch ($choice) {
                '1' {
                    $inputPath = (Read-Host 'Полный путь к файлу').Trim().Trim('"')
                    if ($inputPath) { $candidate = Resolve-Archive ([Environment]::ExpandEnvironmentVariables($inputPath)) }
                }
                '2' { $candidate = Pick-File "Выбери $Title" $Filter }
                '3' { $candidate = Find-Archive $Patterns }
                '4' { Log "Пользователь не выбрал локальный файл: $Title" Yellow; return $null }
                '0' { throw 'STOP_BY_USER' }
                default { Log 'Выбери 0, 1, 2, 3 или 4.' Yellow }
            }
            if ($candidate) {
                if ([IO.Path]::GetExtension($candidate) -notin $Extensions) { throw "Неподходящий тип файла: $candidate" }
                File-Details $candidate
                if (Ask-YesNo "Использовать именно этот файл без скачивания: $candidate" $true -YesAction 'использовать указанный локальный файл без скачивания.' -NoAction 'вернуться к выбору файла.') { return $candidate }
            }
        } catch {
            if ($script:StopRequested -or $_.Exception.Message -eq 'STOP_BY_USER') { throw 'Установка остановлена пользователем.' }
            Log "Файл не выбран или недоступен: $($_.Exception.Message)" Yellow
        }
    }
}
function Get-RemoteArchive([string]$Provided,[string[]]$Pattern,[string]$Name,[string]$Page,[string]$Kind,[string]$Title) {
    $extensions = if ($Name.EndsWith('.zip')) { @('.zip') } else { @('.7z') }
    $found = Select-LocalFile $Title $Provided $Pattern 'Archives (*.7z;*.zip)|*.7z;*.zip' $extensions
    if ($found) { Log 'Использую локальный архив, скачивание не требуется.' Green; return $found }
    $target = Join-Path $Downloads $Name
    Log "Источник загрузки: $Page | назначение: $target"
    if (Ask-YesNo "Попробовать автоматическую загрузку $Name" $false -YesAction 'начать автоматическую загрузку указанного архива.' -NoAction 'перейти к ручному получению архива с официального источника.') {
        try {
            if (Test-Path -LiteralPath $target) {
                if (-not (Ask-YesNo "Файл $target уже существует. Разрешить заменить его новой загрузкой" $false -YesAction 'заменить существующий файл новой загрузкой.' -NoAction 'отказаться от замены и перейти к ручному получению архива.')) { throw 'Замена существующего файла отменена.' }
            }
            if ($Kind -eq 'MediaFire') { Download-MediaFire $Page $target } else { Download-ModDB $target }
            return $target
        } catch { Log "Автоматическая загрузка недоступна: $($_.Exception.Message)" Yellow }
    }
    if (Ask-YesNo "Открыть официальную страницу в браузере: $Page" $true -YesAction 'открыть указанный официальный источник в браузере.' -NoAction 'не открывать браузер; далее потребуется выбрать архив вручную.') { Start-Process $Page }
    if ($Name -eq 'GAMMA_RC3.7z') { Log "Официальное альтернативное зеркало: $GammaMirror" }
    Continue-Step "Скачай $Name в удобную папку, затем укажи файл. Повторно скачивать не требуется."
    $found = Select-LocalFile $Title '' $Pattern 'Archives (*.7z;*.zip)|*.7z;*.zip' $extensions
    if (-not $found) { throw "Не выбран обязательный архив: $Title" }
    return $found
}
function Get-LocalOrDownloadMS([string]$Title,[string]$Provided,[string]$Name,[string]$Url) {
    $file = Select-LocalFile $Title $Provided @($Name) 'EXE (*.exe)|*.exe' @('.exe')
    if ($file) { return $file }
    $target = Join-Path $Downloads $Name
    Log "Источник: $Url | назначение: $target"
    if (-not (Ask-YesNo "Скачать $Title с Microsoft" $true -YesAction 'скачать указанный установщик с Microsoft.' -NoAction 'остановить мастер: обязательный установщик не выбран.')) { throw "Не выбран обязательный установщик: $Title" }
    if ((Test-Path -LiteralPath $target) -and -not (Ask-YesNo "Заменить существующий $target" $false -YesAction 'заново скачать установщик, заменив указанный файл.' -NoAction 'остановить загрузку; имеющийся файл останется на месте.')) { throw 'Загрузка отменена; выбери существующий файл при повторном запуске.' }
    Fetch $Url $target
    return $target
}
function Test-VcRuntime {
    Begin-Operation 'Инвентаризация Visual C++ Redistributable x64 (v14)'
    $installed = $false
    foreach ($view in @([Microsoft.Win32.RegistryView]::Registry64,[Microsoft.Win32.RegistryView]::Registry32)) {
        $base = $null; $key = $null
        $sub = 'SOFTWARE\Microsoft\VisualStudio\14.0\VC\Runtimes\x64'
        try {
            Log "Реестр HKLM ($view): $sub"
            $base = [Microsoft.Win32.RegistryKey]::OpenBaseKey([Microsoft.Win32.RegistryHive]::LocalMachine,$view)
            $key = $base.OpenSubKey($sub)
            if ($key) {
                $flag = $key.GetValue('Installed'); $ver = $key.GetValue('Version')
                Log "Installed=$flag | Version=$ver | Major=$($key.GetValue('Major')) | Minor=$($key.GetValue('Minor'))"
                if ($flag -eq 1 -and ($key.GetValue('Major') -eq 14 -or $ver -match '^v?14\.')) { $installed = $true }
            } else { Log 'Ключ отсутствует.' DarkGray }
        } catch { Log "Не удалось прочитать реестр: $($_.Exception.Message)" Yellow }
        finally { if ($key) { $key.Dispose() }; if ($base) { $base.Dispose() } }
    }
    $sys64 = if ([Environment]::Is64BitProcess) { Join-Path $env:SystemRoot 'System32' } else { Join-Path $env:SystemRoot 'Sysnative' }
    foreach ($dll in @('vcruntime140.dll','vcruntime140_1.dll','msvcp140.dll')) {
        $file = Join-Path $sys64 $dll
        if (Test-Path -LiteralPath $file -PathType Leaf) { Log "Найден: $file | версия $((Get-Item -LiteralPath $file).VersionInfo.FileVersion)" Green }
        else { Log "Отсутствует: $file" Yellow; $installed = $false }
    }
    return $installed
}
function Show-VisualStudio {
    Log 'Visual Studio IDE не требуется игре; проверяется отдельный пакет Visual C++ Redistributable.'
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    if (Test-Path -LiteralPath $vswhere -PathType Leaf) {
        Log "Найден vswhere: $vswhere"
        try {
            $instances = @(& $vswhere -all -products '*' -format json | Out-String | ConvertFrom-Json)
            foreach ($instance in $instances) { if ($instance) { Log "Visual Studio: $($instance.displayName) | $($instance.installationVersion) | $($instance.installationPath)" } }
        } catch { Log "Не удалось прочитать сведения VS: $($_.Exception.Message)" Yellow }
    } else { Log 'vswhere не найден; наличие IDE не влияет на установку.' DarkGray }
}
function Test-DirectXRuntime {
    Begin-Operation 'Инвентаризация DirectX: системные и legacy DLL'
    $sys64 = if ([Environment]::Is64BitProcess) { Join-Path $env:SystemRoot 'System32' } else { Join-Path $env:SystemRoot 'Sysnative' }
    $sys32 = Join-Path $env:SystemRoot 'SysWOW64'
    $dx = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\DirectX' -ErrorAction SilentlyContinue
    if ($dx) { Log "DirectX registry Version: $($dx.Version) (не показатель наличия June 2010)" }
    foreach ($name in @('d3d11.dll','d3d12.dll')) {
        $file = Join-Path $sys64 $name
        if (Test-Path -LiteralPath $file) { Log "Системный DirectX: $file | $((Get-Item -LiteralPath $file).VersionInfo.FileVersion)" Green }
        else { Log "Системный DLL не найден: $file (June 2010 не обновляет системный DirectX)" Yellow }
    }
    $ok = $true
    $names = @('d3dx9_43.dll','d3dx10_43.dll','d3dx11_43.dll','D3DCompiler_43.dll','XInput1_3.dll','XAudio2_7.dll','XACTEngine3_7.dll','X3DAudio1_7.dll','XAPOFX1_5.dll')
    foreach ($dir in @($sys64,$sys32)) {
        foreach ($name in $names) {
            $file = Join-Path $dir $name
            if (Test-Path -LiteralPath $file -PathType Leaf) { Log "Найден: $file" Green }
            else { Log "Отсутствует: $file" Yellow; $ok = $false }
        }
    }
    Log 'Проверка по наличию типовых legacy DLL x64/x86, не полный аудит всех библиотек DirectX.' DarkGray
    return $ok
}
function Find-7Zip {
    $c = Get-Command 7z.exe -ErrorAction SilentlyContinue
    if ($c) { Log "7-Zip найден в PATH: $($c.Source)" Green; return $c.Source }
    $paths = @((Join-Path $env:ProgramFiles '7-Zip\7z.exe'))
    if (${env:ProgramFiles(x86)}) { $paths += (Join-Path ${env:ProgramFiles(x86)} '7-Zip\7z.exe') }
    foreach ($p in $paths) { Log "Ищу 7-Zip: $p"; if (Test-Path -LiteralPath $p) { Log "7-Zip найден: $p" Green; return $p } }
    return $null
}
function Extract([string]$Archive,[string]$Destination) {
    Begin-Operation "Распаковка $(Split-Path $Archive -Leaf)"
    File-Details $Archive
    Log "Источник: $Archive"
    Log "Назначение: $Destination"
    Log 'Метод: 7-Zip x (с сохранением структуры); -y -aoa (перезапись совпадающих файлов); -bb1 (имена извлекаемых файлов); -bsp1 (процент распаковки).'
    New-Item -ItemType Directory -Path $Destination -Force | Out-Null
    $code = Invoke-NativeProgress $script:SevenZip @('x',$Archive,"-o$Destination",'-y','-aoa','-bb1','-bsp1') 'Extract'
    if ($code -ne 0) { throw "7-Zip: ошибка распаковки ($code): $Archive" }
    Show-Operation 100 'Распаковка завершена'
    Log "Распаковка завершена: $Destination" Green
}
function Copy-Tree([string]$Source,[string]$Target) {
    Begin-Operation "Копирование $(Split-Path $Source -Leaf)"
    if (-not (Test-Path -LiteralPath $Source -PathType Container)) { throw "Не найдена папка: $Source" }
    Log "Источник: $Source"
    Log "Назначение: $Target"
    Log 'Robocopy: включая вложенные и пустые каталоги, 2 повтора; проценты Robocopy относятся к отдельным файлам.'
    $code = Invoke-NativeProgress 'robocopy.exe' @($Source,$Target,'/E','/R:2','/W:2','/ETA')
    if ($code -ge 8) { throw "Robocopy: ошибка $code" }
    Show-Operation 100 'Копирование завершено'
}
function Find-Exe([string]$Directory,[string]$Name) {
    $direct = Join-Path $Directory $Name
    Log "Ищу исполняемый файл: $direct"
    if (Test-Path -LiteralPath $direct -PathType Leaf) { Log "Найден: $direct" Green; return $direct }
    Log "Прямой путь отсутствует, ищу рекурсивно в $Directory"
    $hit = Get-ChildItem -LiteralPath $Directory -Recurse -Force -File -Filter (Split-Path $Name -Leaf) -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $hit) { throw "Не найден $Name в $Directory" }
    Log "Найден: $($hit.FullName)" Green
    return $hit.FullName
}
function Run-Elevated([string]$Exe,[string]$Arguments,[int[]]$Allowed = @(0,3010)) {
    Begin-Operation "Установка / запуск $(Split-Path $Exe -Leaf)"
    Log "Команда с UAC: $Exe $Arguments"
    Log 'Ожидаю завершения процесса. Внутренний процент установщика не предоставляется.'
    $p = Start-Process -FilePath $Exe -ArgumentList $Arguments -WorkingDirectory (Split-Path $Exe -Parent) -Verb RunAs -PassThru
    Log "PID: $($p.Id)"
    while (-not $p.WaitForExit(1000)) { Show-Operation -1 "PID $($p.Id)" }
    Log "Код завершения: $($p.ExitCode)"
    if ($p.ExitCode -notin $Allowed) { throw "Ошибка установки $Exe : $($p.ExitCode)" }
    if ($p.ExitCode -eq 3010) { Write-Warning 'Компонент требует перезагрузки Windows. Перезагрузка автоматически не выполняется.' }
}
function Install-MS([string]$Url,[string]$Name,[string]$Arguments,[int[]]$Allowed = @(0,3010)) {
    $file = Get-LocalOrDownloadMS 'Visual C++ Redistributable x64' $VcInstaller $Name $Url
    Log "Проверяю цифровую подпись: $file"
    $sig = Get-AuthenticodeSignature -FilePath $file
    if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch 'Microsoft') { throw "Недействительная подпись Microsoft: $file" }
    Log "Подпись: $($sig.Status) | $($sig.SignerCertificate.Subject)" Green
    Run-Elevated $file $Arguments $Allowed
}
function Install-DirectXOffline {
    $url = 'https://download.microsoft.com/download/8/4/A/84A35BF1-DAFE-4AE8-82AF-AD2AE20B6B14/directx_Jun2010_redist.exe'
    $folder = Join-Path $Work 'DirectX-June2010'
    $file = Get-LocalOrDownloadMS 'DirectX June 2010 offline' $DirectXInstaller 'directx_Jun2010_redist.exe' $url
    Log "Проверяю цифровую подпись: $file"
    $sig = Get-AuthenticodeSignature -FilePath $file
    if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch 'Microsoft') {
        throw "Недействительная подпись Microsoft: $file"
    }
    Log "Подпись: $($sig.Status) | $($sig.SignerCertificate.Subject)" Green
    Log "Распаковка DirectX: $file -> $folder"
    New-Item -ItemType Directory -Path $folder -Force | Out-Null
    $extractArgs = '/Q /C /T:"{0}"' -f $folder
    Run-Elevated $file $extractArgs @(0)
    $setup = Join-Path $folder 'DXSETUP.exe'
    if (-not (Test-Path -LiteralPath $setup -PathType Leaf)) { throw "Не найден DXSETUP.exe в $folder" }
    try {
        Run-Elevated $setup '/silent' @(0,3010)
    } catch {
        Write-Warning "DirectX offline: $($_.Exception.Message)"
        Write-Host 'Журналы DirectX (если созданы):'
        foreach ($log in @("$env:SystemRoot\Logs\DirectX.log", "$env:SystemRoot\Logs\DXError.log", "$env:SystemRoot\DirectX.log", "$env:SystemRoot\DXError.log")) {
            if (Test-Path -LiteralPath $log) { Write-Host $log }
        }
        throw
    }
}
function Open-App([string]$Exe) {
    Begin-Operation "Внешний интерфейс: $(Split-Path $Exe -Leaf)"
    Log "Запуск: $Exe | рабочая папка: $(Split-Path $Exe -Parent)"
    Log 'Внутренний процент GUI не передаётся PowerShell; смотри окно программы.' Yellow
    Start-Process -FilePath $Exe -WorkingDirectory (Split-Path $Exe -Parent)
}

function Get-InitEvidence([string]$Directory) {
    $app=Join-Path $Directory 'appdata'; $cfg=Join-Path $app 'user.ltx'; $logs=Join-Path $app 'logs'
    $user=Get-Item -LiteralPath $cfg -ErrorAction SilentlyContinue
    $last=Get-ChildItem -LiteralPath $logs -File -Filter 'xray*.log' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    Log "appdata: $app | существует: $(Test-Path -LiteralPath $app -PathType Container)"
    if ($user) { Log "user.ltx: $($user.FullName) | $($user.Length) байт | $($user.LastWriteTime)" Green } else { Log "Не найден $cfg" Yellow }
    if ($last) { Log "Последний журнал: $($last.FullName) | $($last.Length) байт | $($last.LastWriteTime)" Green } else { Log "Журнал xray*.log не найден: $logs" Yellow }
    return @{Valid=([bool]($user -and $user.Length -gt 0 -and $last -and $last.Length -gt 0)); User=$user; Last=$last}
}
function Show-AnomalyRegistry {
    Log 'Диагностика реестра (только чтение): официальный гайд не требует конкретного ключа для Anomaly.'
    foreach ($base in @('HKCU:\Software','HKLM:\SOFTWARE','HKLM:\SOFTWARE\WOW6432Node')) {
        $keys=@(Get-ChildItem -LiteralPath $base -ErrorAction SilentlyContinue | Where-Object { $_.PSChildName -match 'anomaly|stalker|gsc.game.world|x-ray|xray' })
        if (-not $keys.Count) { Log "Ключи по имени не найдены: $base" DarkGray }
        foreach($key in $keys) { Log "Возможный ключ: $($key.Name) | значения: $($key.GetValueNames() -join ', ')" DarkGray }
    }
}
function Initialize-Anomaly([string]$Exe,[string]$Directory) {
    Begin-Operation 'Проверка первичной инициализации Anomaly'
    $before=Get-InitEvidence $Directory
    Show-AnomalyRegistry
    $running=@(Get-GameProcesses $Directory)
    if ($running.Count) { throw "Сначала закрой игру и лаунчер: $($running.ProcessName -join ', ')" }
    $hadMarker=IsDone 'anomaly-init'
    if ($before.Valid -and $hadMarker) { Log 'Старый маркер подтверждён конфигурацией и игровым журналом.' Green; return }
    if ($before.Valid -and (Ask-YesNo 'Конфигурация и журнал уже есть. Подтверждаешь, что эта копия Anomaly ранее доходила до главного меню и была закрыта' $true -YesAction 'принять ваше подтверждение и пропустить первичную инициализацию Anomaly.' -NoAction 'запустить первичную инициализацию этой копии Anomaly.')) { Done 'anomaly-init'; return }
    if (IsDone 'coop-installed') { throw 'Есть маркер установленного кооператива. Не запускаю модифицированную игру как чистую Anomaly; проверь пути/конфигурацию вручную.' }
    $script:WatchGameDir=$Directory; $script:SeenEngine=@{}; $script:SeenLauncher=@{}; $script:InitWatch=$true
    $started=Get-Date
    try {
        Open-App $Exe
        while ($true) {
            Continue-Step 'В Anomaly Launcher выбери DX11, нажми Play, дождись главного меню, закрой игру и лаунчер. Новую игру не создавай. Затем нажми «Готово, продолжить».'
            $active=@(Get-GameProcesses $Directory)
            if ($active.Count) { Log "Ещё работают: $($active.ProcessName -join ', ')" Yellow; continue }
            $after=Get-InitEvidence $Directory
            $freshLog=($after.Last -and $after.Last.LastWriteTime -ge $started.AddSeconds(-3))
            Log "Наблюдалось PID движка: $($script:SeenEngine.Count) | PID лаунчера: $($script:SeenLauncher.Count) | свежий xray-log: $freshLog"
            Show-AnomalyRegistry
            if ($after.Valid -and $freshLog) { Log 'Первичная инициализация подтверждена файловыми признаками и закрытием процессов; достижение меню подтверждено пользователем.' Green; Done 'anomaly-init'; return }
            Log 'Нет свежего журнала или корректной конфигурации. Маркер не записан.' Yellow
            if (-not (Ask-YesNo 'Запустить Anomaly ещё раз для первичной инициализации' $true -YesAction 'повторно открыть Anomaly Launcher для первичной инициализации.' -NoAction 'остановить мастер, сохранив ранее законченные этапы.')) { throw 'Первичная инициализация не подтверждена.' }
            $started=Get-Date; Open-App $Exe
        }
    } finally { $script:InitWatch=$false }
}

if ($NoShow -and -not $GuiOnly) { throw '-NoShow requires -GuiOnly.' }
if ($GuiOnly) {
    # Preview must not create installation folders, locks, logs or downloads.
    $NoOnlineArt=$true
    $Work=Join-Path ([IO.Path]::GetTempPath()) ('LogSeer-preview-'+[guid]::NewGuid().ToString('N'))
    Initialize-UI
    $script:UiFinished=$true
    $script:Ui.Stop.Text='Закрыть'
    $script:Ui.Stage.Text='Просмотр интерфейса — установка не запущена'
    if ($NoShow) { $script:Ui.Form.Hide(); return }
    while (-not $script:Ui.Form.IsDisposed) { Ui-Pump; Start-Sleep -Milliseconds 80 }
    $script:UiTimer.Stop(); $script:UiTimer.Dispose()
    if ($script:Music) { $script:Music.Close() }
    return
}
Initialize-UI -DeferArt
$selectedRoot=Show-UiPrompt (New-InstallRootPrompt)
if ($selectedRoot -eq 'EXIT') {
    $script:UiFinished=$true
    $script:UiTimer.Stop(); $script:UiTimer.Dispose()
    if($script:Music){$script:Music.Close()}
    $script:Ui.Form.Dispose()
    return
}
Set-InstallRoot $selectedRoot
$success=$false
$lockHandle=$null
try {
    if (-not [Environment]::Is64BitOperatingSystem) { throw 'Требуется Windows x64.' }
    if (-not [Environment]::Is64BitProcess) { throw 'Запусти 64-битный Windows PowerShell, а не x86.' }
    foreach ($dir in @($Root,$Anomaly,$Gamma,$Downloads,$Work,$State)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $lockHandle=[IO.File]::Open((Join-Path $Work 'installer-v1.4.lock'),[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
    $LogDir = Join-Path $Work 'Logs'
    New-Item -ItemType Directory -Path $LogDir -Force | Out-Null
    $LogFile = Join-Path $LogDir ('Install-v1.4-{0:yyyyMMdd-HHmmss}-{1}.log' -f (Get-Date),$PID)
    Start-Transcript -Path $LogFile | Out-Null
    $script:TranscriptStarted = $true
    if ([Threading.Thread]::CurrentThread.GetApartmentState() -ne 'STA') { throw 'Запусти Windows PowerShell с параметром -STA для GUI.' }
    Ui-LoadArt
    Say 'STALKER GAMMA + xrRazom | установщик v1.4'
    Log "Журнал консоли: $LogFile"
    Log "PowerShell: $($PSVersionTable.PSVersion) | PID: $PID | пользователь: $env:USERNAME"
    Log "Корень: $Root | Anomaly: $Anomaly | GAMMA: $Gamma"
    Log "Загрузки: $Downloads | рабочие файлы: $Work | маркеры: $State"
    Log ('Свободное место на диске назначения: {0:N1} GiB' -f ((Get-InstallFreeSpace) / 1GB))
    Log 'Общий процент = завершённые этапы / 6, не процент байтов и не прогноз времени.'
    Log 'Без бэкапов, игровых тестов, отключения антивируса и автоперезагрузки.'
    Log 'Найденные маркеры предыдущих запусков (игровые этапы сохраняются):'
    Get-ChildItem -LiteralPath $State -File | ForEach-Object { Log "  $($_.Name) | $($_.LastWriteTime)" }
    Log 'Вопросы появляются только для незавершённых этапов. Зависимости проверяются заново.'
    if (((Get-InstallFreeSpace) / 1GB) -lt 150 -and -not (Test-Path (Join-Path $State 'gamma-installed'))) { if (-not (Ask-YesNo 'Свободно менее 150 GiB. Если часть уже распакована, этого может хватить. Продолжить' $false -YesAction 'продолжить установку на выбранном диске с текущим свободным местом.' -NoAction 'остановить установку до освобождения места или выбора другой папки.')) { throw 'Недостаточно места или отменено пользователем.' } }
    Begin-Stage 1 'Зависимости: проверка фактического состояния'
    Begin-Operation 'Поиск 7-Zip'
    if ($SevenZipExe) { $script:SevenZip = Resolve-Archive $SevenZipExe } else { $script:SevenZip = Find-7Zip }
    if (-not $script:SevenZip) {
        if (Ask-YesNo '7-Zip не найден. Есть установленный или portable 7z.exe в другой папке' $false -YesAction 'перейти к выбору уже установленного 7z.exe.' -NoAction 'перейти к выбору или установке 7-Zip.') {
            $script:SevenZip = Select-LocalFile 'исполняемый файл 7z.exe (не установщик)' '' @('7z.exe') 'EXE (*.exe)|*.exe' @('.exe')
        }
    }
    if ($script:SevenZip -and (Split-Path $script:SevenZip -Leaf) -ne '7z.exe') { throw 'Требуется именно 7z.exe.' }
    if (-not $script:SevenZip) {
        $setup = Select-LocalFile 'установщик 7-Zip x64' '' @('7z*-x64.exe','7z*-x64.msi') 'Installers (*.exe;*.msi)|*.exe;*.msi' @('.exe','.msi')
        if ($setup) {
            if (-not (Ask-YesNo "Запустить выбранный тобой доверенный установщик: $setup" $false -YesAction 'запустить выбранный установщик 7-Zip; Windows может запросить права администратора.' -NoAction 'остановить мастер без запуска установщика.')) { throw 'Установка 7-Zip отменена.' }
            if ($setup.EndsWith('.msi',[StringComparison]::OrdinalIgnoreCase)) { Run-Elevated "$env:SystemRoot\System32\msiexec.exe" ('/i "{0}"' -f $setup) }
            else { Run-Elevated $setup '/S' }
        } elseif ((Get-Command winget.exe -ErrorAction SilentlyContinue) -and (Ask-YesNo 'Установить 7-Zip через winget (7zip.7zip)' $true -YesAction 'установить 7-Zip из указанного пакета WinGet.' -NoAction 'перейти к ручной установке 7-Zip.')) {
            Begin-Operation 'Установка 7-Zip через winget'
            Log 'Источник пакета: winget / 7zip.7zip; точный URL и путь установки определяет winget.'
            $code = Invoke-NativeProgress 'winget.exe' @('install','--id','7zip.7zip','--exact','--source','winget','--silent','--accept-package-agreements','--accept-source-agreements')
            if ($code -ne 0) { Log "winget вернул $code; проверю наличие 7-Zip." Yellow }
        } else {
            if (Ask-YesNo 'Открыть https://www.7-zip.org/ для ручной установки' $true -YesAction 'открыть официальный сайт 7-Zip в браузере.' -NoAction 'не открывать браузер; далее потребуется подтвердить ручную установку 7-Zip.') { Start-Process 'https://www.7-zip.org/' }
            Continue-Step 'Установи 7-Zip x64.'
        }
        $script:SevenZip = Find-7Zip
        if (-not $script:SevenZip) { $script:SevenZip = Select-LocalFile 'установленный 7z.exe' '' @('7z.exe') 'EXE (*.exe)|*.exe' @('.exe') }
        if (-not $script:SevenZip -or (Split-Path $script:SevenZip -Leaf) -ne '7z.exe') { throw '7z.exe не найден.' }
    }
    Log "Используется: $script:SevenZip" Green
    if (-not $SkipDependencies) {
        Log 'Старые маркеры dependencies не заменяют реальную проверку установленного ПО.'
        Show-VisualStudio
        if (Test-VcRuntime) {
            Log 'Visual C++ v14 x64 и основные DLL обнаружены. Скачивание и установка пропущены.' Green
            Log 'Наличие не означает, что версия самая свежая; обновление автоматически не выполняется.' DarkGray
            Done 'vc-runtime'
        } else {
            if (-not (Ask-YesNo 'Visual C++ x64 не подтверждён. Установить/восстановить необходимый runtime' $true -YesAction 'выбрать или скачать Visual C++ x64 и запустить установку/восстановление.' -NoAction 'остановить мастер: Visual C++ x64 не подтверждён.')) { throw 'Не подтверждён Visual C++ x64.' }
            Install-MS 'https://aka.ms/vc14/vc_redist.x64.exe' 'vc_redist.x64.exe' '/install /quiet /norestart' @(0,3010,1638)
            if (-not (Test-VcRuntime)) { throw 'Visual C++ после установки не подтверждён. Проверь версию или перезагрузи ПК вручную при необходимости.' }
            Done 'vc-runtime'
        }
        if (Test-DirectXRuntime) {
            Log 'Типовые legacy DLL DirectX June 2010 найдены. Загрузка и установка пропущены.' Green
            Done 'directx-runtime'
        } else {
            if (-not (Ask-YesNo 'Не все проверяемые legacy DLL DirectX найдены. Установить офлайн-пакет June 2010' $true -YesAction 'выбрать или скачать офлайн-пакет DirectX June 2010 и установить необходимые библиотеки.' -NoAction 'остановить мастер: библиотеки DirectX не подтверждены.')) { throw 'Не подтверждены библиотеки DirectX.' }
            Install-DirectXOffline
            if (-not (Test-DirectXRuntime)) { throw 'Не все проверяемые legacy DLL обнаружены после установки. Проверь журналы DXSETUP и необходимость перезагрузки.' }
            Done 'directx-runtime'
        }
        Begin-Operation 'Проверка .NET Framework 3.5'
        Log 'Читаю HKLM:\SOFTWARE\Microsoft\NET Framework Setup\NDP\v3.5'
        $net = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\NET Framework Setup\NDP\v3.5' -ErrorAction SilentlyContinue
        if (-not $net -or $net.Install -ne 1) {
            $build = [int](Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').CurrentBuildNumber
            Log ".NET Framework 3.5 не обнаружен; номер сборки Windows: $build" Yellow
            if (-not (Ask-YesNo 'Установить .NET Framework 3.5' $true -YesAction 'перейти к выбору способа установки .NET Framework 3.5.' -NoAction 'остановить мастер без установки .NET.')) { throw 'Установка .NET 3.5 отменена.' }
            if ($build -ge 28000) {
                $netSetup = Select-LocalFile 'офлайн-установщик .NET Framework 3.5 для твоей версии Windows' '' @('*dotnet*3.5*.exe','*netfx*3*.exe') 'EXE (*.exe)|*.exe' @('.exe')
                if ($netSetup) {
                    $sig = Get-AuthenticodeSignature -FilePath $netSetup
                    if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch 'Microsoft') { throw "Недействительная подпись Microsoft: $netSetup" }
                    if (-not (Ask-YesNo "Запустить подходящий для твоей сборки Windows установщик $netSetup" $true -YesAction 'запустить выбранный установщик .NET; Windows может запросить права администратора.' -NoAction 'остановить мастер без запуска установщика.')) { throw 'Установка .NET отменена.' }
                    Open-App $netSetup
                    Continue-Step 'Заверши установку .NET 3.5 в открывшемся окне.'
                } else {
                    Log 'Документация Microsoft: https://learn.microsoft.com/en-us/dotnet/framework/install/dotnet-35-windows-11' Yellow
                    Start-Process 'https://learn.microsoft.com/en-us/dotnet/framework/install/dotnet-35-windows-11'
                    Continue-Step 'Установи .NET Framework 3.5 для своей версии Windows по инструкции Microsoft.'
                }
            } else {
                if (Ask-YesNo 'Есть установочный носитель Windows той же версии (папка sources\sxs)' $false -YesAction 'запросить путь к sources\sxs и установить .NET из этого источника.' -NoAction 'установить .NET через стандартный механизм Windows без локального источника.') {
                    $src = (Read-Host 'Полный путь к sources\sxs').Trim().Trim('"')
                    if (-not (Test-Path -LiteralPath $src -PathType Container)) { throw "Не найдена папка: $src" }
                    Run-Elevated "$env:SystemRoot\System32\dism.exe" ('/Online /Enable-Feature /FeatureName:NetFx3 /All /NoRestart /LimitAccess /Source:"{0}"' -f $src)
                } else { Run-Elevated "$env:SystemRoot\System32\dism.exe" '/Online /Enable-Feature /FeatureName:NetFx3 /All /NoRestart' }
            }
            $net = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\NET Framework Setup\NDP\v3.5' -ErrorAction SilentlyContinue
            if (-not $net -or $net.Install -ne 1) { throw '.NET Framework 3.5 не подтверждён после установки.' }
        } else { Log ".NET Framework 3.5 уже установлен: $($net.Version)" Green }
        Done 'dependencies'
    } else { Log 'Проверки Visual C++, DirectX и .NET пропущены по явному параметру -SkipDependencies.' Yellow }
    Finish-Stage
    Begin-Stage 2 'Распаковка имеющегося Anomaly 1.5.3'
    if (-not (IsDone 'anomaly')) {
        $reuse = $false
        if ((Test-Path -LiteralPath (Join-Path $Anomaly 'AnomalyLauncher.exe')) -and (Test-Path -LiteralPath (Join-Path $Anomaly 'db')) -and (Test-Path -LiteralPath (Join-Path $Anomaly 'bin'))) {
            Log "Найдены признаки распакованной игры: $Anomaly" Green
            $reuse = Ask-YesNo 'Это полностью распакованная чистая Anomaly 1.5.3 (не частичная распаковка)? Использовать её без повторной распаковки' $false -YesAction 'использовать существующую Anomaly без повторной распаковки.' -NoAction 'выбрать архив и перейти к распаковке Anomaly; непустая папка потребует отдельного подтверждения.'
        }
        if (-not $reuse) {
            $AnomalyArchive = Select-LocalFile 'архив Anomaly 1.5.3' $AnomalyArchive @('*Anomaly*1.5.3*.7z','*Anomaly*1.5.3*.zip','*Anomaly*1.5.3*.rar') 'Archives (*.7z;*.zip;*.rar)|*.7z;*.zip;*.rar' @('.7z','.zip','.rar')
            if (-not $AnomalyArchive) {
                $page = 'https://www.moddb.com/mods/stalker-anomaly/downloads/stalker-anomaly-153'
                if (Ask-YesNo "Архива нет. Открыть официальный источник $page" $true -YesAction 'открыть официальный источник Anomaly в браузере.' -NoAction 'не открывать браузер; затем вручную укажите уже полученный архив.') { Start-Process $page }
                Continue-Step 'Скачай Anomaly 1.5.3 или укажи уже имеющийся файл.'
                $AnomalyArchive = Select-LocalFile 'архив Anomaly 1.5.3' '' @('*Anomaly*1.5.3*.7z','*Anomaly*1.5.3*.zip','*Anomaly*1.5.3*.rar') 'Archives (*.7z;*.zip;*.rar)|*.7z;*.zip;*.rar' @('.7z','.zip','.rar')
                if (-not $AnomalyArchive) { throw 'Архив Anomaly не выбран.' }
            }
            if (@(Get-ChildItem -LiteralPath $Anomaly -Force).Count -gt 0) { Continue-Step "Папка $Anomaly не пуста. Продолжение перезапишет совпадающие файлы без бэкапа. Убедись, что это чистая Anomaly 1.5.3 либо остатки этого установщика." }
            Extract $AnomalyArchive $Anomaly
        }
        $null = Find-Exe $Anomaly 'AnomalyLauncher.exe'
        Done 'anomaly'
    }
    $AnomalyExe = Find-Exe $Anomaly 'AnomalyLauncher.exe'
    $GameDir = Split-Path $AnomalyExe -Parent
    foreach ($required in @('bin','db')) { if (-not (Test-Path -LiteralPath (Join-Path $GameDir $required) -PathType Container)) { throw "Неполная распаковка: $GameDir\$required отсутствует. Проверь папку и маркер anomaly." } }
    Log "Фактический корень игры: $GameDir" Green
    Finish-Stage
    Begin-Stage 3 'Первичная инициализация Anomaly'
    Initialize-Anomaly $AnomalyExe $GameDir
    Finish-Stage
    Begin-Stage 4 'Поиск / загрузка / распаковка GAMMA RC3'
    if (-not (IsDone 'gamma-extract')) {
        $reuseGamma = $false
        if ((Test-Path -LiteralPath (Join-Path $Gamma 'ModOrganizer.exe')) -and (Test-Path -LiteralPath (Join-Path $Gamma ".Grok's Modpack Installer"))) {
            $reuseGamma = Ask-YesNo 'В целевой папке найдены MO2 и каталог лаунчера. GAMMA RC3 уже полностью распакован? Использовать без повторной распаковки' $false -YesAction 'использовать уже распакованную GAMMA без повторной распаковки.' -NoAction 'выбрать архив и перейти к распаковке GAMMA; непустая папка потребует отдельного подтверждения.'
        }
        if (-not $reuseGamma) {
        $GammaArchive = Get-RemoteArchive $GammaArchive '*GAMMA*RC3*.7z' 'GAMMA_RC3.7z' $GammaPage 'MediaFire' 'Выбери GAMMA RC3.7z'
        if (@(Get-ChildItem -LiteralPath $Gamma -Force).Count -gt 0) { Continue-Step "Папка $Gamma не пуста. Продолжение перезапишет совпадающие файлы без бэкапа." }
        Extract $GammaArchive $Gamma
        }
        $null = Find-Exe $Gamma 'G.A.M.M.A. Launcher.exe'
        Done 'gamma-extract'
    }
    $GammaLauncher = Find-Exe $Gamma 'G.A.M.M.A. Launcher.exe'
    $GammaInstallerDir = Split-Path $GammaLauncher -Parent
    $null = Find-Exe $Gamma 'ModOrganizer.exe'
    Finish-Stage
    Begin-Stage 5 'Установка модпака через GAMMA Launcher'
    if (-not (IsDone 'gamma-installed')) {
        if (Ask-YesNo "GAMMA уже полностью установлена в $Gamma и MO2 настроен на эту Anomaly? Пропустить установку модпака" $false -YesAction 'использовать существующую GAMMA без запуска её установки/обновления.' -NoAction 'открыть GAMMA Launcher для установки модпака.') {
            Log 'Установка GAMMA подтверждена пользователем; обновление не запускается.' Green
        } else {
        Open-App $GammaLauncher
        Write-Host 'В лаунчере должна быть версия 8.6 (или актуальная по официальной инструкции).'
        if (Ask-YesNo 'Обновить GAMMA Launcher до версии 8.6?' $false -YesAction 'после закрытия лаунчера выбрать или скачать архив 8.6, распаковать и открыть обновлённый лаунчер.' -NoAction 'оставить текущий лаунчер и перейти к его настройке.') {
            Continue-Step 'Закрой GAMMA Launcher и MO2.'
            $update = Get-RemoteArchive $LauncherArchive '*Launcher*v8.6*.7z' 'G.A.M.M.A._Launcher_v8.6.7z' $LauncherPage 'MediaFire' 'Выбери GAMMA Launcher 8.6'
            Extract $update $GammaInstallerDir
            Open-App $GammaLauncher
        }
        Write-Host "`nВ First Install Initialization укажи путь к игре: $GameDir" -ForegroundColor Green
        Write-Host 'Затем закрой MO2, нажми Install / Update GAMMA. Не меняй стандартные параметры.'
        Continue-Step 'После сообщения Installation finished закрой GAMMA Launcher и MO2. Запуск одиночной GAMMA не нужен.'
        }
        Done 'gamma-installed'
    }
    Finish-Stage
    Begin-Stage 6 'xrRazom 1.5 Slim: загрузка, движок, активация в MO2'
    if (-not (IsDone 'coop-installed')) {
        if (-not (Ask-YesNo 'Установить xrRazom 1.5 Slim поверх GAMMA? Движок будет заменён без бэкапа' $true -YesAction 'выбрать архив xrRazom и заменить движок; отдельного бэкапа не будет.' -NoAction 'остановить мастер без установки кооператива; предыдущие этапы сохранятся.')) { throw 'Кооператив не установлен; предыдущие этапы сохранены.' }
        $CoopArchive = Get-RemoteArchive $CoopArchive 'xrRazom-1.5-Slim*.zip' 'xrRazom-1.5-Slim.zip' $CoopPage 'ModDB' 'Выбери xrRazom-1.5-Slim.zip'
        # Published size/MD5 identify the exact v1.5 release; this is integrity, not a game test.
        Begin-Operation 'Проверка целостности xrRazom (MD5)'
        Log "Архив: $CoopArchive"
        $hash = (Get-FileHash -LiteralPath $CoopArchive -Algorithm MD5).Hash
        Log "MD5 получен: $hash | ожидается: 9bf05e45157e29009446577a6a0d6b84"
        if ($hash -ne '9bf05e45157e29009446577a6a0d6b84') { throw "Архив не совпадает с опубликованным xrRazom 1.5 Slim. Выбери оригинальный ZIP: $CoopPage" }
        $CoopWork = Join-Path $Work 'xrRazom-1.5-Slim'
        Extract $CoopArchive $CoopWork
        $EngineDir = Join-Path $CoopWork 'Anomaly'
        Log "Ищу движок: $EngineDir\bin"
        if (-not (Test-Path (Join-Path $EngineDir 'bin'))) {
            Log "Прямой путь отсутствует, ищу Anomaly с bin рекурсивно в $CoopWork"
            $candidate = Get-ChildItem -LiteralPath $CoopWork -Directory -Recurse -Force -Filter Anomaly | Where-Object { Test-Path (Join-Path $_.FullName 'bin') } | Select-Object -First 1
            if (-not $candidate) { throw 'В архиве xrRazom не найдена папка Anomaly\bin.' }
            $EngineDir = $candidate.FullName
        }
        Log "Найден каталог движка xrRazom: $EngineDir" Green
        Copy-Tree (Join-Path $EngineDir 'bin') (Join-Path $GameDir 'bin')
        Copy-Tree (Join-Path $EngineDir 'gamedata') (Join-Path $GameDir 'gamedata')
        $MO2 = Find-Exe $Gamma 'ModOrganizer.exe'
        Set-Clipboard -Value $CoopArchive
        Open-App $MO2
        Write-Host "Путь к ZIP (скопирован в буфер обмена): $CoopArchive" -ForegroundColor Green
        Write-Host 'В MO2: File -> Install Mod -> вставь путь к ZIP -> пройди FOMOD.'
        Write-Host 'Активируй xrRazom Co-op, затем ПКМ -> Send to... -> Highest priority.'
        Continue-Step 'Подтверди, что мод установлен, активирован и имеет наивысший приоритет.'
        Done 'coop-installed'
    }
    Finish-Stage
    $success=$true
    Say 'Готово по подтверждённым шагам установки.'
    Write-Host "Anomaly: $GameDir`nGAMMA: $Gamma`nMO2: $(Find-Exe $Gamma 'ModOrganizer.exe')" -ForegroundColor Green
    Write-Host 'Запускай Anomaly (DX11) из MO2. Settings -> xrRazom Co-op -> Player / Hosting.'
    Write-Host 'Steam: у обоих должен быть Call of Pripyat и запущенный Steam. LAN: у обоих Steam закрыт.'
    Write-Host 'Бэкапы не создавались, тесты игры не выполнялись. Совместимость текущей GAMMA с xrRazom не гарантирована.'
    Write-Host 'Не нажимай Install / Update GAMMA после установки xrRazom: обновление может заменить движок и сбросить модлист.'
} catch {
    Log "ОШИБКА: $($_.Exception.Message)" Red
    Log "Этап: $script:Stage/$script:StageCount | $script:StageName | операция: $script:Operation" Red
    Log "Позиция: $($_.InvocationInfo.PositionMessage)" DarkGray
    Log "Стек: $($_.ScriptStackTrace)" DarkGray
    if ($LogFile) { Log "Журнал: $LogFile" Yellow }
    Write-Host 'После устранения ошибки повтори запуск. Завершённые этапы пропускаются.'
} finally {
    Write-Progress -Id 2 -ParentId 1 -Activity 'Текущая операция' -Completed
    Write-Progress -Id 1 -Activity 'STALKER GAMMA + xrRazom: этапы' -Completed
    if ($script:TranscriptStarted) { Log "Журнал сохранён: $LogFile" Green; Stop-Transcript | Out-Null }
    try { Finish-UI $success } finally { if ($lockHandle) { $lockHandle.Dispose() } }
}
if (-not $success) { exit 1 }
