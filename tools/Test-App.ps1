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
    if ($MusicPath) {
        $script:Ui.Form.Show()
        Assert $script:MusicOn 'Autoplay did not start.'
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
        Write-Host 'PASS original track playback, autoplay, loop event, pause/resume, volume 28% and slider'
    }
    Write-Host 'PASS GUI preview, no installation writes, initial controls'
} finally {
    if ($script:Music) { $script:Music.Close() }
    if ($script:UiTimer) { $script:UiTimer.Stop(); $script:UiTimer.Dispose() }
    if ($script:Ui) { $script:Ui.Form.Dispose() }
    $env:LOGSEER_GAMMA_EMBEDDED_MUSIC=$previous
}
