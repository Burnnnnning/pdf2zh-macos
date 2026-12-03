# pdf2zh for macOS

**English** · [简体中文](README.md)

A native macOS wrapper around [PDFMathTranslate](https://github.com/Byaidu/PDFMathTranslate) (`pdf2zh`): double-click an app icon, drop a PDF into the browser UI, get back a Chinese translation that keeps the original layout, fonts, and figure positions.

![icon](app/icons/icon_1024.png)

> This project is a **launcher/packaging layer**, not a reimplementation. Translation, layout analysis, and PDF rewriting all come from upstream pdf2zh + BabelDOC. This repo only handles environment setup, the native App shell, menu bar controls, process cleanup, packaging, and docs.

## Features

- **Double-click to run** — the app starts the local Gradio service, waits until it is ready, then opens the UI
- **Menu bar controls** —「译」→ open UI / view log / restart service / quit
- **Single instance & clean exit** — Cmd+Q terminates the background service and frees port 7860
- **Local-only UI** — the desktop service listens on `127.0.0.1`, does not enable Gradio sharing, and leaves opening the browser to the app
- **CLI still works** — `pdf2zh input.pdf -s bing -lo zh -o out`
- **Reproducible** — PDFMathTranslate 1.9.11 with two pinned downgrades and a full `pip freeze`
- **Self-contained installer** — `make dmg-full` embeds the 900 MB runtime in the app; first launch unpacks it (~15 s) and starts the UI. No terminal, no PyPI
- **Distributable** — `make dmg` (app shell only), plus offline environment export/import

## Screenshot

![UI](docs/screenshots/gui.png)

Outputs: `*-mono.pdf` (translated only) and `*-dual.pdf` (bilingual).

![translated](docs/screenshots/sample-mono.png)

## Requirements

| Item | Requirement |
|---|---|
| macOS | Default full DMG: macOS 15 Sequoia or newer. The lightweight launcher targets macOS 12, but needs a compatible runtime. |
| Chip | Apple Silicon (arm64); Intel via `make app-universal` |
| Build tools | `xcode-select --install` |
| Python | 3.12 (provided by conda or Homebrew; **3.13+ is not supported**) |
| Disk | ~1.2 GB (1.0 GB env + 85 MB models/fonts on first run) |
| Network | PyPI during install; model/font download on first translation |

## Quick start

```bash
git clone https://github.com/<your-name>/pdf2zh-macos.git
cd pdf2zh-macos
make install      # Python 3.12 env + dependencies + build & install the app
```

`/Applications/pdf2zh.app` appears when done. Logs: `~/Library/Logs/pdf2zh/pdf2zh.log`.

**Just want the app, not a dev environment?** Use a self-contained DMG (`make dmg-full`, or the Releases page):

```
pdf2zh-1.9.11-full.dmg
└── pdf2zh.app   ← drag to /Applications; the 900 MB runtime is inside
```

First launch asks to install the runtime, unpacks it to `~/.venvs/pdf2zh` (~15 s), then opens the UI. No terminal, no PyPI.

Behind a slow network, point pip at a mirror (the installer honours `PIP_INDEX_URL`):

```bash
PIP_INDEX_URL=https://pypi.tuna.tsinghua.edu.cn/simple make install
```

For a byte-for-byte reproducible set of transitive dependencies, use the full lock file:

```bash
./scripts/install.sh --lock     # engine/requirements.lock.txt, macOS arm64 + Python 3.12
```

App only (environment already exists):

```bash
make app
DEST=~/Applications make app
```

Uninstall:

```bash
./scripts/uninstall.sh            # app + CLI symlink
./scripts/uninstall.sh --purge    # also delete ~/.venvs/pdf2zh and caches
```

## Installing on a new Mac

**1. Just ship the DMG (recommended)**

Build it once on the old machine:

```bash
make env-export && make dmg-full
# → dist/pdf2zh-1.9.11-full.dmg, copy it over with AirDrop / USB / network share
```

On the new Mac: mount the DMG → drag `pdf2zh.app` to `/Applications` → open it (ad-hoc signed, Gatekeeper needs one approval, see below) → click **Install** → ~15 s later the UI opens by itself.

The runtime lands in the new machine's `~/.venvs/pdf2zh`. **A different username is fine** — absolute paths baked into the environment are rewritten to the local path during install.

**2. Copy the whole project**

```bash
cd pdf2zh-macos
./scripts/import-env.sh dist/pdf2zh-env-arm64-py312.tar.gz   # restore the runtime (~1 min, first run compiles bytecode)
make app                                                      # build + install the app (needs xcode-select --install)
```

No Xcode CLT? Skip the build and use the app from the DMG.

**3. Install from scratch (needs network)**

```bash
make install     # Python 3.12 env + dependencies + app, ~1.2 GB download
```

> The runtime archive is **Apple Silicon (arm64)** only; Intel Macs need `make env-export` on that machine.
> The first translation still downloads ~85 MB of ONNX models/fonts into `~/.cache/babeldoc`.
> The first launch compiles Python bytecode and takes ~1 minute; later cold starts are under 5 seconds.

## Usage

> **Downloaded the DMG from GitHub and macOS refuses to open it?** The app is ad-hoc signed and not notarized, so a browser download carries the quarantine flag and Gatekeeper blocks it.
> Since macOS 15, Control-click → Open no longer works. Either try to open it once, click **Done**, then go to **System Settings → Privacy & Security → Open Anyway**, or run:
> ```bash
> xattr -dr com.apple.quarantine /Applications/pdf2zh.app
> ```
> Apps you build yourself with `make install` have no quarantine flag.

### GUI

Double-click the app → browser opens <http://127.0.0.1:7860> → pick a file, languages, and translation service.

### CLI

```bash
pdf2zh input.pdf -s bing -li en -lo zh -o out   # out/ must exist
```

| Flag | Meaning |
|---|---|
| `-s bing` | free, no API key, verified working |
| `-s deepseek` | best quality, needs `DEEPSEEK_API_KEY` |
| `-p 1-5` | first 5 pages only |
| `-t 8` | worker threads |
| `-o out` | output directory (**must be created first**) |
| `--ignore-cache` | bypass translation cache |

Other services: `google` `zhipu` `silicon` `gemini` `deepl` `ollama` `openailiked` `qwen-mt` `tencent`, etc.

> `google` is often rate-limited (HTTP 429) on shared/proxy egress IPs and looks like a hang. Prefer `bing` or a keyed service.

## Architecture

```
┌──────────────────────────────────────────────────────────────┐
│  /Applications/pdf2zh.app                                    │
│  └── Contents/MacOS/pdf2zh   ← Swift launcher (app/main.swift)
│        · probe 127.0.0.1:7860                                │
│        · port free → start the Python service               │
│        · ready → open the page via NSWorkspace                │
│        · menu bar: UI / log / restart / quit (kills child)    │
└──────────────────────────┬───────────────────────────────────┘
                           │ spawn
┌──────────────────────────▼───────────────────────────────────┐
│  ~/.venvs/pdf2zh  (Python 3.12)                              │
│  └── bin/python → bundled launch_gui.py → pdf2zh/gui.py      │
│        · Gradio 5.35 UI on 127.0.0.1:7860                   │
│        · babeldoc 0.2.33: parsing / ONNX layout / reflow     │
│        · translators: bing / google / deepseek / openai / …   │
└──────────────────────────────────────────────────────────────┘
```

Three layers: **App shell** (Swift, process + window lifecycle only) → **Python entry point** (pip-installed pdf2zh) → **BabelDOC engine** (layout analysis and PDF rewriting).

A self-contained DMG additionally carries `pdf2zh-env-*.tar.gz` in `Contents/Resources/`: when `~/.venvs/pdf2zh` is missing the launcher unpacks it first, so "drag to /Applications" is the whole installation.

## Layout

```
pdf2zh-macos/
├── app/
│   ├── main.swift            # entire launcher (~330 lines, incl. first-run runtime install)
│   ├── Info.plist
│   ├── AppIcon.icns
│   └── icons/                # icon_source.webp, make_icon.py, icon_1024.png
├── scripts/
│   ├── install.sh            # env + app
│   ├── build-app.sh          # compile, sign, install (WITH_ENV=1 embeds the runtime)
│   ├── make-icon.sh          # regenerate icons (make icon)
│   ├── make-dmg.sh           # light DMG, or --with-env for a self-contained one
│   ├── export-env.sh / import-env.sh
│   └── uninstall.sh
├── engine/
│   ├── requirements.txt
│   ├── requirements.lock.txt
│   └── vendor/pdf2zh-1.9.11/ # upstream snapshot (AGPL-3.0, reference only)
├── docs/
│   ├── troubleshooting.md
│   └── screenshots/
├── .github/workflows/build.yml
├── Makefile
└── LICENSE                   # AGPL-3.0
```

## Building a DMG

| Command | Artifact | Contents | Target machine |
|---|---|---|---|
| `make dmg-full` | `dist/pdf2zh-1.9.11-full.dmg` (~280 MB) | app + embedded `pdf2zh-env-*.tar.gz` | drag to /Applications, first launch installs the runtime |
| `make dmg` | `dist/pdf2zh-1.9.11.dmg` (~1 MB) | app shell only | needs `make install` first |

Both mount with the same layout:

```
pdf2zh-1.9.11-full.dmg
├── pdf2zh.app            ← drag to /Applications
└── Applications -> /Applications
```

How the full build works: the runtime archive sits in `pdf2zh.app/Contents/Resources/`. If the runtime is missing, the launcher asks for confirmation, unpacks and verifies it, then starts the service. The default gzip archive can be unpacked with the macOS `tar`.

> The full DMG is too large for the git repo (100 MB per-file limit) - ship it via Releases or an internal share.
> Run `make env-export` first, or point `ENV_PACK=/path/to/env.tar.gz` at another archive (its `.sha256` is verified).
> The full DMG defaults to a macOS 15.0 minimum for the bundled native libraries. When providing a different `ENV_PACK`, set `RUNTIME_MIN_MACOS` to that runtime's actual requirement if it differs.
> Intel Macs: `UNIVERSAL=1` only changes the binary architecture; the runtime archive stays arm64. Export an x86_64 runtime on an Intel machine and point `ENV_PACK=` at it.

### Do I need code signing / notarization for GitHub?

**GitHub has no such requirement.** It depends on how you distribute:

| Channel | Developer ID + notarization? | First launch for users |
|---|---|---|
| Source only (`git clone` + `make install`) | No | Built locally, no quarantine, double-click works |
| Prebuilt `.dmg` / `.app` on Releases (current state) | No, ad-hoc signing is enough | One-time "Open Anyway" or `xattr` |
| Public/enterprise distribution with zero prompts | Recommended | No prompt at all |

Notarization costs: Apple Developer Program **$99/year**, a Developer ID Application certificate, hardened runtime + timestamp, `xcrun notarytool submit --wait`, then `xcrun stapler staple`.
Certificates and Apple ID credentials are private, so this repo ships **no notarization pipeline** (you can add one in CI with secrets).

The "self-contained" build (`make dmg-full`) embeds the runtime archive in the bundle and unpacks it on first launch; it is still ad-hoc signed, so zero-prompt launches still require Developer ID + notarization.

## Offline environment

```bash
make env-export   # → dist/pdf2zh-env-arm64-py312.tar.gz (~290 MB, gitignored)
./scripts/export-env.sh --zstd   # optional; the target needs zstd if its tar does not support it
make env-import   # restore on another Mac of the same architecture (FILE=... to pick the archive)
```

Export requires a conda environment with its own Python 3.12. A Homebrew `venv` works locally but cannot be exported as a portable offline runtime.

This archive is what `make dmg-full` embeds. If import fails, the installer keeps or restores the previous runtime. You can also install it headlessly from the app (scripts, CI, remote provisioning):

```bash
/Applications/pdf2zh.app/Contents/MacOS/pdf2zh \
  --install-env /Volumes/pdf2zh/pdf2zh-env-arm64-py312.tar.gz
```

`PDF2ZH_ENV_DIR` overrides the environment directory (default `~/.venvs/pdf2zh`) for both the app and the command above.

**Do not push this archive to GitHub** (100 MB per-file limit; the repo would become unclonable). It is a local backup / intranet distribution artifact.

## Version matrix

| Component | Version | Note |
|---|---|---|
| PDFMathTranslate | 1.9.11 | upstream stable |
| BabelDOC | 0.2.33 | pdf2zh dependency |
| Python | 3.12.16 | upstream requires `>=3.10,<3.13` |
| Gradio | 5.35.0 | UI |
| ONNX Runtime | 1.32.0 | CPUExecutionProvider |
| tencentcloud-sdk-python-tmt | **3.0.1209** | 3.1.x removed `TextTranslateRequest` |
| bitstring | **4.4.0** | 5.x removed `BitStream`, breaks BabelDOC |

## Troubleshooting

See [docs/troubleshooting.md](docs/troubleshooting.md) (Chinese): "runtime not found" after install, duplicate tabs, port conflicts, HTTP 429, missing output directory, `not in git repo` log noise, firewall prompt, Intel build, patch workflow.

## Known limitations

- The runtime still lands in `~/.venvs/pdf2zh` (conda scripts use absolute-path shebangs), so this is not a truly portable app; moving machines or paths means reinstalling the runtime
- First translation requires downloading ~85 MB of models/fonts into `~/.cache/babeldoc`
- Free services are provided by upstream and can be slow or rate-limited
- `make app-universal` produces a verified `x86_64 + arm64` binary, but it has not been run on real Intel hardware

## Measured on macOS 26 / arm64

| Metric | Result |
|---|---|
| First-run runtime install (unpacking 900 MB) | ~10 s |
| First launch after install | ~60 s (Python bytecode compiled once) |
| Later cold starts | ~5 s (models and bytecode cached) |
| One-page EN→ZH translation | ~12 s (bing) |
| Port release after quit | immediate, no orphan process |
| Environment size | 1.0 GB (288 MB gzipped) |
| Self-contained DMG size | ~280 MB |

## Credits

- [PDFMathTranslate / pdf2zh](https://github.com/Byaidu/PDFMathTranslate) — translation and layout engine
- [BabelDOC](https://github.com/funstory-ai/BabelDOC) — PDF parsing and reflow
- [Gradio](https://gradio.app) — web UI

## License

Upstream pdf2zh is licensed under **AGPL-3.0**; this repository includes a source snapshot and is released under the same license — see [LICENSE](LICENSE).
