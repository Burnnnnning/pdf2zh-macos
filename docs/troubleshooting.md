# 排错手册

## 1. 启动时弹出两个页面

**原因**：pdf2zh 的 `gui.py` 里 `demo.launch(inbrowser=True)` 会让 gradio 自己打开一次浏览器，App 又打开一次。

**本仓库的处理**：`app/main.swift` 在启动子进程时注入 `BROWSER=/usr/bin/true`。Python 的 `webbrowser` 优先读取该变量，于是 gradio 那次「打开浏览器」变成执行 `/usr/bin/true` 的空操作。

验证子进程环境：

```bash
ps eww -p "$(pgrep -f 'venvs/pdf2zh/bin/pdf2zh' | head -1)" | tr ' ' '\n' | grep '^BROWSER='
```

不要改成直接删 `NSWorkspace.open`：那样在服务已就绪但浏览器没自动弹出时用户会以为没反应。

## 2. `ImportError: cannot import name 'TextTranslateRequest'`

`tencentcloud-sdk-python-tmt` 3.1.x 移除了该模型。

```bash
~/.venvs/pdf2zh/bin/pip install "tencentcloud-sdk-python-tmt==3.0.1209"
```

## 3. `ImportError: cannot import name 'BitStream' from 'bitstring'`

`bitstring` 5.x 移除了 `BitStream`，BabelDOC 依赖它。

```bash
~/.venvs/pdf2zh/bin/pip install "bitstring==4.4.0"
```

## 4. `FileNotFoundError: [Errno 2] No such file or directory: 'out/xxx-mono.pdf'`

pdf2zh 不会自动创建输出目录。先 `mkdir -p out` 再跑，或在 GUI 里指定已存在的目录。

## 5. 翻译卡住不动 / 长时间无响应

多为免费服务被限流。用 curl 快速判断：

```bash
curl -s -o /dev/null -w '%{http_code}\n' \
  'https://translate.googleapis.com/translate_a/single?client=gtx&sl=en&tl=zh-CN&dt=t&q=hello'
```

返回 `429` 就是出口 IP 被 Google 限流（代理节点常见）。换 `-s bing`，或配置 `DEEPSEEK_API_KEY` 后 `-s deepseek`。

## 6. 端口 7860 被占用

```bash
lsof -nP -iTCP:7860 -sTCP:LISTEN
pgrep -fl 'pdf2zh -i'
```

App 只认 7860。若被其他程序占用，先释放端口，或在 `main.swift` 里同时改 `appPort` 与 `guiURL`（以及 gradio 的 `--serverport`）。

## 7. 日志里一直有 `not in git repo`

pdf2zh 启动时检测自身是否处于 git 仓库，不是错误，忽略即可。

## 8. 首次翻译很慢 / 一直停着

首次运行会下载：

- `~/.cache/babeldoc/models/doclayout_yolo_docstructbench_imgsz1024.onnx`（约 80 MB）
- `~/.cache/babeldoc/fonts/SourceHanSerifCN-Regular.ttf`

国内网络可先设置代理，或从能联网的机器把整个 `~/.cache/babeldoc` 拷过来。

## 9. 启动时弹「是否允许接受传入网络连接」

gradio 绑定 `0.0.0.0:7860`，macOS 防火墙会询问。仅本机使用可「拒绝」，不影响浏览器访问 `localhost`。

## 10. Intel Mac 上运行

仓库里的 App 默认按本机架构编译。Intel 机器直接 `make app` 即可；要一份通用二进制：

```bash
make app-universal
```

`swiftc` 交叉编译需要完整 Xcode Command Line Tools。

## 11. 想改翻译流程

不要直接改 `site-packages`（`pip install -U` 会覆盖）。建议：

```bash
git clone https://github.com/Byaidu/PDFMathTranslate.git
cd PDFMathTranslate
~/.venvs/pdf2zh/bin/pip install -e .
```

之后源码在仓库目录，改动即时生效。

## 12. `CondaToSNonInteractiveError: Terms of Service have not been accepted`

新版 conda（≥ 25.x）对 Anaconda 官方频道加了服务条款确认，非交互安装会直接失败：

```
CondaToSNonInteractiveError: Terms of Service have not been accepted for the following channels:
    - https://repo.anaconda.com/pkgs/main
```

`install.sh` 现在默认改用社区频道 `conda-forge`，不会再撞到这个错误。如果你确实要用官方频道：

```bash
conda tos accept --override-channels \
  --channel https://repo.anaconda.com/pkgs/main \
  --channel https://repo.anaconda.com/pkgs/r
```

或者显式指定频道后再装（走清华镜像时尤其有用）：

```bash
CONDA_CHANNEL_ARGS='-c https://mirrors.tuna.tsinghua.edu.cn/anaconda/pkgs/main --override-channels' make install
```

conda 失败时脚本会自动回退到 Homebrew 的 `python@3.12` 建 venv。

## 13. 从 GitHub 下载后 App「已损坏」或「无法打开」

项目是 ad-hoc 签名、未做 Apple 公证。浏览器下载会给 `.app` 打上 `com.apple.quarantine`，Gatekeeper 会拦截：

```
“pdf2zh”无法打开，因为 Apple 无法检查其是否包含恶意软件。
```

解决：

```bash
# 方式一（推荐，所有版本通用）：移除隔离属性
xattr -dr com.apple.quarantine /Applications/pdf2zh.app
```

方式二（GUI）：打开一次 App → 弹窗点「完成」→ 系统设置 → 隐私与安全性 → 安全性 → **仍要打开** → 再次确认。

> macOS 15 Sequoia 起，**右键 →「打开」已经不能绕过 Gatekeeper**（Apple 官方说明：<https://developer.apple.com/news/?id=saqachfa>），必须走系统设置或 `xattr`。

自己用 `make install` 编译安装的 App 没有 quarantine 标记，不受影响。要给其他人分发时，正规做法是 Apple Developer ID 签名 + `notarytool` 公证（需付费账号）。
