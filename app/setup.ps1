# One-time setup for the eFundaSA Flutter app. Run from PowerShell:
#   cd C:\eFundaSA\efundasa\app
#   powershell -ExecutionPolicy Bypass -File .\setup.ps1
#
# It adds the platform folders (android, ios, web, windows, macos, linux) around the
# existing lib/ code WITHOUT overwriting it, then installs the Firebase packages.

$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

Write-Host '1/4 Creating platform folders (existing files are kept)...' -ForegroundColor Cyan
flutter create --project-name efundasa --org com.efundasa --platforms android,ios,web,windows,macos,linux .

# The template's sample test refers to the counter demo app, which we don't have.
Remove-Item -ErrorAction SilentlyContinue test\widget_test.dart

Write-Host '2/4 Adding Firebase packages (latest compatible versions)...' -ForegroundColor Cyan
flutter pub add firebase_core firebase_auth cloud_firestore cloud_functions firebase_storage file_picker url_launcher flutter_markdown_plus pdfrx media_kit media_kit_video media_kit_libs_video path_provider http file_saver

Write-Host '3/4 Checking the code...' -ForegroundColor Cyan
flutter analyze

Write-Host '4/4 Running unit tests...' -ForegroundColor Cyan
flutter test

Write-Host 'Done. See README.md for how to run against the emulators.' -ForegroundColor Green
