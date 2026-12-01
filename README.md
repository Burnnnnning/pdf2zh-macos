# pdf2zh for macOS

[English](README.en.md) · **简体中文**

把开源项目 [PDFMathTranslate](https://github.com/Byaidu/PDFMathTranslate)（命令 `pdf2zh`）封装成 **macOS 桌面应用**：双击图标，后台起服务，浏览器里直接拖一个 PDF 进去，几十秒后拿回保留原版式的中文译文。

![icon](app/icons/icon_1024.png)

> 这是一个**启动器封装**项目，不是把 pdf2zh 重新实现一遍。翻译、版面分析、PDF 重排全部来自上游 pdf2zh + BabelDOC，本仓库负责：环境装配、原生 App 外壳、菜单栏控制、退出清理、打包与文档。

## 特性

- **双击即用**：`pdf2zh.app` 自动拉起本地服务（Gradio），就绪后打开界面，无需记命令
- **菜单栏控制**：「译」图标 → 打开界面 / 查看日志 / 重启服务 / 退出
- **单实例 + 退出清理**：重复双击只激活已有窗口；Cmd+Q 会同时结束后台服务并释放 7860 端口
- **只开一个页面**：屏蔽 gradio 自带的 `inbrowser=True` 二次弹页（详见 [排错](docs/troubleshooting.md)）
- **CLI 保留**：装好环境后终端里 `pdf2zh input.pdf -s bing -lo zh -o out` 照样可用
- **可复现**：锁定 PDFMathTranslate 1.9.11 与两个必须降级的传递依赖，附完整 `pip freeze`
- **可打包分发**：`make dmg` 生成 `.dmg`；`make env-export` 导出离线环境包

## 效果

![界面](docs/screenshots/gui.png)

上传 PDF 后得到两个产物：`*-mono.pdf`（纯译文）和 `*-dual.pdf`（中英对照），排版、字体、公式位置尽量保持原样：

![译文](docs/screenshots/sample-mono.png)

## 系统要求

| 项目 | 要求 |
|---|---|
| macOS | 12 Monterey 及以上 |
| 芯片 | Apple Silicon（arm64）；Intel 用 `make app-universal` 生成通用二进制 |
| 编译 App | Xcode Command Line Tools：`xcode-select --install` |
| Python | 3.12（由脚本用 conda 或 Homebrew 准备，**不能用 3.13+**） |
| 磁盘 | 约 1.2 GB（环境 1.0 GB + 首次下载模型/字体 85 MB） |
| 网络 | 首次安装需访问 PyPI；首次翻译需下载 ONNX 版面模型与中文字体 |

## 快速开始

```bash
git clone https://github.com/<your-name>/pdf2zh-macos.git
cd pdf2zh-macos
make install          # = 建 Python 3.12 环境 + 装依赖 + 编译并安装 App
```

装完 `/Applications/pdf2zh.app` 就会出现，双击即可。日志在 `~/Library/Logs/pdf2zh/pdf2zh.log`。

国内网络拉 PyPI 较慢，可以换镜像（脚本支持 `PIP_INDEX_URL`）：

```bash
PIP_INDEX_URL=https://pypi.tuna.tsinghua.edu.cn/simple make install
```

需要**精确复现**（连传递依赖版本都一致）时用完整锁文件：

```bash
./scripts/install.sh --lock     # engine/requirements.lock.txt，针对 macOS arm64 + Python 3.12
```

只要 App 不要环境（已有 `~/.venvs/pdf2zh`）：

```bash
make app              # 只编译安装 App
DEST=~/Applications make app   # 装到用户目录
```

卸载：

```bash
./scripts/uninstall.sh            # 移除 App + CLI 软链
./scripts/uninstall.sh --purge    # 同时删除 ~/.venvs/pdf2zh 和缓存
```

## 使用

> **从 GitHub 下载 DMG 安装后打不开？** 本项目是 ad-hoc 签名、未做 Apple 公证，浏览器下载会带上 quarantine 标记，Gatekeeper 会提示「无法打开」。
> macOS 15 起右键「打开」已不再能绕过，需要：打开一次 App → 弹窗点「完成」→ 系统设置 → 隐私与安全性 → 安全性 → **仍要打开**；
> 或者直接执行 `xattr -dr com.apple.quarantine /Applications/pdf2zh.app`。
> 自己 `make install` 编译出来的 App 没有这个标记，不受影响。

### 图形界面

双击 App → 浏览器打开 <http://localhost:7860> → 选文件、选语言和翻译服务 → 开始翻译。

### 命令行

```bash
pdf2zh input.pdf -s bing -li en -lo zh -o out   # out 目录必须已存在
```

| 参数 | 说明 |
|---|---|
| `-s bing` | 免费服务，无需 Key，实测可用 |
| `-s deepseek` | 质量最好，需 `export DEEPSEEK_API_KEY=sk-...` |
| `-p 1-5` | 只翻前 5 页 |
| `-t 8` | 并发线程 |
| `-o out` | 输出目录（**必须先 mkdir**） |
| `--ignore-cache` | 跳过翻译缓存重翻 |

其他服务名：`google` `zhipu` `silicon` `gemini` `deepl` `ollama` `openailiked` `qwen-mt` `tencent` 等，完整列表见 `pdf2zh --help`。

> `google` 在部分网络环境下会被限流（HTTP 429），表现为长时间无响应，建议用 `bing` 或自带 Key 的服务。

## 架构

```
┌──────────────────────────────────────────────────────────────┐
│  /Applications/pdf2zh.app                                    │
│  └── Contents/MacOS/pdf2zh   ← app/main.swift 编译的 Swift 启动器
│        · 探测 127.0.0.1:7860                                 │
│        · 未就绪 → 拉起下面的 Python 服务（BROWSER=/usr/bin/true）│
│        · 就绪 → NSWorkspace 打开页面                          │
│        · 菜单栏：界面/日志/重启/退出；退出时 terminate 子进程   │
└──────────────────────────┬───────────────────────────────────┘
                           │ spawn
┌──────────────────────────▼───────────────────────────────────┐
│  ~/.venvs/pdf2zh  (Python 3.12)                              │
│  └── bin/pdf2zh -i → site-packages/pdf2zh/gui.py             │
│        · Gradio 5.35 界面 @ :7860                            │
│        · babeldoc 0.2.33：PDF 解析 / ONNX 版面分析 / 重排     │
│        · 翻译服务：bing / google / deepseek / openai / …      │
└──────────────────────────────────────────────────────────────┘
```

三层职责：**App 外壳**（Swift，仅进程与界面生命周期）→ **Python 入口**（pip 安装的 pdf2zh）→ **BabelDOC 引擎**（版面分析与 PDF 重写）。

## 目录结构

```
pdf2zh-macos/
├── app/
│   ├── main.swift            # 启动器全部逻辑（约 200 行）
│   ├── Info.plist            # Bundle 定义
│   ├── AppIcon.icns          # 由 icons/ 生成的图标
│   └── icons/                # icon_source.webp、make_icon.py、icon_1024.png
├── scripts/
│   ├── install.sh            # 一键：环境 + App
│   ├── build-app.sh          # 编译、签名、安装 App
│   ├── make-icon.sh          # 重新生成图标（make icon）
│   ├── make-dmg.sh           # 生成 .dmg
│   ├── export-env.sh         # 导出离线环境 tar.zst
│   ├── import-env.sh         # 恢复离线环境
│   └── uninstall.sh
├── engine/
│   ├── requirements.txt      # 直接依赖（含两处强制降级）
│   ├── requirements.lock.txt # pip freeze 全量锁定
│   └── vendor/pdf2zh-1.9.11/ # 上游 1.9.11 源码快照（AGPL-3.0，只读参考）
├── docs/troubleshooting.md
├── .github/workflows/build.yml
├── Makefile
└── LICENSE                   # AGPL-3.0
```

## 打包 DMG

```bash
make dmg          # → dist/pdf2zh-1.9.11.dmg（约 200 KB）
```

挂载后的内容：

```
pdf2zh-1.9.11.dmg
├── pdf2zh.app            ← 双击安装
└── Applications -> /Applications
```

> DMG 里只有 App 外壳。目标机器仍需 `make install` 准备 Python 环境，或使用下节的离线环境包。

### 签名与公证（要不要买 Apple 开发者账号？）

**GitHub 本身没有签名/公证要求**，取决于你怎么分发：

| 分发方式 | 需要 Developer ID + 公证？ | 用户首次打开 |
|---|---|---|
| 只发源码，用户 `git clone` + `make install` | 不需要 | 本地编译无 quarantine，双击即用 |
| Releases 里提供 `.dmg` / `.app`（本项目当前状态） | 不需要，ad-hoc 签名即可 | 需放行一次（系统设置 → 仍要打开，或 `xattr`） |
| 面向公众/企业正式分发，要求零提示 | 建议做 | 双击无任何提示 |

公证的成本与流程：Apple Developer Program **$99/年** → 申请 Developer ID Application 证书 → 开启 Hardened Runtime 与时间戳签名 → `xcrun notarytool submit --wait` → `xcrun stapler staple`。
证书、Apple ID、专用密码属于私密凭据，不适合放在公开仓库的默认脚本里，因此本仓库**没有内置公证流水线**（可自行在 CI 里用 secrets 实现）。
> 想做成「拷贝即用、自带运行时」的完全独立发行版，需要把 Python 解释器和 site-packages 一起塞进 App 并处理签名，非本仓库范围（见「已知限制」）。

## 离线环境

```bash
make env-export   # → dist/pdf2zh-env-macos-arm64-py312.tar.zst（约 265 MB，已被 .gitignore 忽略）
make env-import   # 在另一台同架构 Mac 上恢复到 ~/.venvs/pdf2zh
```

**不要把这个包提交到 GitHub**：单文件超过 100 MB 会被拒绝，仓库也会膨胀到无法 clone。它只是本机备份/内网分发用。

## 版本矩阵

| 组件 | 版本 | 说明 |
|---|---|---|
| PDFMathTranslate | 1.9.11 | 上游最新稳定 |
| BabelDOC | 0.2.33 | pdf2zh 依赖 |
| Python | 3.12.16 | 上游要求 `>=3.10,<3.13` |
| Gradio | 5.35.0 | 界面 |
| ONNX Runtime | 1.32.0 | CPUExecutionProvider |
| tencentcloud-sdk-python-tmt | **3.0.1209** | 3.1.x 删除了 `TextTranslateRequest`，import 直接失败 |
| bitstring | **4.4.0** | 5.x 删除了 `BitStream`，BabelDOC 无法加载 |

## 常见问题

见 [docs/troubleshooting.md](docs/troubleshooting.md)：双页面、端口占用、429、`FileNotFoundError: out/...`、`not in git repo` 日志、防火墙弹窗、Intel 机器编译等。

## 已知限制

- App 依赖本机 `~/.venvs/pdf2zh`，不是自带运行时的独立安装包
- 首次翻译必须联网下载模型与字体（约 85 MB，缓存在 `~/.cache/babeldoc`）
- 上游 pdf2zh 的免费服务稳定性与速度不受本项目控制
- `make app-universal` 交叉编译已在本机验证产物为 x86_64 + arm64 通用二进制，但未在 Intel 实机运行

## 实测记录（macOS 26 / arm64）

| 项目 | 结果 |
|---|---|
| App 冷启动到界面可用 | 约 5 秒（模型已缓存） |
| 1 页英文 PDF 翻译 | 约 12 秒（bing 免费服务） |
| App 退出后端口释放 | 立即释放，无残留进程 |
| 环境体积 | 1.0 GB（压缩后 265 MB） |

## 致谢

- [PDFMathTranslate / pdf2zh](https://github.com/Byaidu/PDFMathTranslate) by Byaidu 等贡献者 — 翻译与排版引擎
- [BabelDOC](https://github.com/funstory-ai/BabelDOC) — PDF 解析与版面重排
- [Gradio](https://gradio.app) — Web 界面

## 许可证

上游 pdf2zh 采用 **AGPL-3.0**，本项目包含其源码快照并以相同协议发布：[LICENSE](LICENSE)。

如果你把它部署成对外提供服务的网络应用，AGPL-3.0 要求你向用户提供对应源码。
