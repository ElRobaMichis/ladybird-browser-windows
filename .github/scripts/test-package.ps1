# Checks that a package works before it is published: starts the browser from the package folder and, with
# -Installer, installs it, starts the installed browser and uninstalls it again.
#
# This installs and removes Ladybird on the machine it runs on, so it is meant for CI. With -PreviousInstaller, it
# installs that one first, to check that the new one upgrades it.

param(
    [Parameter(Mandatory)] [string] $PackageDir,
    [string] $Installer = '',
    [string] $PreviousInstaller = ''
)

$ErrorActionPreference = 'Stop'

$work = Join-Path ([System.IO.Path]::GetTempPath()) "ladybird-test-$PID"
New-Item -ItemType Directory -Force $work | Out-Null

# Runs the browser without a window and returns the text of a page. A copy that lacks a DLL, a helper or a resource
# exits with an error, hangs, or shows no text.
function Get-PageText([string] $Browser, [string] $Url) {
    $out = Join-Path $work 'stdout.txt'
    $err = Join-Path $work 'stderr.txt'
    $process = Start-Process $Browser -ArgumentList '--headless=text', '--temporary-profile', $Url -PassThru `
        -RedirectStandardOutput $out -RedirectStandardError $err
    $null = $process.Handle   # keeps the exit code readable once the process is gone
    if (-not $process.WaitForExit(60000)) {
        $process.Kill($true)
        Write-Host "Timed out loading $Url"
    } elseif ($process.ExitCode -ne 0) {
        Write-Host ('Exit code {0} (0x{0:X8}) loading {1}' -f $process.ExitCode, $Url)
    }
    Get-Content $err -Tail 15 | ForEach-Object { Write-Host "  stderr: $_" }
    return (Get-Content -Raw $out)
}

function Test-Browser([string] $Dir) {
    $browser = Join-Path $Dir 'bin\ladybird.exe'
    Write-Host "Testing $browser"
    $page = Join-Path $work 'page.html'
    '<!DOCTYPE html><p id=p></p><script>p.textContent = "script says " + 6 * 7</script>' | Set-Content $page
    $url = ([uri] $page).AbsoluteUri

    # HTTPS needs the network process and the certificates. More than one site and try, since either can be down.
    foreach ($check in @(
            @{ Name = 'a local page with JavaScript'; Urls = @($url, $url); Expect = 'script says 42' }
            @{ Name = 'a page over HTTPS'; Urls = 'https://example.com/', 'https://www.iana.org/', 'https://example.com/'; Expect = 'domain' })) {
        $passed = $false
        foreach ($candidate in $check.Urls) {
            if ((Get-PageText $browser $candidate) -match $check.Expect) { $passed = $true; break }
        }
        if (-not $passed) { throw "$browser did not show $($check.Name)" }
        Write-Host "  OK: $($check.Name)"
    }
}

function Invoke-Setup([string] $Exe, [string[]] $Arguments) {
    $process = Start-Process $Exe -ArgumentList $Arguments -PassThru -Wait
    if ($process.ExitCode -ne 0) { throw "$(Split-Path -Leaf $Exe) failed with exit code $($process.ExitCode)" }
}

function Get-Installed {
    Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue |
        Where-Object { $_.PSObject.Properties['DisplayName'] -and $_.DisplayName -like 'Ladybird (unofficial build)*' }
}

try {
    Test-Browser (Resolve-Path $PackageDir).Path

    if ($Installer) {
        if (Get-Installed) { throw 'Ladybird is already installed here; this test would change that copy' }
        $silent = '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/CURRENTUSER'
        $leftover = $null
        if ($PreviousInstaller) {
            Invoke-Setup $PreviousInstaller $silent
            $previous = @(Get-Installed)
            Write-Host "Installed the previous version: $($previous.DisplayVersion)"
            $leftover = Join-Path $previous[0].InstallLocation 'bin\from-previous-version.dll'
            'x' | Set-Content $leftover
        }

        Invoke-Setup $Installer $silent
        $installed = @(Get-Installed)
        if ($installed.Count -ne 1) { throw "Expected one installed copy, found $($installed.Count)" }
        $dir = $installed[0].InstallLocation
        Write-Host "Installed $($installed[0].DisplayName) $($installed[0].DisplayVersion) in $dir"
        if ($PreviousInstaller -and $dir -ne $previous[0].InstallLocation) { throw 'The upgrade went to another folder' }
        if ($leftover -and (Test-Path $leftover)) { throw 'The upgrade kept files of the previous version' }

        $packaged = @(Get-ChildItem -Recurse -File $PackageDir).Count
        $present = @(Get-ChildItem -Recurse -File $dir | Where-Object { $_.Name -notlike 'unins*' }).Count
        if ($present -ne $packaged) { throw "The package has $packaged files, but $present are installed" }
        $command = (Get-Item 'HKCU:\Software\Classes\LadybirdHTML\shell\open\command').GetValue('')
        if ($command -ne "`"${dir}bin\ladybird.exe`" -- `"%1`"") { throw "Links would open with: $command" }
        $shortcut = Join-Path ([Environment]::GetFolderPath('Programs')) 'Ladybird.lnk'
        if (-not (Test-Path $shortcut)) { throw 'There is no Start menu shortcut' }
        Test-Browser $dir

        Invoke-Setup (Join-Path $dir 'unins000.exe') '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART'
        # The uninstaller finishes from a copy of itself, after the process that was started has ended.
        for ($i = 0; $i -lt 30 -and ((Test-Path $dir) -or (Get-Installed)); $i++) { Start-Sleep 1 }
        foreach ($path in $dir, $shortcut, 'HKCU:\Software\Classes\LadybirdHTML', 'HKCU:\Software\Clients\StartMenuInternet\Ladybird') {
            if (Test-Path $path) { throw "Uninstalling left $path behind" }
        }
        if (Get-Installed) { throw 'Uninstalling left the entry in Settings > Apps behind' }
        Write-Host '  OK: installs, starts and uninstalls'
    }
} finally {
    Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue
}
