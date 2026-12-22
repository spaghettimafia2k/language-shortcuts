# Builds dist\LanguageShortcuts-Windows.zip with the C# compiler that is part of Windows.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$dist = Join-Path $root 'dist'
New-Item -ItemType Directory -Force $dist | Out-Null
$exe = Join-Path $dist 'LanguageShortcuts-Setup.exe'
$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'

& $csc /nologo /target:winexe /platform:anycpu /optimize+ /warn:4 /warnaserror+ "/out:$exe" `
    "/win32icon:$(Join-Path $root 'assets\icon.ico')" `
    /reference:System.dll /reference:System.Core.dll /reference:System.Drawing.dll /reference:System.Windows.Forms.dll `
    (Join-Path $PSScriptRoot 'LanguageShortcuts.cs')
if ($LASTEXITCODE -ne 0) { throw 'The compiler failed.' }

$test = Start-Process $exe '/selftest' -PassThru -Wait
if ($test.ExitCode -ne 0) { throw "The self-test failed: $($test.ExitCode) checks." }

Compress-Archive -Force $exe (Join-Path $dist 'LanguageShortcuts-Windows.zip')
Write-Output 'Build and self-test passed.'
