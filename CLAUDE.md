# sonarr-fygoos

Sonarr packaged for FygoOS (fnOS), native, no Docker. Repo https://github.com/ValentinDoche/sonarr-fygoos, branch `main`. Follows the common package base (`../CLAUDE.md`), restated here with this project's values.

## Conventions

- Issues written by Claude (open, comment, close, reopen) go through `.github/workflows/issue.yml`, so that they come from `github-actions[bot]` and not from the owner: `gh workflow run issue.yml -f action=open -f title="..." -F body=@text.md`, or `-f action=comment|close|reopen -f number=N`. Never `gh issue create`, `comment` or `close` with the owner's account.
- English everywhere (code, commits, README, package texts). One commit per feature. No Co-Authored-By or other attribution line.
- LF line endings (scripts in CRLF break on the NAS). On Windows, Python writes with `newline='\n'`, `encoding='utf-8'`.
- Downloads of upstream releases need no confirmation. Push only when asked. Releases only through CI: push tag `v<manifest version>`; `.github/workflows/release.yml` lints, builds, runs `tests/integration.sh` (x86-64 and ARM64), installs and upgrades the package on a real FygoOS (`fygoos-test.yml` of openspeedtest-fygoos) and publishes `dist/sonarr.fpk` only if everything passes (see `../CLAUDE.md`). No previews: a version goes straight to a release.
- Release notes: a `## <version>` section on top of `CHANGELOG.md`, published as is; a missing or malformed one stops the release. First line: the upstream version with a link to its release notes. Then `### Features`, `### Fixes`, `### Core` (upstream app update, gateway-fygoos) and `### CI/CD` (only when the build, test or release process changes, not the tests a version went through), in this order, only those with entries. One change per line, short and professional, ending with a link to the commit that makes it: `- Change. ([abc1234](https://github.com/<owner>/<repo>/commit/abc1234))`. List what changed since the last release, never a loose paragraph. `changelog` in the manifest (shown in the App Center): the same Features, Fixes and Core in one line.
- gateway-fygoos is pinned in `src/go.mod`, like a `package.json`. `check-upstream.yml` (every 8 h) bumps it on `main` when gateway-fygoos has a new minor or patch tag: it ships with the next version of the app, no release for the gateway alone. Exception: a security version (a line `Security: ...` in the tag message) bumps the package revision, tags and releases by itself, tests included. A major version opens an issue. A failed release opens an issue.
- Never change the gateway-fygoos sources from here; report what the gateway lacks.
- `.gitignore`: `dist/`, `.cache/`, `.build/` (staging), `*.fpk`.

## Manifest

- `appname=sonarr`, `version=<Sonarr x.y.z>-<r>` (currently `4.0.20-3`). Sonarr's version has four parts: the full one is `SONARR_VERSION` in `build.sh`, which checks they match.
- `maintainer=Sonarr`, `maintainer_url=https://sonarr.tv`, `distributor=ValentinD`.
- `checkport=false`, no `service_port`, `ctl_stop=true`, `platform=all` (one package, ARM64 + x86-64 runtimes).
- `desc`: one sentence. No reverse proxy note (no special settings needed). No category.

## Upstream binary

- `build.sh` downloads `Sonarr.main.<version>.linux-{arm64,x64}.tar.gz` from the GitHub release `v<version>`, verifies each against the asset `digest` of the GitHub API (`.cache/<version>/release.json`), caches them in `.cache/<version>`. License copied to `app/licenses/Sonarr-LICENSE.md`.
- Built-in updater off: `package_info` (`UpdateMethod=External`) next to the `bin` folder, plus `UpdateMechanism=External` in config and env. `/api/v3/system/status` shows `packageUpdateMechanism: external`.
- `.github/workflows/check-upstream.yml`: every 8 h from midnight Paris (`0 23,7,15 * * *`), opens an issue assigned to the owner when `Sonarr/Sonarr` has a newer release (deduplicated by title).

## Access: socket, port, External access, Window / New tab

- Sonarr listens on `127.0.0.1:48989` with URL base `/app/sonarr`. The gateway (gateway-fygoos command, pinned in `src/go.mod`, v1.2.0) listens on `${TRIM_APPDEST}/app.sock` and on the chosen port (default 8989): `127.0.0.1` when External access is off, all addresses otherwise. Settings re-read every 5 s.
- Gateway flags: `-theme`, `-host-from-origin` (FygoOS drops its port from `Host`, and the login redirect would lose it), `-csp enforce -csp-extra "worker-src 'self' blob:"`, `-unavailable "Sonarr is starting, try again in a few seconds."`.
- `$TRIM_PKGVAR/settings`: `port_access=`, `port=`, `open_mode=window|tab`, written by `write_settings` (`cmd/common`) from `install_callback` and `config_callback`. Port checked: 1024-65535, not 48989, free unless already held by our gateway.
- `write_entry` rewrites `${TRIM_APPDEST}/ui/config`: gateway iframe (`gatewayPrefix=/app/sonarr`, `gatewaySocket=app.sock`) or, with External access + `open_mode=tab`, `"type":"url","protocol":"http","port":"<port>","url":"/app/sonarr/"`. `upgrade_callback` calls it again.
- `safe_write` for every file the scripts write (temp file + `mv -f`, refuses symlinks).
- Admin-only desktop entry (`allUsers:false`, `accessPerm:readonly`).

## Forms

