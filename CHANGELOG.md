# Changelog

## 1.1.0 — 2026-12-02

「装好就能用」：DMG 不再只是空壳。

- **自包含 DMG**：`make dmg-full` 把 288 MB 离线环境包（gzip）嵌入 `pdf2zh.app/Contents/Resources/`，首次双击确认后自动解包到 `~/.venvs/pdf2zh`（约 12 秒），随后自动起服务并打开界面
- 启动器首启引导：环境缺失时不再只弹一句「找不到运行环境」，而是给出「安装 / 退出」；没有内嵌环境包时提供「选择环境包…」直接选 `pdf2zh-env-*.tar.gz`
- 解包期间显示进度窗口并说明「首次启动约 1 分钟，之后约 5 秒」，服务就绪后才关闭
- 新增无界面安装入口：`pdf2zh --install-env <环境包>`（脚本 / CI / 远程装机）
- 新增 `PDF2ZH_ENV_DIR` 覆盖环境目录
- 构建：`build-app.sh` 支持 `WITH_ENV=1`（含 `.sha256` 校验），`make-dmg.sh` 支持 `--with-env`，Makefile 新增 `dmg-full`
- 修复 `make-dmg.sh` 中 `$DMG（` 被 bash 当成变量名导致的 `unbound variable`
- 文档：README / README.en / troubleshooting 补充自包含安装、`--install-env`、缺失环境排错
- **可换机器**：导入/安装时自动把环境里写死的绝对路径改写成本机路径（`bin/*` shebang、pkgconfig、`.pth`），新 Mac 用户名不同也能直接用
- 环境包默认改为 **gzip**（约 288 MB）：系统自带 `tar -z` 就能解，不依赖 zstd；仍可用 `make env-export --zstd` 生成更小的 zstd 包
- `import-env.sh` 不再强制要求 zstd，且能自动改名归档顶层目录，适配 `PDF2ZH_ENV_DIR` 自定义路径

## 1.0.0 — 2026-12-01

首个 macOS 实现版本。

- Swift/AppKit 启动器：探测端口、拉起 `pdf2zh -i`、就绪后打开页面
- 菜单栏控制：打开界面 / 查看日志 / 重启服务 / 退出
- 单实例与退出清理：Cmd+Q 同步结束后台服务并释放 7860
- 修复重复打开两个页面：注入 `BROWSER=/usr/bin/true` 屏蔽 gradio 的 `inbrowser=True`
- 一键安装脚本：conda / Homebrew 两种 Python 3.12 供给方式
- 依赖锁定：`pdf2zh 1.9.11`、`babeldoc 0.2.33`、`tencentcloud-sdk-python-tmt 3.0.1209`、`bitstring 4.4.0`
- DMG 打包、离线环境导出/恢复、卸载脚本
- GitHub Actions：macOS runner 上编译并校验 App
- 中英双语文档（README.md / README.en.md）
- 修复 `make dmg` 时 build-app.sh 覆盖自身构建目录的问题（DEST==build 时只编译不安装）
- 安装脚本默认使用社区频道 `conda-forge`，避开新版 conda 的 Anaconda 服务条款错误，并在 conda 失败时自动回退 Homebrew
- 文档补充 Gatekeeper/quarantine 处理方式，校准体积数字（离线包 265 MB）
