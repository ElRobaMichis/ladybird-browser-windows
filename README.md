# Ladybird Browser for Windows (unofficial builds)

[![Windows Build](https://github.com/ElRobaMichis/ladybird-browser-windows/actions/workflows/build-windows.yml/badge.svg)](https://github.com/ElRobaMichis/ladybird-browser-windows/actions/workflows/build-windows.yml)
[![Latest release](https://img.shields.io/github/v/release/ElRobaMichis/ladybird-browser-windows?label=download)](https://github.com/ElRobaMichis/ladybird-browser-windows/releases/latest)

Unofficial, automated Windows x64 builds of the [Ladybird](https://ladybird.org) web browser, compiled from the
upstream source code with GitHub Actions.

The official Ladybird alpha is available for macOS and Linux only. Ladybird's source code already contains an
experimental native Windows port, and this repository builds it, so you can try Ladybird on Windows 10 and 11 without
setting up a build environment.

> [!WARNING]
> **These are not official Ladybird releases.** They are not made, endorsed or supported by the Ladybird Browser
> Initiative. Ladybird does not support Windows yet, so expect crashes and missing features.

## Download

| Channel | Source | Where |
|---|---|---|
| **Alpha** (recommended) | Official Ladybird release tags | [Latest release](../../releases/latest) |
| **Nightly** | Latest upstream `master` | [Pre-releases](../../releases) (only the newest one is kept) |

**Installer** (releases from 2026.50.0 on): download `…-setup.exe` from a release and run it. It installs Ladybird
for your user without administrator rights, or for all users with them, adds it to the Start menu, and can be
uninstalled from Settings > Apps. The installer is not signed, so Windows SmartScreen warns before it runs.

**Portable:** download the `.zip` file from a release, extract it anywhere and run `bin\Ladybird.exe`. No
installation is needed.

The builds do not update themselves; download a newer release to update. Running a newer installer replaces the
installed version.

## Verifying a download

Every release links to the workflow run that built it, and ships with:

- `SHA256SUMS.txt`, the checksums of the packages.
- A signed [build provenance attestation](https://docs.github.com/actions/security-for-github-actions/using-artifact-attestations),
  which proves the file was produced by this repository's workflow on GitHub's servers:

  ```
  gh attestation verify <file> --repo ElRobaMichis/ladybird-browser-windows
  ```

## How the builds are made

Everything happens in public, in [`.github/workflows/build-windows.yml`](.github/workflows/build-windows.yml):

1. The workflow checks [LadybirdBrowser/ladybird](https://github.com/LadybirdBrowser/ladybird) for a new release,
   or for new commits on `master`.
2. It checks out that exact upstream commit and applies the small Windows fixes in [`patches/`](patches). Each patch
   describes what it changes and why. A fix that upstream releases and `master` need in different forms has a
   directory with one patch per form, and the build uses the one that applies. There are no other changes to the
   source code.
3. It builds it with the same toolchain as Ladybird's own Windows CI: clang-cl, the MSVC libraries, vcpkg for the
   third-party libraries, and the Qt user interface.
4. [`package-windows.ps1`](.github/scripts/package-windows.ps1) packages the browser with the libraries, Qt plugins
   and runtime it needs, plus all license files. For sources from 2026.50.0 on, that is what upstream's own
   `cmake --install` installs, and the installer is made with upstream's CPack and Inno Setup configuration. Older
   sources cannot run from what they install, so for them the script packages the build tree instead.
5. The packages are published as a GitHub release with their checksums and attestations.

The workflow runs every day. It builds a new upstream release as soon as one is published, and a nightly otherwise.

The only build options that differ from a default Ladybird build are a portable CPU baseline and a disabled update
check. The update check would point to official releases, which have no Windows version.

The package also differs from what upstream installs:

- It includes Mozilla's list of trusted root certificates (`bin\cacert.pem`, from
  [curl.se](https://curl.se/docs/caextract.html)). Ladybird trusts it in addition to the Windows certificate store,
  which often lacks root certificates that Windows only installs on first use.
- It includes the licenses of every bundled library in `licenses\`, and a `README.txt` that says it is unofficial.
- The installer registers itself as "Ladybird (unofficial build)", with an id of its own, so that it is never
  taken for an official Ladybird installer.
- For releases older than 2026.50.0, which upstream did not prepare for Windows yet, the package also marks its
  programs as Windows GUI applications, so that no console windows open, and embeds the icon that newer upstream
  versions have ([`set-exe-icon.ps1`](.github/scripts/set-exe-icon.ps1)).

## Known issues

- **The taskbar icon looks soft at 100% display scaling.** Ladybird builds the icon of `Ladybird.exe` from its
  macOS icon set, which has no 24×24 image. That is the size Windows uses for the taskbar at 100% scaling, so
  Windows shrinks the 32×32 image instead. These packages keep Ladybird's icon exactly as upstream builds it, so
  this needs to be improved in Ladybird itself. Earlier builds had a much blurrier icon because of a packaging bug
  in this repository; that is fixed since the current 2026.50.0 release.

## Reporting problems

This repository only builds and packages Ladybird. It does not develop the browser, so it does not fix bugs in it or
add features to it.

- **Problems with the package**, such as a download that does not verify, a missing file, or a browser that does not
  start at all: open an [issue here](../../issues).
- **Bugs in the browser and feature requests** belong to the Ladybird project. Before reporting one, read its
  [contributing guidelines](https://github.com/LadybirdBrowser/ladybird/blob/master/CONTRIBUTING.md), check that it
  also happens in an official build or a build of your own, and say that you found it in this unofficial package.

## Building it yourself

Follow Ladybird's [build instructions](https://github.com/LadybirdBrowser/ladybird/blob/master/Documentation/BuildInstructionsLadybird.md#windows).
The workflow in this repository is a working, step-by-step reference for a native Windows build.

## License and trademarks

- The scripts and workflows in this repository are licensed under the [MIT License](LICENSE).
- Ladybird is licensed under the [BSD 2-Clause License](https://github.com/LadybirdBrowser/ladybird/blob/master/LICENSE).
  Each package contains a `licenses` folder with the licenses of Ladybird and of every bundled library. Some of these
  libraries, such as Qt and FFmpeg, are licensed under the LGPL and are dynamically linked.
- The Ladybird name and logo are trademarks of the Ladybird Browser Initiative. These builds follow its
  [trademark policy](https://ladybird.org/trademark/) for third-party builds: they state who made them and that they
  are not official releases.