- No empty form (`[]`): FygoOS 1.2.1010 refuses the package. Leave the file out.
- A switch that is off has no `initValue`: FygoOS shows the string `"false"` as on, and refuses a JSON boolean.
- `wizard/install`: short `tips`, switch `wizard_port_access`, text `wizard_port`.
- `wizard/config`: `wizard_port` ("Other apps on the NAS can use Sonarr's API at http://127.0.0.1:<port>."), switch `wizard_port_access` ("Lets other devices reach Sonarr on this port."), radio `wizard_open_mode` "Desktop icon opens".
- `wizard/uninstall`: keep / delete data.
- Short plain helpText, no HTML entities, no over-explaining.

## Data

- Shared folder `Sonarr` (`config/resource` `data-share`, rw for `sonarr`): `config.xml`, `sonarr.db`, logs, backups, MediaCover. `data_dir` splits `TRIM_DATA_SHARE_PATHS` with `IFS=: read -ra`, falls back to `TRIM_PKGVAR`.
- `TRIM_PKGVAR`: `settings`, PID files, `gateway.log`, `sonarr.out`.
- `disable_authorization_path=false`: Sonarr reads and writes the user's TV and download folders (access granted in App Settings).

## Build

```bash
FNPACK=/d/Projects/NAS/fpk/tools/fnpack.exe bash build.sh
```

Output `dist/sonarr.fpk` (~200 MB). `tools/fixperms.py` sets root owner, 0755 for `cmd/*` and `bin/`, 0644 otherwise, strips CRLF from `cmd/*`.

## Tests

- `tests/integration.sh [fpk]` (default `dist/sonarr.fpk`; `APP=sonarr PREFIX=/app/sonarr PORT=18989 SHARE=Sonarr OK="200|302"`). Run it in WSL before tagging: `MSYS_NO_PATHCONV=1 wsl -d Debian --cd /mnt/d/Projects/NAS/fpk/sonarr-fygoos -- bash tests/integration.sh`. CI runs it too.
- CI runs `tests/integration.sh` on x86-64 and on a native ARM64 runner (`ubuntu-24.04-arm`, job `test-arm64` in `release.yml`); both must pass before a release.
- Manual checks: `/app/sonarr/api/v3/system/status` (API key from `config.xml`) shows `urlBase: /app/sonarr`, `packageUpdateMechanism: external`; `ss -ltn` shows Sonarr on `127.0.0.1:48989` only.
- CSP: test pages in headless Chrome from Windows on the WSL port, first with `-csp report`, and look for `csp` lines in `gateway.log`.
- `curl -m 5` everywhere; `pkill -x`, never `pkill -f` with a pattern contained in the command. Clean up processes you start.
- CI tests on FygoOS in an x86-64 VM: install on 1.2.1010 (`os_min_version`), then on the latest FygoOS a new install, the upgrade from the previous release, the window, the port, External access. Screens: artifact `fygoos-screens`.

## README

Written for the person who installs the app: plain words, one idea per point, what they see and do first, technical details only under "For developers". Icon, title, one paragraph, release and Ko-fi badges only. Every image in `docs/screenshots/` is taken on FygoOS and renewed by each release (`hero` is the app window on `background.png`, the bare FygoOS desktop); a missing one blocks the release. Sections: Features, Install, Who can open Sonarr, Updates, For developers (Build, How it works), Credits.

## Project specifics

- **Layout**: one package with both runtimes, `app/sonarr-{arm64,amd64}/bin/` (the release's `Sonarr/` folder renamed) and `app/sonarr-<arch>/package_info`, gateways `app/bin/gateway-{arm64,amd64}`. `cmd/common` picks with `arch()` (`uname -m`); `pid_of` checks `/proc/<pid>/exe` against the right binary.
- **Runs from a folder named `bin`**: Sonarr reads `../package_info` only then, which sets the external update mechanism and the package version shown in System → Status.
- **Env vars** (prefix `SONARR__`: `SONARR__LOG__CONSOLEFORMAT` and the `Sonarr:Server`, `Sonarr:App`, `Sonarr:Update` sections in the binaries; port, bind address and URL base verified at runtime, they are not written to `config.xml`): `SONARR__SERVER__BINDADDRESS=127.0.0.1`, `SONARR__SERVER__PORT=48989`, `SONARR__SERVER__URLBASE=/app/sonarr`, `SONARR__APP__LAUNCHBROWSER=false`, `SONARR__UPDATE__MECHANISM=External`, `SONARR__UPDATE__AUTOMATICALLY=false`. Started with `-nobrowser -data=<share>`.
- **First `config.xml`** (seeded with `safe_write` if missing): `LaunchBrowser=False`, `UpdateMechanism=External`, `AnalyticsEnabled=False`.
- **ICU**: `cmd/main` sets `DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=1` when `libicuuc.so.*` is missing (checked with `compgen -G`); Sonarr works in that mode.
- **CSP**: `-csp enforce -csp-extra "worker-src 'self' blob:"`: Sonarr starts a blob worker; no other violation in report mode.
- **API v3**. Sonarr asks for an authentication method on first launch; its `AllowedHosts` setting, if filled, must include every host used (FygoOS host for the window, `127.0.0.1` for the other apps).
- **Update procedure**: set `SONARR_VERSION` in `build.sh` and `version=<first three parts>-1`, build (downloads and verifies), test in WSL, push the tag.

## Scope

- This repo only. A session working here handles this repo and nothing else: the other repos in `../` are read for context, never changed from here.
- Issues of the other repos are not handled here. A need found for another repo may be opened as an issue in that repo; its discussion, implementation and release belong to that repo.
- Cause outside this repo: when a bug or a vulnerability has its cause outside this repo (the upstream app, a dependency, the gateway, FygoOS), explain it to the owner and wait for the answer before starting a workaround here. Analysis may start at once, implementation may not. Give: where the cause is, what is proven and what is not, and the options (work around it here, report it upstream, change the configuration, do nothing).
