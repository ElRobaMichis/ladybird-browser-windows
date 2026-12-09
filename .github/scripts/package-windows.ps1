# Packages a Ladybird Windows build tree into a portable .zip and, where upstream supports it, an installer.
#
# Since December 2026 (release 2026.50.0), upstream installs everything the browser needs on Windows with
# `cmake --install`: the browser and its helpers in bin\, the DLLs from vcpkg, the Qt plugins, the Visual C++
# runtime and the resources. It also builds the browser as a GUI application with an icon, starts the helpers
# without a console, and packages an installer with CPack and Inno Setup. For such a source, this packages
# what `cmake --install` installs for the ladybird_Runtime component.
#
# Older sources cannot run from what `cmake --install` installs, so for them this packages the build tree
# layout (bin\ + share\), which is the one `ladybird.py run` uses, and adds what upstream did not have yet:
#   - the DLLs vcpkg built (Qt, Skia, ICU, ...)
#   - the Qt plugins (platforms\qwindows.dll, styles, image formats, ...)
#   - the MSVC runtime, so it runs without the Visual C++ Redistributable
#   - the Windows GUI subsystem for every executable, so that no console windows open
#   - an icon in Ladybird.exe
#
# Both kinds of package also get:
#   - Mozilla's CA bundle (cacert.pem), which the patched RequestServer trusts next to the Windows store
#   - the license of Ladybird and of every bundled third-party library (Qt and FFmpeg are LGPL)
#   - a README that says that this is an unofficial build
#
# With -InnoSetupCompiler, a source that upstream can package as an installer also gets <Name>-setup.exe, made
# with upstream's CPack configuration plus the files above.

param(
    [Parameter(Mandatory)] [string] $BuildDir,
    [Parameter(Mandatory)] [string] $SourceDir,
    [Parameter(Mandatory)] [string] $OutDir,
    [Parameter(Mandatory)] [string] $Name,
    [Parameter(Mandatory)] [string] $CaBundle,
    [string] $Version = '',
    [string] $UpstreamSha = '',
    [string] $Repository = '',
    [string] $InnoSetupCompiler = ''
)

$ErrorActionPreference = 'Stop'

$staging = Join-Path $OutDir $Name
$bin = Join-Path $staging 'bin'
if (Test-Path $staging) { Remove-Item -Recurse -Force $staging }

# The installer configuration came with the install rules that make a runnable tree on Windows.
$upstreamPackaging = Test-Path (Join-Path $SourceDir 'Meta/CMake/innosetup_remove_previous_version.iss')

$vcpkgInstalled = Join-Path $BuildDir 'vcpkg_installed'
$qwindows = Get-ChildItem $vcpkgInstalled -Recurse -Filter 'qwindows.dll' -ErrorAction SilentlyContinue |
    Where-Object { $_.FullName -notmatch '[\\/]debug[\\/]' } | Select-Object -First 1
if (-not $qwindows) { throw "Qt's qwindows.dll was not found under $vcpkgInstalled" }
$pluginsDir = $qwindows.Directory.Parent.FullName                 # ...\<triplet>\Qt6\plugins
$tripletDir = $qwindows.Directory.Parent.Parent.Parent.FullName   # ...\<triplet>
Write-Host "vcpkg triplet directory: $tripletDir"

