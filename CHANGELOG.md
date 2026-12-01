# Changelog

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
