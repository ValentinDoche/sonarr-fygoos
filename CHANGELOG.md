# Changelog

## 4.0.20-6

Sonarr 4.0.20.3014 ([upstream release notes](https://github.com/Sonarr/Sonarr/releases/tag/v4.0.20.3014)).

### Fixes

- The "Desktop icon opens" choice, with its "New browser tab" option, is removed for now because FygoOS kept opening a window. The desktop icon always opens Sonarr in the FygoOS window. ([9fee69b](https://github.com/ValentinDoche/sonarr-fygoos/commit/9fee69b), [6bbf0b3](https://github.com/ValentinDoche/sonarr-fygoos/commit/6bbf0b3))
- An update leaves the settings untouched: the port and External access stay as they are. ([c31aa6a](https://github.com/ValentinDoche/sonarr-fygoos/commit/c31aa6a))
- Starting with the updates that follow this version, data is never deleted during an update. ([c9913ca](https://github.com/ValentinDoche/sonarr-fygoos/commit/c9913ca))
- README corrections: the desktop icon, how to change the port, and the address that other apps and a browser use. ([e893f54](https://github.com/ValentinDoche/sonarr-fygoos/commit/e893f54), [3853aa9](https://github.com/ValentinDoche/sonarr-fygoos/commit/3853aa9), [22c3b28](https://github.com/ValentinDoche/sonarr-fygoos/commit/22c3b28))

### Core

- Shared gateway gateway-fygoos v1.4.1 (4.0.20-5 had v1.2.1). Its new option for a short address, without `/app/sonarr`, is not turned on. ([295283e](https://github.com/ValentinDoche/sonarr-fygoos/commit/295283e), [de39219](https://github.com/ValentinDoche/sonarr-fygoos/commit/de39219))
- In a browser, the page shown until Sonarr answers now reloads by itself (gateway-fygoos v1.3.0). ([295283e](https://github.com/ValentinDoche/sonarr-fygoos/commit/295283e))

## 4.0.20-5

Sonarr 4.0.20.3014 ([upstream release notes](https://github.com/Sonarr/Sonarr/releases/tag/v4.0.20.3014)).

### Core

- Security update of the shared gateway: gateway-fygoos v1.2.1. ([2c94f6f](https://github.com/ValentinDoche/sonarr-fygoos/commit/2c94f6f))

## 4.0.20-4

Sonarr 4.0.20.3014 ([upstream release notes](https://github.com/Sonarr/Sonarr/releases/tag/v4.0.20.3014)).

### Features

- Clearer install, settings and uninstall forms, with a short explanation of each choice. ([a033a30](https://github.com/ValentinDoche/sonarr-fygoos/commit/a033a30), [c64b5fe](https://github.com/ValentinDoche/sonarr-fygoos/commit/c64b5fe), [7044229](https://github.com/ValentinDoche/sonarr-fygoos/commit/7044229), [9db7f78](https://github.com/ValentinDoche/sonarr-fygoos/commit/9db7f78))
- The App Center description says in plain words what Sonarr does. ([8ee18bf](https://github.com/ValentinDoche/sonarr-fygoos/commit/8ee18bf))

### Fixes

- Sonarr stays under the control of the App Center after a restart from its own menu. In 4.0.20-3 it was then shown as stopped and could not be stopped or started until the NAS was restarted. ([d9ce7b4](https://github.com/ValentinDoche/sonarr-fygoos/commit/d9ce7b4))
- After an update from 4.0.20-3, a Sonarr restarted from its own menu may need one click on Start in the App Center. ([14a0a89](https://github.com/ValentinDoche/sonarr-fygoos/commit/14a0a89))
- A start that takes more than 60 seconds no longer ends in an error: a waiting page is shown until Sonarr answers. ([f7d66ff](https://github.com/ValentinDoche/sonarr-fygoos/commit/f7d66ff))
- Start reports an error when the gateway is not running, instead of showing Sonarr as started. ([8980fe9](https://github.com/ValentinDoche/sonarr-fygoos/commit/8980fe9))
- Uninstall with the deletion of the data stops Sonarr first and empties the Sonarr folder even when it is reached through a link. ([9db7f78](https://github.com/ValentinDoche/sonarr-fygoos/commit/9db7f78), [14a0a89](https://github.com/ValentinDoche/sonarr-fygoos/commit/14a0a89))
- The settings form keeps the saved port when it does not send one, instead of going back to 8989. ([02d425b](https://github.com/ValentinDoche/sonarr-fygoos/commit/02d425b))
- A port used by another program is always refused with a clear message, even if it is the saved port or is used on one address only. ([0c2f08c](https://github.com/ValentinDoche/sonarr-fygoos/commit/0c2f08c), [1de4dad](https://github.com/ValentinDoche/sonarr-fygoos/commit/1de4dad))
- Start errors, settings errors and the waiting page say what to do next. ([133528a](https://github.com/ValentinDoche/sonarr-fygoos/commit/133528a), [0b42133](https://github.com/ValentinDoche/sonarr-fygoos/commit/0b42133))
- The update notice in Sonarr says to download the new sonarr.fpk and install it over the current one. ([67882bd](https://github.com/ValentinDoche/sonarr-fygoos/commit/67882bd))

### Core

- Shared gateway gateway-fygoos v1.2.0. ([dd21d06](https://github.com/ValentinDoche/sonarr-fygoos/commit/dd21d06))

### CI/CD

- The FygoOS test and the gateway update come from the shared ci-fygoos repository. ([4e62693](https://github.com/ValentinDoche/sonarr-fygoos/commit/4e62693))
- A release that does not complete, time limit included, opens one issue per version. ([d80868d](https://github.com/ValentinDoche/sonarr-fygoos/commit/d80868d), [adfd847](https://github.com/ValentinDoche/sonarr-fygoos/commit/adfd847))
- The update check runs away from the start of the hour and stops when it cannot search the existing issues. ([b307399](https://github.com/ValentinDoche/sonarr-fygoos/commit/b307399), [3799d50](https://github.com/ValentinDoche/sonarr-fygoos/commit/3799d50))
- Builds from Windows: LF line endings in every checkout, release data read as UTF-8. ([5ad2167](https://github.com/ValentinDoche/sonarr-fygoos/commit/5ad2167), [17c349a](https://github.com/ValentinDoche/sonarr-fygoos/commit/17c349a))
- Issues are written through a workflow, as github-actions, with the name of their author. ([7057b12](https://github.com/ValentinDoche/sonarr-fygoos/commit/7057b12), [563127f](https://github.com/ValentinDoche/sonarr-fygoos/commit/563127f))

## 4.0.20-3

Sonarr 4.0.20.3014 ([upstream release notes](https://github.com/Sonarr/Sonarr/releases/tag/v4.0.20.3014)).

### Features

- Sonarr in a FygoOS window that follows the FygoOS theme. ([e1780f3](https://github.com/ValentinDoche/sonarr-fygoos/commit/e1780f3))
- Port for the other apps on the NAS, optional External access. ([e1780f3](https://github.com/ValentinDoche/sonarr-fygoos/commit/e1780f3))
- One package for ARM64 and x86-64. ([3904284](https://github.com/ValentinDoche/sonarr-fygoos/commit/3904284))

### Fixes

- Installation on FygoOS 1.2.1010, which refused the package. ([d343fe4](https://github.com/ValentinDoche/sonarr-fygoos/commit/d343fe4))
- External access is shown as off in the install form when it is off. ([d343fe4](https://github.com/ValentinDoche/sonarr-fygoos/commit/d343fe4))
- The login page opens in the FygoOS window when FygoOS is reached through another port. ([761e47d](https://github.com/ValentinDoche/sonarr-fygoos/commit/761e47d))

### Core

- Shared gateway gateway-fygoos v1.1.3. ([915161a](https://github.com/ValentinDoche/sonarr-fygoos/commit/915161a))
- Content-Security-Policy enforced in the FygoOS window. ([df1d98e](https://github.com/ValentinDoche/sonarr-fygoos/commit/df1d98e))