if ($upstreamPackaging) {
    # 1. What upstream installs for the browser.
    Write-Host 'Packaging what `cmake --install` installs for the ladybird_Runtime component'
    & cmake --install $BuildDir --config Release --component ladybird_Runtime --prefix $staging
    if ($LASTEXITCODE -ne 0) { throw "cmake --install failed with exit code $LASTEXITCODE" }
} else {
    Write-Host 'Packaging the build tree: this source cannot run from what `cmake --install` installs'
    New-Item -ItemType Directory -Force $bin | Out-Null

    # 1. The browser, its helper processes and the Ladybird libraries.
    $buildBin = Join-Path $BuildDir 'bin'
    Get-ChildItem $buildBin -File | Where-Object { $_.Extension -in '.exe', '.dll' } |
        Copy-Item -Destination $bin
    # Helper processes, in case a layout puts them in libexec\. Windows looks up DLLs next to the executable,
    # so they go to bin\ with everything else.
    $buildLibexec = Join-Path $BuildDir 'libexec'
    if (Test-Path $buildLibexec) {
        Get-ChildItem $buildLibexec -File -Filter '*.exe' | Copy-Item -Destination $bin -Force
    }

    # 2. Resources (fonts, icons, themes, internal pages, PDF.js).
    $share = Join-Path $BuildDir 'share'
    if (Test-Path $share) { Copy-Item -Recurse $share (Join-Path $staging 'share') }

    # 3. The vcpkg DLLs. Release ones only: the debug tree lives under debug\bin.
    Get-ChildItem (Join-Path $tripletDir 'bin') -File -Filter '*.dll' | ForEach-Object {
        $dest = Join-Path $bin $_.Name
        if (-not (Test-Path $dest)) { Copy-Item $_.FullName $dest }
    }

    # 4. Qt plugins. Qt searches <application dir>\<plugin type>\ without any qt.conf.
    foreach ($type in 'platforms', 'styles', 'imageformats', 'iconengines', 'tls', 'networkinformation', 'position', 'generic') {
        $src = Join-Path $pluginsDir $type
        if (Test-Path $src) {
            $dest = Join-Path $bin $type
            New-Item -ItemType Directory -Force $dest | Out-Null
            Get-ChildItem $src -File -Filter '*.dll' | Copy-Item -Destination $dest
        }
    }

    # 5. The MSVC runtime (app-local deployment), from the Visual Studio environment set by msvc-dev-cmd.
    if ($env:VCToolsRedistDir) {
        $crt = Get-ChildItem (Join-Path $env:VCToolsRedistDir 'x64') -Directory -Filter 'Microsoft.VC*.CRT' |
            Select-Object -First 1
        if ($crt) {
            Get-ChildItem $crt.FullName -File -Filter '*.dll' | ForEach-Object {
                $dest = Join-Path $bin $_.Name
                if (-not (Test-Path $dest)) { Copy-Item $_.FullName $dest }
            }
        }
    } else {
        Write-Warning 'VCToolsRedistDir is not set; the MSVC runtime is not bundled'
    }

    # 6. No console windows. These sources link the browser and its helpers as console programs, so the browser
    #    opens a console that closes it when closed. Marking them as GUI programs changes only the subsystem
    #    field of the PE header; upstream does the same for its other GUI targets (WIN32_EXECUTABLE with
    #    /ENTRY:mainCRTStartup), so the entry point stays main().
    function Get-PeSubsystem([string] $Path) {
        $bytes = [System.IO.File]::ReadAllBytes($Path)
        $peOffset = [BitConverter]::ToInt32($bytes, 0x3C)
        # PE signature (4 bytes), COFF header (20 bytes), then the Subsystem field at offset 68 of the optional header.
        return [BitConverter]::ToUInt16($bytes, $peOffset + 4 + 20 + 68)
    }
    foreach ($exe in Get-ChildItem $bin -File -Filter '*.exe') {
        & editbin /nologo /SUBSYSTEM:WINDOWS $exe.FullName
        if ($LASTEXITCODE -ne 0) { throw "editbin failed on $($exe.Name) with exit code $LASTEXITCODE" }
        $subsystem = Get-PeSubsystem $exe.FullName
        if ($subsystem -ne 2) { throw "$($exe.Name) still has PE subsystem $subsystem, not 2 (Windows GUI)" }
        Write-Host "$($exe.Name): Windows GUI subsystem"
    }

    # 7. An icon in Ladybird.exe, for pinned taskbar items, Explorer and Task Manager: these sources have none.
    #    These are the images that upstream packs into its own Windows icon.
    $iconset = Join-Path $SourceDir 'UI/Icons/macos/app_icon.iconset'
    & (Join-Path $PSScriptRoot 'set-exe-icon.ps1') -Exe (Join-Path $bin 'Ladybird.exe') `
        -Images ('icon_16x16', 'icon_32x32', 'icon_32x32@2x', 'icon_128x128', 'icon_256x256' |
            ForEach-Object { Join-Path $iconset "$_.png" })
}

# 8. Mozilla's CA bundle, next to the network process (RequestServer), where the patched RequestServer looks for it.
#    The files that this package adds to what upstream installs are kept apart, so that the installer can add them too.
$extras = Join-Path $OutDir "$Name-extras"
if (Test-Path $extras) { Remove-Item -Recurse -Force $extras }
New-Item -ItemType Directory -Force (Join-Path $extras 'bin') | Out-Null
Copy-Item $CaBundle (Join-Path $extras 'bin/cacert.pem')

# 9. Licenses: Ladybird's own, and the copyright file vcpkg installs for each library it built.
$licenses = Join-Path $extras 'licenses'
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

$caDate = (Select-String -Path $CaBundle -Pattern '^## Certificate data from Mozilla as of: (.+)$' |
    Select-Object -First 1).Matches.Groups[1].Value

$kind = if ($Version) { "Ladybird $Version alpha" } else { 'Ladybird nightly' }
@"
$kind for Windows x86_64 - UNOFFICIAL BUILD

This is not an official Ladybird release. It is not made, endorsed or supported by the Ladybird Browser
Initiative. Ladybird does not support Windows yet, so expect crashes and missing features. The publisher below
only builds and packages Ladybird: report problems with the package there, and bugs in the browser to the
Ladybird project (https://github.com/LadybirdBrowser/ladybird/blob/master/CONTRIBUTING.md).

Date:      $(Get-Date -AsUTC -Format 'yyyy-MM-dd')
Commit:    https://github.com/LadybirdBrowser/ladybird/commit/$UpstreamSha
Patches:   https://github.com/$Repository/tree/$(if ($env:GITHUB_SHA) { $env:GITHUB_SHA } else { 'main' })/patches
CA bundle: Mozilla root certificates as of $caDate
Built by:  https://github.com/$Repository

Run bin\Ladybird.exe
"@ | Set-Content -Encoding utf8 (Join-Path $extras 'README.txt')

Copy-Item -Recurse -Force (Join-Path $extras '*') $staging

# 10. Refuse to publish a package that cannot start.
#    Each entry lists the names a file has had: upstream renamed its helper processes with a ladybird- prefix
#    (WebContent is ladybird-render, RequestServer is ladybird-net), and older releases use the old names.
$required = 'Ladybird.exe', 'WebContent.exe|ladybird-render.exe', 'RequestServer.exe|ladybird-net.exe',
    'platforms\qwindows.dll', 'cacert.pem'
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

# 11. Zip it, with the versioned folder at the top.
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

# 12. The installer, made by upstream's CPack configuration. Two things are changed on top of it:
#     - It also installs the files that this package adds (step 8 and 9), through an extra Inno Setup script.
#     - It has an application id and name of its own, so that it is never taken for an official Ladybird installer:
#       an official one would otherwise upgrade or uninstall this build as if it were its own, and the other way round.
if (-not $upstreamPackaging -or -not $InnoSetupCompiler) {
    Write-Host 'No installer: this source has no installer configuration, or no Inno Setup compiler was given'
    return
}

$cpackDir = Join-Path $OutDir "$Name-cpack"
if (Test-Path $cpackDir) { Remove-Item -Recurse -Force $cpackDir }
New-Item -ItemType Directory -Force $cpackDir | Out-Null

$extrasScript = Join-Path $cpackDir 'unofficial-build-files.iss'
@"
[InstallDelete]
Type: filesandordirs; Name: "{app}\licenses"

[Files]
Source: "$extras\bin\cacert.pem"; DestDir: "{app}\bin"; Flags: ignoreversion
Source: "$extras\licenses\*"; DestDir: "{app}\licenses"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "$extras\README.txt"; DestDir: "{app}"; Flags: ignoreversion
"@ | Set-Content -Encoding utf8 $extrasScript

$upstreamConfig = (Join-Path $SourceDir 'Meta/CMake/cpack_project_config.cmake') -replace '\\', '/'
$projectConfig = Join-Path $cpackDir 'cpack_project_config.cmake'
@"
include("$upstreamConfig")
if (CPACK_GENERATOR STREQUAL "INNOSETUP")
    list(APPEND CPACK_INNOSETUP_EXTRA_SCRIPTS "$($extrasScript -replace '\\', '/')")
    set(CPACK_INNOSETUP_SETUP_AppId "io.github.$($Repository -replace '[^A-Za-z0-9]', '.').Ladybird")
    set(CPACK_PACKAGE_NAME "Ladybird (unofficial build)")
    set(CPACK_PACKAGE_INSTALL_DIRECTORY "Ladybird (unofficial build)")
endif()
"@ | Set-Content -Encoding utf8 $projectConfig

& cpack --config (Join-Path $BuildDir 'CPackConfig.cmake') -G INNOSETUP -B $cpackDir `
    -D "CPACK_PROJECT_CONFIG_FILE=$($projectConfig -replace '\\', '/')" `
    -D "CPACK_INNOSETUP_EXECUTABLE=$($InnoSetupCompiler -replace '\\', '/')" `
    -D "CPACK_PACKAGE_FILE_NAME=$Name-setup"
if ($LASTEXITCODE -ne 0) { throw "cpack failed with exit code $LASTEXITCODE" }

$setup = Join-Path $cpackDir "$Name-setup.exe"
if (-not (Test-Path $setup)) { throw "cpack did not write $setup" }
Move-Item -Force $setup (Join-Path $OutDir "$Name-setup.exe")
Get-Item (Join-Path $OutDir "$Name-setup.exe") |
    Select-Object FullName, @{ n = 'SizeMB'; e = { [math]::Round($_.Length / 1MB, 1) } } | Format-List | Out-String | Write-Host
