# Publishes a new JoSport version on GitHub: the app finds it and offers the update to everyone.
#
#   1. Raise "version:" in pubspec.yaml (for example 1.1.0+2 -> 1.2.0+3: both numbers go up).
#   2. Write what changed in release_notes.md (shown in the app's "Nouvelle version" sheet).
#   3. Run from the project root:  powershell -ExecutionPolicy Bypass -File tool/release.ps1
#
# Needs the GitHub CLI logged in with the JospinDev account (gh auth login). The APK must always be signed with the same
# release key (android/key.properties + its keystore): keep copies of both outside the PC, or updates will not install.
$ErrorActionPreference = 'Stop'
if (-not (Test-Path android/key.properties)) { throw 'android/key.properties manquant : publication refusee (APK signe avec la cle debug).' }
$repo = 'JospinDev/JoSport'
# Publish as JospinDev, whatever gh's active account is (the token is only used by this script).
$env:GH_TOKEN = (gh auth token --user JospinDev)
if (-not $env:GH_TOKEN) { throw 'Connecte le compte JospinDev : gh auth login' }

$line = Select-String -Path pubspec.yaml -Pattern '^version:\s*(\S+)' | Select-Object -First 1
$full = $line.Matches[0].Groups[1].Value
$version = $full.Split('+')[0]
$tag = "v$version"
Write-Host "Version $full -> release $tag"

$exists = $false
try { gh release view $tag --repo $repo *> $null; $exists = ($LASTEXITCODE -eq 0) } catch { }
if ($exists) { throw "La release $tag existe deja : augmente la version dans pubspec.yaml." }

flutter build apk --release --target-platform android-arm,android-arm64
if ($LASTEXITCODE -ne 0) { throw 'Echec du build' }

$apk = "build/josport-$version.apk"
Copy-Item build/app/outputs/flutter-apk/app-release.apk $apk -Force

$notes = 'release_notes.md'
if (-not (Test-Path $notes)) { Set-Content -Path $notes -Value "Améliorations et corrections." -Encoding utf8 }
gh release create $tag $apk --repo $repo --title "JoSport $version" --notes-file $notes
if ($LASTEXITCODE -ne 0) { throw 'Echec de la publication' }
Write-Host "Publie : https://github.com/$repo/releases/tag/$tag"
