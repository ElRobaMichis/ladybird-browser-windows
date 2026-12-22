# Makes <Name>-setup.exe from a package folder of package-windows.ps1, with Inno Setup and ladybird.iss.

param(
    [Parameter(Mandatory)] [string] $PackageDir,
    [Parameter(Mandatory)] [string] $OutDir,
    [Parameter(Mandatory)] [string] $Name,
    [Parameter(Mandatory)] [string] $Version,
    [Parameter(Mandatory)] [string] $Repository,
    [Parameter(Mandatory)] [string] $InnoSetupCompiler,
    [string] $Icon = ''
)

$ErrorActionPreference = 'Stop'

$PackageDir = (Resolve-Path $PackageDir).Path
$OutDir = (Resolve-Path $OutDir).Path
$defines = @(
    "/DPackageDir=$PackageDir"
    "/DAppVersion=$Version"
    # Installed copies are found by this id: changing it would install a second copy instead of upgrading.
    "/DAppId=io.github.$($Repository -replace '[^A-Za-z0-9]', '.').Ladybird"
    "/DPublisher=github.com/$Repository"
    "/DPublisherUrl=https://github.com/$Repository"
    "/DOutputDir=$OutDir"
    "/DOutputName=$Name-setup"
)
if ($Icon) { $defines += "/DSetupIcon=$((Resolve-Path $Icon).Path)" }

& $InnoSetupCompiler /Qp @defines (Join-Path $PSScriptRoot '../installer/ladybird.iss')
if ($LASTEXITCODE -ne 0) { throw "Inno Setup failed with exit code $LASTEXITCODE" }

$setup = Join-Path $OutDir "$Name-setup.exe"
if (-not (Test-Path $setup)) { throw "Inno Setup did not write $setup" }
Write-Host "$setup ($([math]::Round((Get-Item $setup).Length / 1MB, 1)) MB)"
