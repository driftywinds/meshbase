# Dot-source this before running Flutter or Dart on this machine:
#
#   . .\tool\dev-env.ps1
#
# Why: dart.exe is unsigned, and this machine's AV/EDR rule denies unsigned
# binaries any write outside W:. Flutter fails with "failed to write
# .flutter_tool_state" unless its writable directories are redirected there.
# cmd.exe and java.exe are signed and unaffected, which is why Gradle's own
# cache on C: keeps working.
#
# See AGENTS.md, "Environment". There is deliberately no Android SDK on this
# machine: APKs are built in GitHub Actions, and the local proof is
# `dart format`, `flutter analyze` and `flutter test`.

$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$tooling = Join-Path $repoRoot '.tooling'
foreach ($dir in 'appdata', 'localappdata', 'temp', 'home', 'pub-cache') {
    $path = Join-Path $tooling $dir
    if (-not (Test-Path $path)) {
        New-Item -ItemType Directory -Force -Path $path | Out-Null
    }
}

$env:APPDATA = Join-Path $tooling 'appdata'
$env:LOCALAPPDATA = Join-Path $tooling 'localappdata'
$env:TEMP = Join-Path $tooling 'temp'
$env:TMP = $env:TEMP
$env:HOME = Join-Path $tooling 'home'
$env:PUB_CACHE = Join-Path $tooling 'pub-cache'

$flutterBin = 'W:\repos\OTDA\.tmp\flutter-sdk\flutter\bin'
if (-not (Test-Path (Join-Path $flutterBin 'flutter.bat'))) {
    throw "Flutter SDK not found at $flutterBin. Do not download another SDK; see AGENTS.md."
}
if (-not (($env:PATH -split ';') -contains $flutterBin)) {
    $env:PATH = "$flutterBin;$env:PATH"
}

Write-Host 'Meshbase environment ready: Flutter 3.50.3 / Dart 3.14.3, writable paths on W:.'
