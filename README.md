<div align="center">

<img src="package/ICON_256.PNG" width="96" alt="Sonarr icon">

# Sonarr for FygoOS

[Sonarr](https://sonarr.tv), the TV show PVR, packaged natively for the FygoOS (fnOS) App Center.

[![Release](https://img.shields.io/github/v/release/ValentinDoche/sonarr-fygoos?include_prereleases&label=release)](../../releases/latest)

</div>

## Features

- **Opens in a FygoOS window** through the system gateway: no port to open, FygoOS login required, then Sonarr's own login.
- **API for other apps on the NAS** at `http://127.0.0.1:<port>`, always on.
- **Optional external access** on the same port, for other devices, remote access or a reverse proxy, and the choice to open the desktop icon in a FygoOS window or a new browser tab. Changes apply within 5 seconds.
- **No Docker**: the official Sonarr release plus the shared FygoOS gateway. One package per architecture (ARM64, x86-64).
- **Follows the FygoOS theme** when Sonarr's theme is on **Auto** (the default).
- **Data in a `Sonarr` shared folder**, visible in Files.
- **Updates through the package**: Sonarr's built-in updater is replaced by the App Center. New Sonarr releases are detected automatically and shipped as new packages.
- **Admin-only** desktop entry.

## Install

1. Download `sonarr-arm64.fpk` or `sonarr-x86.fpk` from the [latest release](../../releases/latest), or [build it](#build).
2. In FygoOS, open **App Center → Manual install** and pick the file. The package is unsigned, so FygoOS shows a warning.
3. In **App Settings**, give Sonarr access to your TV library and download folders.
4. Open **Sonarr** from the desktop and set up a login.

## Port and external access

The desktop window uses the FygoOS gateway at `/app/sonarr/`, so it needs no port. Sonarr also has a port (default 8989), set in **App Settings → Settings → Edit**:

- **External access off**: the port only answers on the NAS itself. Other apps on the NAS (Prowlarr, Jellyseerr…) can use Sonarr at `http://127.0.0.1:<port>/app/sonarr`.
- **External access on**: other devices, remote access or a reverse proxy can reach Sonarr on the port. You can then choose whether the desktop icon opens a FygoOS window or a new browser tab.

Sonarr's URL base is `/app/sonarr`; requests without it get it added, so `http://<NAS IP>:<port>/` works too.

### Security

- The FygoOS window runs on the FygoOS origin: a flaw in Sonarr's web UI could act with your FygoOS session. Sonarr shows third-party content (indexer and metadata results), so a separate origin is safer: turn on External access and open Sonarr in a new browser tab, or use a reverse proxy on its own subdomain with HTTPS. The gateway also enforces a Content-Security-Policy that blocks injected scripts, which reduces but does not remove the risk.
- The new browser tab is plain HTTP. Beyond your LAN, put HTTPS in front with a reverse proxy.
- Sonarr's `config.xml` (with its API key) and database are in the `Sonarr` shared folder: anyone who can open that folder in Files can read them.

## Updates

Sonarr normally updates itself. Here the package sets the update mechanism to external, so Sonarr shows that updates come from the App Center. A GitHub workflow checks for new Sonarr releases every 8 hours and opens an issue when one is out.

## Build

Requirements: Go, Python 3, curl and [fnpack](https://developer.fnnas.com/docs/cli/fnpack/).

```bash
FNPACK=/path/to/fnpack ./build.sh
```

The script downloads the Sonarr release set in `build.sh` (`SONARR_VERSION`; the manifest holds its first three parts, as fnpack requires), checks each archive against the SHA-256 published by GitHub, compiles the gateway and packs `dist/sonarr-arm64.fpk` and `dist/sonarr-x86.fpk` (unsigned, for local install).

## How it works

Sonarr can't listen on a Unix socket, which the FygoOS gateway needs. So Sonarr listens on `127.0.0.1:48989` with URL base `/app/sonarr`, and the shared gateway ([gateway-fygoos](https://github.com/ValentinDoche/gateway-fygoos)) forwards to it from the gateway socket and from the chosen port. Sonarr itself is never exposed directly.

| Path | Content |
|---|---|
| `src/go.mod` | Pins the [gateway-fygoos](https://github.com/ValentinDoche/gateway-fygoos) version that `build.sh` compiles. |
| `package/manifest` | App metadata. |
| `package/cmd/` | Lifecycle scripts. `main` starts, stops and checks Sonarr and the proxy; the callbacks save the settings; uninstall can delete Sonarr's data. |
| `package/wizard/` | Install, settings and uninstall forms. |
| `package/app/ui/config` | Desktop entry using the FygoOS gateway (`/app/sonarr`). |
| `tools/fixperms.py` | Sets file owners and modes in the `.fpk` (needed when building on Windows). |

## Credits

[Sonarr](https://github.com/Sonarr/Sonarr) by the Sonarr team, GPL-3.0. This package ships the unmodified official release; its source is at https://github.com/Sonarr/Sonarr. The icon is Sonarr's. This repository adds the FygoOS packaging.
