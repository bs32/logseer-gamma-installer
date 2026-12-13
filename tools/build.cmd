@echo off
setlocal
cd /d "%~dp0.."
if not exist build mkdir build
if not exist dist mkdir dist
python tools\embed.py src\Install-STALKER-GAMMA-Coop-v1.4.ps1 build\payload.h || exit /b 1
if not defined VCToolsInstallDir (
  for /f "delims=" %%i in ('"%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe" -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath') do call "%%i\Common7\Tools\VsDevCmd.bat" -arch=x64 -host_arch=x64
)
cl /nologo /TC /O2 /MT /Ibuild src\launcher.c /Fobuild\launcher.obj /Fedist\LogSeer-GAMMA-Installer-v1.4-portable-x64.exe /link /subsystem:windows /machine:x64 /dynamicbase /nxcompat kernel32.lib user32.lib || exit /b 1
exit /b 0
