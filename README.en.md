# pdf2zh for macOS

**English** · [简体中文](README.md)

A native macOS wrapper around [PDFMathTranslate](https://github.com/Byaidu/PDFMathTranslate) (`pdf2zh`): double-click an app icon, drop a PDF into the browser UI, get back a Chinese translation that keeps the original layout, fonts, and figure positions.

![icon](app/icons/icon_1024.png)

> This project is a **launcher/packaging layer**, not a reimplementation. Translation, layout analysis, and PDF rewriting all come from upstream pdf2zh + BabelDOC. This repo only handles environment setup, the native App shell, menu bar controls, process cleanup, packaging, and docs.

## Features

- **Double-click to run** — the app starts the local Gradio service, waits until it is ready, then opens the UI
- **Menu bar controls** —「译」→ open UI / view log / restart service / quit
- **Single instance & clean exit** — Cmd+Q terminates the background service and frees port 7860
- **No duplicate tabs** — gradio's built-in `inbrowser=True` is neutralized (see [troubleshooting](docs/troubleshooting.md))
- **CLI still works** — `pdf2zh input.pdf -s bing -lo zh -o out`
- **Reproducible** — PDFMathTranslate 1.9.11 with two pinned downgrades and a full `pip freeze`
- **Distributable** — `make dmg`, plus offline environment export/import

## Screenshot

![UI](docs/screenshots/gui.png)

Outputs: `*-mono.pdf` (translated only) and `*-dual.pdf` (bilingual).

![translated](docs/screenshots/sample-mono.png)

## Requirements

| Item | Requirement |
|---|---|
| macOS | 12 Monterey or newer |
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

## Usage

> **Downloaded the DMG from GitHub and macOS refuses to open it?** The app is ad-hoc signed and not notarized, so a browser download carries the quarantine flag and Gatekeeper blocks it.
> Since macOS 15, Control-click → Open no longer works. Either try to open it once, click **Done**, then go to **System Settings → Privacy & Security → Open Anyway**, or run:
> ```bash
> xattr -dr com.apple.quarantine /Applications/pdf2zh.app
> ```
> Apps you build yourself with `make install` have no quarantine flag.

### GUI

Double-click the app → browser opens <http://localhost:7860> → pick a file, languages, and translation service.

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
│        · not ready → spawn python service (BROWSER=/usr/bin/true)
│        · ready → open the page via NSWorkspace                │
│        · menu bar: UI / log / restart / quit (kills child)    │
└──────────────────────────┬───────────────────────────────────┘
                           │ spawn
┌──────────────────────────▼───────────────────────────────────┐
│  ~/.venvs/pdf2zh  (Python 3.12)                              │
│  └── bin/pdf2zh -i → site-packages/pdf2zh/gui.py             │
│        · Gradio 5.35 UI on :7860                             │
│        · babeldoc 0.2.33: parsing / ONNX layout / reflow     │
│        · translators: bing / google / deepseek / openai / …   │
└──────────────────────────────────────────────────────────────┘
```

Three layers: **App shell** (Swift, process + window lifecycle only) → **Python entry point** (pip-installed pdf2zh) → **BabelDOC engine** (layout analysis and PDF rewriting).

## Layout

```
pdf2zh-macos/
├── app/
│   ├── main.swift            # entire launcher (~200 lines)
│   ├── Info.plist
│   ├── AppIcon.icns
│   └── icons/                # icon_source.webp, make_icon.py, icon_1024.png
├── scripts/
│   ├── install.sh            # env + app
│   ├── build-app.sh          # compile, sign, install
│   ├── make-icon.sh          # regenerate icons (make icon)
│   ├── make-dmg.sh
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

```bash
make dmg          # → dist/pdf2zh-1.9.11.dmg
```

The DMG contains the app shell only. Target machines still need `make install` (or the offline environment package below).

### Do I need code signing / notarization for GitHub?

**GitHub has no such requirement.** It depends on how you distribute:

| Channel | Developer ID + notarization? | First launch for users |
|---|---|---|
| Source only (`git clone` + `make install`) | No | Built locally, no quarantine, double-click works |
| Prebuilt `.dmg` / `.app` on Releases (current state) | No, ad-hoc signing is enough | One-time "Open Anyway" or `xattr` |
| Public/enterprise distribution with zero prompts | Recommended | No prompt at all |

Notarization costs: Apple Developer Program **$99/year**, a Developer ID Application certificate, hardened runtime + timestamp, `xcrun notarytool submit --wait`, then `xcrun stapler staple`.
Certificates and Apple ID credentials are private, so this repo ships **no notarization pipeline** (you can add one in CI with secrets).

A truly standalone build would have to embed the Python interpreter, site-packages, and models inside the bundle and handle signing/notarization — out of scope here.

## Offline environment

```bash
make env-export   # → dist/pdf2zh-env-macos-arm64-py312.tar.zst (~265 MB, gitignored)
make env-import   # restore on another Mac of the same architecture
```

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

See [docs/troubleshooting.md](docs/troubleshooting.md) (Chinese): duplicate tabs, port conflicts, HTTP 429, missing output directory, `not in git repo` log noise, firewall prompt, Intel build, patch workflow.

## Known limitations

- The app depends on the local `~/.venvs/pdf2zh`; it is not a self-contained bundle
- First translation requires downloading ~85 MB of models/fonts into `~/.cache/babeldoc`
- Free services are provided by upstream and can be slow or rate-limited
- `make app-universal` produces a verified `x86_64 + arm64` binary, but it has not been run on real Intel hardware

## Measured on macOS 26 / arm64

| Metric | Result |
|---|---|
| Cold start to usable UI | ~5 s (models cached) |
| One-page EN→ZH translation | ~12 s (bing) |
| Port release after quit | immediate, no orphan process |
| Environment size | 1.0 GB (265 MB compressed) |

## Credits

- [PDFMathTranslate / pdf2zh](https://github.com/Byaidu/PDFMathTranslate) — translation and layout engine
- [BabelDOC](https://github.com/funstory-ai/BabelDOC) — PDF parsing and reflow
- [Gradio](https://gradio.app) — web UI

## License

Upstream pdf2zh is licensed under **AGPL-3.0**; this repository includes a source snapshot and is released under the same license — see [LICENSE](LICENSE).
