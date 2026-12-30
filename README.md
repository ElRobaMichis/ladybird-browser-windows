# Ladybird Browser for Windows (unofficial nightly builds)

[![Windows Build](https://github.com/ElRobaMichis/ladybird-browser-windows/actions/workflows/build-windows.yml/badge.svg)](https://github.com/ElRobaMichis/ladybird-browser-windows/actions/workflows/build-windows.yml)

> [!IMPORTANT]
> **Ladybird is now officially available for Windows.** Since version 2026.53.0 you can get it from
> **[ladybird.org/download](https://ladybird.org/download/)**, and it updates itself. Use that version unless you want
> to try the latest changes before they are released. If you installed a build from this repository, see
> [Moving to the official version](#moving-to-the-official-version).

Unofficial, automated Windows x64 builds of the [Ladybird](https://ladybird.org) web browser, compiled every day from
the latest upstream source code with GitHub Actions.

This repository started before there was an official version for Windows, and built Ladybird's alpha releases too.
2026.52.1 was the last one; the earlier releases stay available.

> [!WARNING]
> **These are not official Ladybird releases.** They are not made, endorsed or supported by the Ladybird Browser
> Initiative. Nightly builds have not been tested like a release, so expect crashes and missing features.

## Download

| Channel | Source | Where |
|---|---|---|
| **Alpha** (recommended) | Official Ladybird releases | [ladybird.org/download](https://ladybird.org/download/) |
| **Nightly** (unofficial) | Latest upstream `master` | [Pre-releases of this repository](../../releases) |

**Installer:** download `…-setup.exe` from a release and run it. It installs Ladybird
for your user without administrator rights, or for all users with them, adds it to the Start menu, and can be
uninstalled from Settings > Apps. The installer is not signed, so Windows SmartScreen warns before it runs. Releases
before 2026.50.0, and those from 2026.51.0 to 2026.51.2, only have the portable version.

**Portable:** download the `.zip` file from a release, extract it anywhere and run `bin\Ladybird.exe`. No
installation is needed.

The builds do not update themselves; download a newer release to update. Running a newer installer replaces the
installed version.

### Moving to the official version

1. Uninstall "Ladybird (unofficial build)" from Settings > Apps.
2. Install the official version from [ladybird.org/download](https://ladybird.org/download/).

Do it in that order. Both register with Windows as a browser under the same name, so uninstalling the unofficial build
afterwards can remove the registration of the official one. If that happened, run the official installer again.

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

1. The workflow checks [LadybirdBrowser/ladybird](https://github.com/LadybirdBrowser/ladybird) for new commits on
   `master`.
2. It checks out that exact upstream commit and applies the small Windows fixes in [`patches/`](patches). Each patch
   describes what it changes and why. A fix that upstream releases and `master` need in different forms has a
   directory with one patch per form, and the build uses the one that applies. There are no other changes to the
   source code.
3. It builds it with the same toolchain as Ladybird's own Windows CI: clang-cl, the MSVC libraries, vcpkg for the
   third-party libraries, and the Qt user interface.
4. [`package-windows.ps1`](.github/scripts/package-windows.ps1) packages what upstream's own `cmake --install`
   installs: the browser with the libraries, Qt plugins and runtime it needs. It adds all license files. The
   installer is made from the same files with Inno Setup and [`ladybird.iss`](.github/installer/ladybird.iss), which
   is based on the one that Ladybird's build had until December 2026.
5. [`test-package.ps1`](.github/scripts/test-package.ps1) starts the packaged browser and loads a page with it, then
   installs it, does the same with the installed copy, and uninstalls it. Nothing is published if that fails.
6. The packages are published as a GitHub release with their checksums and attestations.

The workflow runs every day.

The only build options that differ from a default Ladybird build are a portable CPU baseline and a disabled update
check. The update check would offer official releases, which are older than a nightly and install separately.

The package also differs from what upstream installs:

- It includes Mozilla's list of trusted root certificates (`bin\cacert.pem`, from
  [curl.se](https://curl.se/docs/caextract.html)). Ladybird trusts it in addition to the Windows certificate store,
  which often lacks root certificates that Windows only installs on first use.
- It includes the licenses of every bundled library in `licenses\`, and a `README.txt` that says it is unofficial.
- The installer registers itself as "Ladybird (unofficial build)", with an id of its own, so that it is never
  taken for an official Ladybird installer.

## Known issues

- **The taskbar icon looks soft at 100% display scaling.** Ladybird builds the icon of `Ladybird.exe` from its
  macOS icon set, which has no 24×24 image. That is the size Windows uses for the taskbar at 100% scaling, so
  Windows shrinks the 32×32 image instead. These packages keep Ladybird's icon exactly as upstream builds it, so
  this needs to be improved in Ladybird itself. Earlier builds had a much blurrier icon because of a packaging bug
  in this repository, fixed in 2026.50.0.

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
