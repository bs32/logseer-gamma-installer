#requires -Version 5.1
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Windows.Forms
$target=Join-Path ([IO.Path]::GetTempPath()) ('LogSeer-cancel-'+[guid]::NewGuid().ToString('N'))
$testState=@{Seen=$false}
$watch=New-Object Windows.Forms.Timer; $watch.Interval=100
$watch.Add_Tick({
    foreach($form in @([Windows.Forms.Application]::OpenForms)) {
        $form.Opacity=0; $form.ShowInTaskbar=$false
        if($form.Text -eq 'LOGSEER / Папка установки') {
            $testState.Seen=$true
            foreach($control in $form.Controls) {
                if($control -is [Windows.Forms.Button] -and $control.Tag -eq 'EXIT') { $control.PerformClick(); return }
            }
        }
    }
}.GetNewClosure())
try {
    $watch.Start()
    & (Join-Path $PSScriptRoot '..\src\Install-STALKER-GAMMA-Coop-v1.4.ps1') -InstallDirectory $target -NoOnlineArt
    if(-not $testState.Seen){throw 'Initial folder selector was not displayed.'}
    if(Test-Path -LiteralPath $target){throw 'Cancelling initial selection created installation files.'}
    Write-Host 'PASS actual startup, initial folder selector, exit without installation files'
} finally {$watch.Stop();$watch.Dispose()}
