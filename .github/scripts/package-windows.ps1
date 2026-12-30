# Packages a Ladybird Windows build into a folder and a portable .zip.
#
# The package is what upstream's `cmake --install` installs for the ladybird_Runtime component, which is also what
# upstream packages: the browser and its helpers in bin\, the DLLs from vcpkg, the Qt plugins, the Visual C++ runtime
# and the resources. Upstream has these install rules since release 2026.50.0; older sources cannot be packaged.
#
# This adds:
#   - Mozilla's CA bundle (cacert.pem), which the patched RequestServer trusts next to the Windows store
#   - the license of Ladybird and of every bundled third-party library (Qt and FFmpeg are LGPL)
#   - a README that says that this is an unofficial build
#
# build-installer.ps1 makes the installer from the same folder.

param(
    [Parameter(Mandatory)] [string] $BuildDir,
    [Parameter(Mandatory)] [string] $SourceDir,
    [Parameter(Mandatory)] [string] $OutDir,
    [Parameter(Mandatory)] [string] $Name,
    [Parameter(Mandatory)] [string] $CaBundle,
    [string] $Version = '',
    [string] $UpstreamSha = '',
    [string] $Repository = ''
)

$ErrorActionPreference = 'Stop'

$staging = Join-Path $OutDir $Name
$bin = Join-Path $staging 'bin'
if (Test-Path $staging) { Remove-Item -Recurse -Force $staging }

$vcpkgInstalled = Join-Path $BuildDir 'vcpkg_installed'
$qwindows = Get-ChildItem $vcpkgInstalled -Recurse -Filter 'qwindows.dll' -ErrorAction SilentlyContinue |
    Where-Object { $_.FullName -notmatch '[\\/]debug[\\/]' } | Select-Object -First 1
if (-not $qwindows) { throw "Qt's qwindows.dll was not found under $vcpkgInstalled" }
$tripletDir = $qwindows.Directory.Parent.Parent.Parent.FullName   # <triplet>\Qt6\plugins\platforms\qwindows.dll
Write-Host "vcpkg triplet directory: $tripletDir"

# 1. What upstream installs for the browser.
& cmake --install $BuildDir --config Release --component ladybird_Runtime --prefix $staging
if ($LASTEXITCODE -ne 0) { throw "cmake --install failed with exit code $LASTEXITCODE" }

# 2. Mozilla's CA bundle, next to the network process (RequestServer), where the patched RequestServer looks for it.
Copy-Item $CaBundle (Join-Path $bin 'cacert.pem')

# 3. Licenses: Ladybird's own, and the copyright file vcpkg installs for each library it built.
$licenses = Join-Path $staging 'licenses'
New-Item -ItemType Directory -Force $licenses | Out-Null
Copy-Item (Join-Path $SourceDir 'LICENSE') (Join-Path $licenses 'Ladybird.txt')
$ports = @()
Get-ChildItem (Join-Path $tripletDir 'share') -Directory | ForEach-Object {
    $copyright = Join-Path $_.FullName 'copyright'
    if (Test-Path $copyright) {
        Copy-Item $copyright (Join-Path $licenses "$($_.Name).txt")
        $ports += $_.Name
    }
}
@"
This package bundles third-party libraries built with vcpkg from the manifest (vcpkg.json) and the overlay
ports (Meta/CMake/vcpkg/overlay-ports) of Ladybird at commit ${UpstreamSha}:
https://github.com/LadybirdBrowser/ladybird/tree/$UpstreamSha

Each file in this folder is the license of one of them. Some, such as Qt and FFmpeg, are licensed under the
GNU Lesser General Public License. They are linked dynamically (the .dll files in bin\), so you may replace
them with your own builds. Their source code is available from the upstream projects at the versions that
manifest pins, and on request from the publisher of this package: https://github.com/$Repository/issues

Bundled libraries: $($ports -join ', ')

bin\cacert.pem is Mozilla's list of trusted root certificates, as extracted by the curl project
(https://curl.se/docs/caextract.html). It is licensed under the Mozilla Public License 2.0
(https://www.mozilla.org/MPL/2.0/).
"@ | Set-Content -Encoding utf8 (Join-Path $licenses 'README.txt')

# 4. The README.
$caDate = (Select-String -Path $CaBundle -Pattern '^## Certificate data from Mozilla as of: (.+)$' |
    Select-Object -First 1).Matches.Groups[1].Value

$kind = if ($Version) { "Ladybird $Version alpha" } else { 'Ladybird nightly' }
@"
$kind for Windows x86_64 - UNOFFICIAL BUILD

This is not an official Ladybird release. It is not made, endorsed or supported by the Ladybird Browser
Initiative. The official version for Windows is at https://ladybird.org/download/. This build has not been
tested like a release, so expect crashes and missing features. The publisher below only
builds and packages Ladybird: report problems with the package there, and bugs in the browser to the Ladybird
project (https://github.com/LadybirdBrowser/ladybird/blob/master/CONTRIBUTING.md).

Date:      $(Get-Date -AsUTC -Format 'yyyy-MM-dd')
Commit:    https://github.com/LadybirdBrowser/ladybird/commit/$UpstreamSha
Patches:   https://github.com/$Repository/tree/$(if ($env:GITHUB_SHA) { $env:GITHUB_SHA } else { 'main' })/patches
CA bundle: Mozilla root certificates as of $caDate
Built by:  https://github.com/$Repository

Run bin\Ladybird.exe
"@ | Set-Content -Encoding utf8 (Join-Path $staging 'README.txt')

# 5. Refuse to publish an incomplete package. An entry can list several places where upstream has had a file.
#    test-package.ps1 checks afterwards that the browser starts.
$required = 'ladybird.exe', 'ladybird-render.exe', 'ladybird-net.exe', 'ladybird-driver.exe', 'cacert.pem',
    'plugins\platforms\qwindows.dll|platforms\qwindows.dll', 'vcruntime140.dll'
$missing = $required | Where-Object {
    -not ($_ -split '\|' | Where-Object { Test-Path (Join-Path $bin $_) })
}
if ($missing) {
    Write-Host 'Package contents:'
    Get-ChildItem -Recurse $staging | ForEach-Object { $_.FullName.Substring($staging.Length) }
    throw "Missing from the package: $($missing -join ', ')"
}

Write-Host 'Package contents (top level of bin\):'
Get-ChildItem $bin | Select-Object Name, Length | Format-Table -AutoSize | Out-String -Width 200 | Write-Host

# 6. Zip it, with the versioned folder at the top.
$zip = Join-Path $OutDir "$Name.zip"
if (Test-Path $zip) { Remove-Item $zip }
Push-Location $OutDir
try {
    & 7z a -tzip -mx=7 $zip $Name | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "7z failed with exit code $LASTEXITCODE" }
} finally {
    Pop-Location
}
Get-Item $zip | Select-Object FullName, @{ n = 'SizeMB'; e = { [math]::Round($_.Length / 1MB, 1) } } | Format-List | Out-String | Write-Host
