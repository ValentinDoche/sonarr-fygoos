<div align="center">

<img src="package/ICON_256.PNG" width="96" alt="Sonarr icon">

# Sonarr for FygoOS

[Sonarr](https://sonarr.tv) finds the series you want, downloads new episodes and sorts them into your library. This package installs it on FygoOS (fnOS), without Docker.

[![Release](https://img.shields.io/github/v/release/ValentinDoche/sonarr-fygoos?label=release)](../../releases/latest)
[![Support me on Ko-fi](https://img.shields.io/badge/Ko--fi-Support_me-FF5E5B?logo=kofi&logoColor=white)](https://ko-fi.com/valentindoche/donate)

<img src="docs/screenshots/hero-4.0.20-3.png" width="860" alt="Sonarr running in a FygoOS window">

</div>

## Features

- Opens in a window on the FygoOS desktop, for administrators.
- Closed to your network by default.
- Can be opened to other devices if you want.
- Follows the light or dark theme of FygoOS, when Sonarr's theme is on **Auto** (the default).
- Works on ARM64 and x86-64 NAS, with the same package.
- Keeps its data in a `Sonarr` shared folder, visible in Files.

## Install

You need **FygoOS 1.2.1010 or later** (System Settings → Device Information shows your version).

1. Download `sonarr.fpk` from the [latest release](../../releases/latest).
2. In FygoOS, open **App Center → Manual install** and pick the file. FygoOS shows a warning because the package is not signed.
3. In **App Settings**, give Sonarr access to your series library and download folders.
4. Open **Sonarr** from the desktop and set up a login.

<table>
  <tr>
    <td width="50%"><img src="docs/screenshots/install-4.0.20-3.png" alt="Install form"></td>
    <td width="50%"><img src="docs/screenshots/app-center-4.0.20-3.png" alt="Sonarr in the App Center"></td>
  </tr>
  <tr>
    <td align="center"><sub>Install form</sub></td>
    <td align="center"><sub>Sonarr in the App Center</sub></td>
  </tr>
</table>

## Who can open Sonarr

After the install, only FygoOS administrators can open Sonarr, from the desktop. Nothing is open on your network.

To open it from other devices, turn on **External access** in **App Settings → Settings → Edit**. Then go to `http://<NAS IP>:8989`, for example `http://192.168.1.20:8989`, and sign in to Sonarr.

| | External access off | External access on |
|---|---|---|
| FygoOS desktop | Yes | Yes |
| Other apps on the NAS, at `http://127.0.0.1:8989` | Yes | Yes |
| Other devices on your network | No | Yes |

<table>
  <tr>
    <td width="50%"><img src="docs/screenshots/settings-4.0.20-3.png" alt="External access and port"></td>
    <td width="50%"><img src="docs/screenshots/settings-general-4.0.20-3.png" alt="Address in FygoOS, no port"></td>
  </tr>
  <tr>
    <td align="center"><sub>External access and port</sub></td>
    <td align="center"><sub>Address in FygoOS, no port</sub></td>
  </tr>
</table>

### Other settings

You find these in **App Settings → Settings → Edit** too:

- **Port**: 8989 by default. Change it if another app already uses it.
- **Desktop icon opens**: a FygoOS window, or a new browser tab. The tab only works with External access on.

### Connecting Prowlarr

In Prowlarr, open **Settings → Apps**, add Sonarr and enter `http://127.0.0.1:8989` as **Sonarr Server**.

### Security

- Port 8989 uses HTTP, without encryption. To use Sonarr from the internet, put a reverse proxy with HTTPS in front of it.
- The FygoOS window shares its address with FygoOS, so a security flaw in Sonarr could reach your FygoOS session. Sonarr also shows content from other sites (indexers, series information). The package blocks injected scripts to reduce this risk. Opening Sonarr in a new browser tab avoids it.
- The `Sonarr` shared folder contains Sonarr's API key and database. Only share it with people you trust.

## Updates

Install the new `.fpk` over the old one: your data stays. Sonarr's own updater is turned off. This repository checks for new Sonarr versions every 8 hours.

## For developers

### Build

You need Go, Python 3, curl and [fnpack](https://developer.fnnas.com/docs/cli/fnpack/).

```bash
FNPACK=/path/to/fnpack ./build.sh
```

The result is `dist/sonarr.fpk`. The script downloads the official Sonarr version set in `build.sh` (`SONARR_VERSION`), checks it and adds the gateway.

### How it works

Two programs run on the NAS:

1. **Sonarr**, on port 48989. This port only answers on the NAS itself, even with External access on.
2. **The gateway** ([gateway-fygoos](https://github.com/ValentinDoche/gateway-fygoos)), which receives the visits from the FygoOS window and from the Sonarr port, and passes them to Sonarr.

FygoOS serves the app under `/app/sonarr`, which is set as Sonarr's URL base. On port 8989, the gateway adds `/app/sonarr` by itself.

| Path | Content |
|---|---|
| `package/` | What FygoOS installs: app details, start and stop scripts, settings forms, icons. |
| `src/go.mod` | The gateway version. |
| `tests/integration.sh` | Installs and runs the package, then checks it. |
| `tools/` | Scripts used by `build.sh`. |

## Credits

[Sonarr](https://github.com/Sonarr/Sonarr) is made by the Sonarr team (GPL-3.0 license), and so is the icon. This package contains the unmodified official release; its source code is at https://github.com/Sonarr/Sonarr. This repository only adds what FygoOS needs.
