param(
    [ValidateSet("win-x64", "win-arm64")]
    [string]$Runtime = "win-x64",
    [switch]$SkipTests,
    [switch]$SkipInstaller
)

$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

$project = [xml](Get-Content "src/StillOn.Windows/StillOn.Windows.csproj")
$version = ($project.Project.PropertyGroup | Where-Object { $_.Version } | Select-Object -First 1).Version
if (-not $version) { $version = "1.0.0" }

$buildRoot = Join-Path $PSScriptRoot "build/$Runtime"
$appOut = Join-Path $buildRoot "app"
$helperOut = Join-Path $buildRoot "helper"
$dist = Join-Path $PSScriptRoot "dist"

Write-Host "StillOn $version for $Runtime"

if (-not $SkipTests) {
    dotnet test "StillOn.Windows.sln" -c Release --nologo
    if ($LASTEXITCODE -ne 0) { throw "Tests failed." }
}

Remove-Item $buildRoot -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path $appOut, $helperOut, $dist | Out-Null

dotnet publish "src/StillOn.Windows/StillOn.Windows.csproj" `
    -c Release -r $Runtime --self-contained true `
    -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true `
    -p:DebugType=None -p:DebugSymbols=false `
    -o $appOut
if ($LASTEXITCODE -ne 0) { throw "App publish failed." }

dotnet publish "src/StillOn.Helper/StillOn.Helper.csproj" `
    -c Release -r $Runtime --self-contained true `
    -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true `
    -p:DebugType=None -p:DebugSymbols=false `
    -o $helperOut
if ($LASTEXITCODE -ne 0) { throw "Helper publish failed." }

$appHelper = Join-Path $appOut "helper"
New-Item -ItemType Directory -Force -Path $appHelper | Out-Null
Copy-Item (Join-Path $helperOut "StillOn.Helper.exe") (Join-Path $appHelper "StillOn.Helper.exe") -Force
Copy-Item "THIRD-PARTY-NOTICES.md" (Join-Path $appOut "THIRD-PARTY-NOTICES.md") -Force
Copy-Item "README.md" (Join-Path $appOut "README-Windows.md") -Force
Copy-Item "..\LICENSE" (Join-Path $appOut "LICENSE.txt") -Force

$zip = Join-Path $dist "StillOn-$version-$Runtime.zip"
Remove-Item $zip -ErrorAction SilentlyContinue
Compress-Archive -Path (Join-Path $appOut "*") -DestinationPath $zip -CompressionLevel Optimal

Write-Host "Portable: $zip"

if (-not $SkipInstaller) {
    $iscc = Join-Path ${env:ProgramFiles(x86)} "Inno Setup 6\ISCC.exe"
    if (-not (Test-Path $iscc)) {
        $command = Get-Command iscc.exe -ErrorAction SilentlyContinue
        if ($command) { $iscc = $command.Source }
    }

    if (Test-Path $iscc) {
        $arch = if ($Runtime -eq "win-arm64") { "arm64" } else { "x64compatible" }
        $archTag = if ($Runtime -eq "win-arm64") { "arm64" } else { "x64" }
        & $iscc `
            "/DMyAppVersion=$version" `
            "/DSourceDir=$appOut" `
            "/DAppArch=$arch" `
            "/DArchTag=$archTag" `
            "/DOutputDir=$dist" `
            "installer/StillOn.iss"
        if ($LASTEXITCODE -ne 0) { throw "Installer build failed." }
    } else {
        Write-Warning "Inno Setup 6 not found; installer skipped. The portable ZIP is ready."
    }
}

Write-Host "Done. Artifacts in $dist"
