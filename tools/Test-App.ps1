#requires -Version 5.1
param([string]$MusicPath)
$ErrorActionPreference='Stop'
function Assert($condition,$message) { if (-not $condition) { throw $message } }
function Pump-Until([scriptblock]$condition,[int]$seconds=15) {
    $deadline=(Get-Date).AddSeconds($seconds)
    while (-not (& $condition) -and (Get-Date) -lt $deadline) { Ui-Pump; Start-Sleep -Milliseconds 40 }
    Assert (& $condition) 'Timed out waiting for media state.'
}
$previous=$env:LOGSEER_GAMMA_EMBEDDED_MUSIC
if ($MusicPath) { $env:LOGSEER_GAMMA_EMBEDDED_MUSIC=(Get-Item -LiteralPath $MusicPath).FullName }
try {
    . (Join-Path $PSScriptRoot '..\src\Install-STALKER-GAMMA-Coop-v1.4.ps1') -GuiOnly -NoShow
    Assert ($script:Ui.Stage.Text -like '*установка не запущена*') 'Preview mode missing.'
    Assert (-not (Test-Path -LiteralPath $Work)) 'Preview wrote installation files.'
    Assert ($script:Ui.Volume.Value -eq 28) 'Initial volume must be 28%.'
    Assert (-not $script:MusicOn) 'Music must be off at startup.'
    Assert ($null -eq $script:Music -or $null -eq $script:Music.Source) 'Track was opened before manual activation.'
    Assert ($script:Ui.MusicButton.Text -eq 'Музыка: ВЫКЛ') 'Initial music button state is incorrect.'
    $buttonNames=@($script:Ui.Form.Controls | Where-Object { $_ -is [Windows.Forms.Button] } | ForEach-Object Text)
    Assert ($buttonNames -notcontains 'Выбрать трек' -and $buttonNames -notcontains 'Выбрать арт') 'Removed controls are still present.'
    $target=Join-Path ([IO.Path]::GetTempPath()) ('LogSeer-test-'+[guid]::NewGuid().ToString('N')+'\Папка игры с пробелами')
    Set-InstallRoot $target
    Assert ($Root -eq $target) 'Selected root was not applied.'
    foreach($pair in @(@($Anomaly,'Anomaly'),@($Gamma,'GAMMA'),@($Downloads,'Downloads'),@($Work,'Installer'),@($State,'Installer\state'))) {
        Assert ($pair[0] -eq (Join-Path $target $pair[1])) 'Component path escaped selected root.'
    }
    Assert (-not (Test-Path -LiteralPath $target)) 'Choosing a path created installation files.'
    Assert ($script:Ui.PathLabel.Text.Contains($target)) 'Selected path missing in GUI.'
    Assert ((Get-InstallFreeSpace) -gt 0) 'Free space lookup failed on selected drive.'
    foreach($bad in @('relative\folder',([IO.Path]::GetPathRoot($target)),(Join-Path $PSScriptRoot 'Test-App.ps1'),'D:\bad?name')) {
        $rejected=$false; try{$null=Resolve-InstallRoot $bad}catch{$rejected=$true}
        Assert $rejected ('Invalid installation path accepted: '+$bad)
    }
    $yesNo=New-YesNoPrompt 'Тест подтверждения' $false 'начать тестовое действие.' 'отказаться от тестового действия.'
    try {
        Assert ($null -eq $yesNo.Input -and $yesNo.Buttons.Count -eq 2) 'Yes/no dialog must have two buttons and no input.'
        Assert ($yesNo.Form.AcceptButton.Tag -eq 'N') 'Safe default choice was lost.'
        Assert ($yesNo.Message.Text.Contains('Да — начать') -and $yesNo.Message.Text.Contains('Нет — отказаться')) 'Button consequences missing.'
    } finally {$yesNo.Form.Dispose()}
    $manual=New-ContinuePrompt 'Завершите действие во внешнем приложении.'
    try { Assert ($null -eq $manual.Input -and $manual.Buttons.Count -eq 2) 'Manual confirmation has redundant controls.' } finally {$manual.Form.Dispose()}
    $source=New-FileChoicePrompt 'Архив Anomaly'
    try { Assert ($null -eq $source.Input -and $source.Buttons.Count -eq 4) 'File choices must not require numeric/text entry.' } finally {$source.Form.Dispose()}
    $rootPrompt=New-InstallRootPrompt
    try {
        Assert ($null -ne $rootPrompt.Input -and $rootPrompt.Form.Tag.ValidateRoot) 'Folder selector missing path validation.'
        Assert ($rootPrompt.AllowExit -and $rootPrompt.Buttons[1].Tag -eq 'EXIT') 'Folder selector cannot exit safely.'
        Assert (-not (Test-Path -LiteralPath $target)) 'Folder selector wrote files before confirmation.'
    } finally {$rootPrompt.Form.Dispose()}
    # Exercise the actual Start handler: invalid input must keep the dialog
    # open; accepting a valid path must only return it, without writing files.
    $prompt=New-InstallRootPrompt
    $prompt.Form.Opacity=0; $prompt.Form.ShowInTaskbar=$false
    $context=@{Prompt=$prompt;Step=0;ValidationSeen=$false;Target=$target}
    $clickTimer=New-Object Windows.Forms.Timer; $clickTimer.Interval=100
    $clickTimer.Add_Tick({
        $context.Step++
        if($context.Step -eq 1){
            $context.Prompt.Input.Text='relative\path'
            $context.Prompt.Buttons[0].PerformClick()
            $context.ValidationSeen=($context.Prompt.Form.Tag.Error.Text.Length -gt 0 -and $context.Prompt.Form.Visible)
        } elseif($context.Step -eq 2){
            $context.Prompt.Input.Text=$context.Target
            $context.Prompt.Buttons[0].PerformClick()
        } elseif($context.Step -gt 10){$context.Prompt.Form.Close()}
    }.GetNewClosure())
    try {
        $clickTimer.Start(); $accepted=Show-UiPrompt $prompt
        Assert $context.ValidationSeen 'Invalid path did not remain visible with an error.'
        Assert ($accepted -eq $target) 'Start button did not return selected path.'
        Assert (-not (Test-Path -LiteralPath $target)) 'Confirming selection unexpectedly created files inside dialog.'
    } finally {$clickTimer.Stop();$clickTimer.Dispose();$prompt.Form.Dispose()}
    Write-Host 'PASS selected root, paths with spaces/Cyrillic, invalid paths, selected-drive free space, dialog controls and action descriptions'
    if ($MusicPath) {
        $script:Ui.Form.Show()
        $script:Ui.MusicButton.PerformClick()
        Assert $script:MusicOn 'Manual music start failed.'
        Assert ([Math]::Abs($script:Music.Volume-0.28) -lt 0.001) 'Player volume mismatch.'
        Pump-Until { $script:Music.NaturalDuration.HasTimeSpan -and $script:Music.Position.TotalSeconds -gt 0.1 }
        $script:loopObserved=0
        $script:Music.add_MediaEnded({ $script:loopObserved++ })
        $script:Music.Position=$script:Music.NaturalDuration.TimeSpan.Subtract([TimeSpan]::FromMilliseconds(600))
        Pump-Until { $script:loopObserved -gt 0 -and $script:Music.Position.TotalSeconds -lt 5 }
        $script:Ui.MusicButton.PerformClick()
        Assert (-not $script:MusicOn) 'Pause button failed.'
        $script:Ui.Volume.Value=47
        Assert ([Math]::Abs($script:Music.Volume-0.47) -lt 0.001) 'Volume slider failed.'
        $script:Ui.MusicButton.PerformClick()
        Assert $script:MusicOn 'Resume button failed.'
        Pump-Until { $script:Music.Position.TotalSeconds -gt 0.1 }
        Write-Host 'PASS music off at startup, manual playback, loop event, pause/resume, volume 28% and slider'
    }
    Write-Host 'PASS GUI preview, no installation writes, initial controls'
} finally {
    if ($script:Music) { $script:Music.Close() }
    if ($script:UiTimer) { $script:UiTimer.Stop(); $script:UiTimer.Dispose() }
    if ($script:Ui) { $script:Ui.Form.Dispose() }
    $env:LOGSEER_GAMMA_EMBEDDED_MUSIC=$previous
}
