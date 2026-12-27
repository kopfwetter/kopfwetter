# Third-party software

Kopfwetter itself is licensed under [AGPL-3.0-or-later](LICENSE).

## Included in the repository

| Component | Version | Licence | Location |
| --- | --- | --- | --- |
| [jsPDF](https://github.com/parallax/jsPDF) | 2.5.2 | MIT | `static/vendor/jspdf.umd.min.js`, licence text in `static/vendor/jspdf.LICENSE` |
| [hash-wasm](https://github.com/Daninet/hash-wasm) (Argon2id) | 4.12.0 | MIT | `static/vendor/argon2.umd.min.js`, licence text in `static/vendor/hash-wasm.LICENSE` |

## Server (Python, via `requirements.txt`)

| Package | Licence |
| --- | --- |
| FastAPI | MIT |
| Uvicorn | BSD-3-Clause |
| PyOTP | MIT |
| argon2-cffi | MIT |
| cryptography | Apache-2.0 or BSD-3-Clause |
| qrcode | BSD-3-Clause |

## Apps (npm, via `mobile/package.json`, bundled in the app package)

| Package | Licence |
| --- | --- |
| @capacitor/core, android, ios, app, filesystem, share, splash-screen, status-bar, cli, assets | MIT |
| @aparajita/capacitor-secure-storage | MIT |
| @noble/hashes, @noble/ciphers | MIT |
| esbuild (build only) | MIT |
