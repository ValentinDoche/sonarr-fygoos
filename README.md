<div align="center">

<img src="package/ICON_256.PNG" width="96" alt="Sonarr icon">

# Sonarr for FygoOS

[Sonarr](https://sonarr.tv) finds new episodes of your series with an indexer, sends them to a download client and sorts them into your library. This package installs it on FygoOS (fnOS), without Docker.

[![Release](https://img.shields.io/github/v/release/ValentinDoche/sonarr-fygoos?label=release)](../../releases/latest)
[![Support me on Ko-fi](https://img.shields.io/badge/Ko--fi-Support_me-2EA44F?logo=kofi&logoColor=white)](https://ko-fi.com/valentindoche/donate)

<img src="docs/screenshots/hero-4.0.20-6.png" width="860" alt="Sonarr running in a FygoOS window">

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

Sonarr does not download anything by itself. You also need:

- a download client, for example [qBittorrent](https://github.com/ValentinDoche/qbittorrent-fygoos);
- at least one indexer, a site where Sonarr searches for episodes. [Prowlarr](https://github.com/ValentinDoche/prowlarr-fygoos) manages your indexers in one place.

Then:

1. Download `sonarr.fpk` (about 200 MB) from the [latest release](../../releases/latest).
2. In FygoOS, open **App Center → Manual Install**, select **Upload from Computer**, pick the file and accept the warning, shown because the package is not signed.
3. In the install form, keep the default values and select **Next**.
4. In **System Settings → Apps → Sonarr**, open **Accessible files** and give Sonarr access to your TV and download folders.
5. Open **Sonarr** from the desktop and set up a login, then add your TV folder in **Settings → Media Management** and your download client in **Settings → Download Clients**.

<table>
  <tr>
    <td width="50%"><img src="docs/screenshots/install-4.0.20-6.png" alt="Install form"></td>
    <td width="50%"><img src="docs/screenshots/app-center-4.0.20-6.png" alt="Sonarr in the App Center"></td>
  </tr>
  <tr>
    <td align="center"><sub>Install form</sub></td>
    <td align="center"><sub>Sonarr in the App Center</sub></td>
  </tr>
</table>

## Who can open Sonarr

After the install, only FygoOS administrators can open Sonarr, from the desktop. Nothing is open on your network.

To open it from other devices:

1. Set up your Sonarr login first, if you have not done it yet.
2. In **System Settings → Apps → Sonarr**, open **Settings**, select **Edit**, turn on **External access** and save.
3. On the other device, go to `http://<NAS IP>:8989`, for example `http://192.168.1.20:8989`, and sign in to Sonarr.

| | External access off | External access on |
|---|---|---|
| FygoOS desktop | Yes | Yes |
| Other apps on the NAS (not in Docker), at `http://127.0.0.1:8989` | Yes | Yes |
| Other devices on your network | No | Yes |

<table>
  <tr>
    <td width="50%"><img src="docs/screenshots/settings-4.0.20-6.png" alt="External access and port"></td>
    <td width="50%"><img src="docs/screenshots/settings-general-4.0.20-6.png" alt="Address in FygoOS, no port"></td>
  </tr>
  <tr>
    <td align="center"><sub>External access and port</sub></td>
    <td align="center"><sub>Address in FygoOS, no port</sub></td>
  </tr>
</table>

### Changing the port

If another app already uses port 8989, open **Settings** in **System Settings → Apps → Sonarr**, select **Edit**, enter another port and save.

### Connecting Prowlarr

In Prowlarr, open **Settings → Apps**, add Sonarr and fill in these fields:

| Field | Value |
|---|---|
| Prowlarr Server | `http://127.0.0.1:9696` |
| Sonarr Server | `http://127.0.0.1:8989` |
| API Key | The one shown in Sonarr, in **Settings → General** |

These are the default ports. Use yours if you changed them.

If Prowlarr runs in Docker, turn on **External access** for Sonarr and use the IP of your NAS instead of `127.0.0.1`, for example `http://192.168.1.20:8989`.

### Security

- Port 8989 uses HTTP, without encryption. To use Sonarr from the internet, put a reverse proxy with HTTPS in front of it.
- The FygoOS window shares its address with FygoOS, so a security flaw in Sonarr could reach your FygoOS session. Sonarr also shows content from other sites (indexers, series information). The package blocks injected scripts to reduce this risk.
- The `Sonarr` shared folder contains Sonarr's API key and database. Only share it with people you trust.

## Updates

Updates are not automatic. Download the new `sonarr.fpk` from the [latest release](../../releases/latest) and install it the same way, over the old one: your data stays. Sonarr's own updater is turned off.

To be told about new versions, choose **Watch → Custom → Releases** at the top of this page on GitHub.

## Uninstall

In **App Center → Installed → Sonarr**, open the menu next to **Open** and choose **Uninstall**. FygoOS asks what to do with Sonarr's data:

- **Keep it for a future reinstall** (the default): nothing is deleted from the `Sonarr` shared folder.
- **Delete it**: empties the `Sonarr` shared folder, with your settings, database, backups and any file you put in it. This cannot be undone.

Episodes in other folders are kept in both cases.

## Help

- For a problem with this package (install, access, updates), [open an issue](../../issues) with your FygoOS version and your NAS model.
- For Sonarr itself, see the [Sonarr documentation](https://wiki.servarr.com/sonarr).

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

Sonarr's URL base is `/app/sonarr`, the path FygoOS uses for its window. On port 8989:

- **Prowlarr and other apps** do not need this path: enter `http://127.0.0.1:8989`. The gateway adds `/app/sonarr` to the requests it passes to Sonarr, so `/ping` and `/api/v3/...` answer as they are.
- **In a browser**, once you have set up a login, `http://<NAS IP>:8989` redirects to Sonarr's login page, and the address bar then shows `/app/sonarr/...` after the port. This is normal.

A GitHub workflow checks for new Sonarr versions several times a day and opens an issue for the maintainer.

| Path | Content |
|---|---|
| `package/` | What FygoOS installs: app details, start and stop scripts, settings forms, icons. |
| `src/go.mod` | The gateway version. |
| `tests/integration.sh` | Installs and runs the package, then checks it. |
| `tools/` | Scripts used by `build.sh`. |

## Credits

[Sonarr](https://github.com/Sonarr/Sonarr) is made by the Sonarr team (GPL-3.0 license), and so is the icon. This package contains the unmodified official release; its source code is at https://github.com/Sonarr/Sonarr. This repository only adds what FygoOS needs.
