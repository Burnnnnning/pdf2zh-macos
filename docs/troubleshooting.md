# 排错手册

## 1. 启动时弹出两个页面

**原因**：pdf2zh 的 `gui.py` 里 `demo.launch(inbrowser=True)` 会让 gradio 自己打开一次浏览器，App 又打开一次。

**本仓库的处理**：桌面入口 `app/launch_gui.py` 显式关闭 `inbrowser`，只由 Swift 启动器在服务就绪后打开浏览器。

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
pgrep -fl 'launch_gui.py|pdf2zh -i'
```

App 会确认端口上的服务是桌面版 pdf2zh。若被其他程序占用，先释放端口，再在菜单栏选择「重启服务」。如需自行构建使用其他端口，在 `app/main.swift` 中修改 `appPort`。

## 7. 日志里一直有 `not in git repo`

pdf2zh 启动时检测自身是否处于 git 仓库，不是错误，忽略即可。

## 8. 首次翻译很慢 / 一直停着

首次运行会下载：

- `~/.cache/babeldoc/models/doclayout_yolo_docstructbench_imgsz1024.onnx`（约 80 MB）
- `~/.cache/babeldoc/fonts/SourceHanSerifCN-Regular.ttf`

国内网络可先设置代理，或从能联网的机器把整个 `~/.cache/babeldoc` 拷过来。

## 9. 启动时弹「是否允许接受传入网络连接」

重新构建的桌面版只监听 `127.0.0.1:7860`，不开启 Gradio 分享。若仍看到提示，请检查是否开着旧版 App 或从终端直接运行了上游 `pdf2zh -i`。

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

conda 失败时脚本会自动回退到 Homebrew 的 `python@3.12` 建 venv。这个 venv 可在本机使用，但离线导出只支持自带 Python 的 conda 环境。

## 13. 安装后提示「未找到 pdf2zh 运行环境」

**现象**：双击 App 弹出「未找到 pdf2zh 运行环境」（或「找不到运行环境」），点掉后 App 直接退出，`localhost:7860` 也打不开。

**原因**：App 用 `~/.venvs/pdf2zh/bin/python` 启动 pdf2zh 引擎。轻量版 DMG 只包含启动器，不包含运行环境。

**解决**（任选其一）：

```bash
# 1) 自包含版：拖进 /Applications，首次双击点「安装」，10–30 秒解包完成
# 2) 已有环境包：直接调 App 的无界面安装入口
/Applications/pdf2zh.app/Contents/MacOS/pdf2zh \
  --install-env dist/pdf2zh-env-arm64-py312.tar.gz

# 3) 源码安装
make install
./scripts/import-env.sh dist/pdf2zh-env-arm64-py312.tar.gz
```

也可以在有环境包的机器上先启动 App，弹窗里点「选择环境包…」直接选那个 `.tar.gz`。

环境包里的 `bin/*` shebang 写死了导出机的绝对路径，导入/安装时会自动改写成本机路径，所以新 Mac 的用户名和旧机器不同也没关系。

**验证**：

```bash
ls -l ~/.venvs/pdf2zh/bin/pdf2zh
lsof -nP -iTCP:7860 -sTCP:LISTEN
```

**注意**：`PDF2ZH_ENV_DIR` 可以改环境目录，但 conda 环境的脚本 shebang 写死了绝对路径，换目录后 `bin/pdf2zh` 会指向不存在的解释器，所以默认路径别改。

## 14. 从 GitHub 下载后 App「已损坏」或「无法打开」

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
