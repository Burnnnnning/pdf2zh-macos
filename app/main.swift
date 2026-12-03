import Cocoa
import UniformTypeIdentifiers

let appPort = 7860
let loopbackAddress = "127.0.0.1"
let guiURL = URL(string: "http://\(loopbackAddress):\(appPort)")!
let serviceTitle = "PDFMathTranslate · pdf2zh-macos"

func homeDir() -> String { NSHomeDirectory() }
func expandTilde(_ path: String) -> String { NSString(string: path).expandingTildeInPath }

/// 运行环境目录。默认 ~/.venvs/pdf2zh，可用 PDF2ZH_ENV_DIR 覆盖。
func envDir() -> String {
    if let custom = ProcessInfo.processInfo.environment["PDF2ZH_ENV_DIR"], !custom.isEmpty {
        return expandTilde(custom)
    }
    return "\(homeDir())/.venvs/pdf2zh"
}
func envPython() -> String { "\(envDir())/bin/python" }
func hasRuntime() -> Bool {
    let files = FileManager.default
    return files.isExecutableFile(atPath: envPython())
        && files.isExecutableFile(atPath: "\(envDir())/bin/pdf2zh")
}
func logFile() -> String { "\(homeDir())/Library/Logs/pdf2zh/pdf2zh.log" }

/// 自带运行环境包（Contents/Resources/pdf2zh-env-*.tar.zst），完整版 DMG 才有。
func bundledPayload() -> String? {
    guard let res = Bundle.main.resourcePath,
          let names = try? FileManager.default.contentsOfDirectory(atPath: res) else { return nil }
    let candidates = names
        .filter { $0.hasPrefix("pdf2zh-env") && ($0.hasSuffix(".tar.zst") || $0.hasSuffix(".tar.gz")) }
        .sorted()
    return candidates.first.map { "\(res)/\($0)" }
}

private final class ProbeResult: @unchecked Sendable {
    private let lock = NSLock()
    private var ready = false

    func markReady() {
        lock.lock()
        ready = true
        lock.unlock()
    }

    func isReady() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return ready
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var serverProcess: Process?
    private var bootTimer: Timer?
    private var bootTicks = 0
    private var progressWindow: NSWindow?
    private var progressLabel: NSTextField?

    // MARK: - Lifecycle

    func applicationDidFinishLaunching(_ note: Notification) {
        NSApp.setActivationPolicy(.regular)
        setupStatusItem()
        try? FileManager.default.createDirectory(
            atPath: "\(homeDir())/Library/Logs/pdf2zh",
            withIntermediateDirectories: true)

        if probe() {
            setStatus("译")
            showUI()
        } else if portHasListener() {
            showPortConflict()
        } else if hasRuntime() {
            startServer()
        } else {
            fetchOrExplainEnvironment()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openUI()
        return true
    }

    func applicationWillTerminate(_ note: Notification) {
        stopServer()
    }

    // MARK: - UI

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.title = "译"
            button.font = NSFont.systemFont(ofSize: 14, weight: .semibold)
        }
        let menu = NSMenu()
        menu.addItem(withTitle: "打开 pdf2zh 界面", action: #selector(openUI), keyEquivalent: "o")
        menu.addItem(withTitle: "查看运行日志", action: #selector(openLog), keyEquivalent: "l")
        menu.addItem(.separator())
        menu.addItem(withTitle: "重启服务", action: #selector(restart), keyEquivalent: "r")
        menu.addItem(.separator())
        menu.addItem(withTitle: "退出 pdf2zh", action: #selector(quit), keyEquivalent: "q")
        menu.items.forEach { $0.target = self }
        statusItem.menu = menu
    }

    private func setStatus(_ title: String) {
        statusItem?.button?.title = title
    }

    private func alert(_ title: String, _ message: String) {
        let a = NSAlert()
        a.messageText = title
        a.informativeText = message
        a.alertStyle = .warning
        a.addButton(withTitle: "好")
        a.runModal()
    }

    private func showInstallingWindow(payload: String) -> NSWindow {
        let size = NSSize(width: 480, height: 136)
        let w = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                         styleMask: [.titled], backing: .buffered, defer: false)
        w.title = "pdf2zh"
        w.isReleasedWhenClosed = false

        let title = NSTextField(labelWithString: "首次启动：正在安装运行环境…")
        title.font = NSFont.systemFont(ofSize: 14, weight: .semibold)
        title.frame = NSRect(x: 20, y: 96, width: 440, height: 20)
        title.alignment = .center

        let sub = NSTextField(labelWithString: "解压约 900 MB，通常 10–30 秒；只需安装一次。\n来源：\(payload)")
        sub.font = NSFont.systemFont(ofSize: 10)
        sub.textColor = .secondaryLabelColor
        sub.frame = NSRect(x: 20, y: 56, width: 440, height: 32)
        sub.alignment = .center
        sub.lineBreakMode = .byTruncatingMiddle

        let spinner = NSProgressIndicator(frame: NSRect(x: 228, y: 22, width: 24, height: 24))
        spinner.style = .spinning
        spinner.isIndeterminate = true
        spinner.startAnimation(nil)

        let content = NSView(frame: NSRect(origin: .zero, size: size))
        content.addSubview(title)
        content.addSubview(sub)
        content.addSubview(spinner)
        w.contentView = content
        w.center()
        w.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        progressWindow = w
        progressLabel = title
        return w
    }

    private func updateProgress(_ text: String) {
        progressLabel?.stringValue = text
    }

    private func closeProgressWindow() {
        progressWindow?.orderOut(nil)
        progressWindow = nil
        progressLabel = nil
    }

    @objc func openUI() {
        guard probe() else {
            if serverProcess?.isRunning == true, bootTimer != nil {
                progressWindow?.makeKeyAndOrderFront(nil)
            } else if portHasListener() {
                showPortConflict()
            } else {
                alert("服务未就绪", "可在菜单栏选择「重启服务」，或查看运行日志。")
            }
            return
        }
        showUI()
    }

    private func showUI() {
        NSWorkspace.shared.open(guiURL)
    }

    @objc func openLog() {
        NSWorkspace.shared.open(URL(fileURLWithPath: logFile()))
    }

    @objc func quit() {
        NSApp.terminate(nil)
    }

    // MARK: - 运行环境

    /// 环境缺失时的入口：自带环境包就直接问，否则给出手动选项。
    private func fetchOrExplainEnvironment() {
        if let payload = bundledPayload() {
            let a = NSAlert()
            a.messageText = "首次启动需要安装运行环境"
            a.informativeText = """
                将在 \(envDir()) 解压约 900 MB 的 Python 环境（通常 10–30 秒），只需安装一次。

                安装包：\((payload as NSString).lastPathComponent)
                """
            a.addButton(withTitle: "安装")
            a.addButton(withTitle: "退出")
            if a.runModal() == .alertFirstButtonReturn {
                installEnvironment(payload: payload)
            } else {
                NSApp.terminate(nil)
            }
            return
        }

        let a = NSAlert()
        a.messageText = "未找到 pdf2zh 运行环境"
        a.informativeText = """
            pdf2zh 需要 \(envDir())。

            · 已下载环境包（pdf2zh-env-*.tar.zst）：点「选择环境包…」直接安装
            · 只有 App 外壳：请改用自带环境的完整版 DMG（make dmg-full）
            · 从源码安装：在项目目录执行 make install
            """
        a.addButton(withTitle: "选择环境包…")
        a.addButton(withTitle: "退出")
        if a.runModal() == .alertFirstButtonReturn {
            choosePayload { [weak self] payload in
                self?.installEnvironment(payload: payload)
            }
        } else {
            NSApp.terminate(nil)
        }
    }

    private func choosePayload(completion: @escaping (String) -> Void) {
        let panel = NSOpenPanel()
        panel.message = "选择 pdf2zh 离线环境包（pdf2zh-env-*.tar.zst）"
        panel.prompt = "安装"
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.allowedContentTypes = ["zst", "gz", "tgz"].compactMap { UTType(filenameExtension: $0) }
        panel.begin { resp in
            guard resp == .OK, let url = panel.url else {
                NSApp.terminate(nil)
                return
            }
            completion(url.path)
        }
        panel.makeKeyAndOrderFront(nil)
    }

    private func installEnvironment(payload: String) {
        setStatus("安装中")
        _ = showInstallingWindow(payload: payload)
        DispatchQueue.global(qos: .userInitiated).async {
            var failure: String?
            do {
                try AppDelegate.extractEnvironment(payload: payload)
            } catch {
                failure = error.localizedDescription
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                if let failure {
                    self.closeProgressWindow()
                    self.setStatus("失败")
                    self.alert("运行环境安装失败", "\(failure)\n\n可手动执行：\n./scripts/import-env.sh <环境包>")
                    NSApp.terminate(nil)
                } else {
                    self.updateProgress("运行环境已就绪，正在首次启动服务…（首次约 1 分钟，之后约 5 秒）")
                    self.setStatus("启动中")
                    self.startServer()
                }
            }
        }
    }

    static func extractEnvironment(payload: String) throws {
        guard let importer = Bundle.main.url(forResource: "import-env", withExtension: "sh") else {
            throw NSError(domain: "pdf2zh", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "App 缺少环境安装脚本，请重新安装。"
            ])
        }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/bash")
        p.arguments = [importer.path, payload, "--replace"]
        var env = ProcessInfo.processInfo.environment
        env["PDF2ZH_ENV_DIR"] = envDir()
        env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        p.environment = env
        let output = Pipe()
        p.standardError = output
        p.standardOutput = output
        try p.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()

        guard p.terminationStatus == 0 else {
            let detail = String(data: data, encoding: .utf8) ?? ""
            throw NSError(domain: "pdf2zh", code: Int(p.terminationStatus), userInfo: [
                NSLocalizedDescriptionKey: "环境安装失败（退出码 \(p.terminationStatus)）：\n\(detail)"
            ])
        }
    }

    // MARK: - Server

    func probe() -> Bool {
        let configURL = guiURL.appendingPathComponent("config")
        let result = ProbeResult()
        let sem = DispatchSemaphore(value: 0)
        let req = URLRequest(url: configURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 1.5)
        let task = URLSession.shared.dataTask(with: req) { data, resp, _ in
            defer { sem.signal() }
            if let h = resp as? HTTPURLResponse, h.statusCode == 200, h.url == configURL,
               let data, let config = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               config["title"] as? String == serviceTitle {
                result.markReady()
            }
        }
        task.resume()
        guard sem.wait(timeout: .now() + 2.0) == .success else {
            task.cancel()
            return false
        }
        return result.isReady()
    }

    private func portHasListener() -> Bool {
        let handle = socket(AF_INET, SOCK_STREAM, 0)
        guard handle >= 0 else { return false }
        defer { close(handle) }
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = in_port_t(appPort).bigEndian
        address.sin_addr.s_addr = inet_addr(loopbackAddress)
        return withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(handle, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) == 0
            }
        }
    }

    private func showPortConflict() {
        setStatus("端口占用")
        alert("无法启动服务", "端口 \(appPort) 已被其他服务占用。请先关闭该服务，再重启 pdf2zh。")
    }

    func startServer() {
        let binary = envPython()
        guard hasRuntime() else {
            alert("找不到运行环境",
                  "未找到可用的 Python 或 pdf2zh：\(envDir())。\n请使用完整版 DMG，或在项目目录执行 make install。")
            NSApp.terminate(nil)
            return
        }
        guard let launcher = Bundle.main.url(forResource: "launch_gui", withExtension: "py") else {
            alert("缺少桌面启动脚本", "请重新安装 pdf2zh.app。")
            NSApp.terminate(nil)
            return
        }

        setStatus("启动中")
        let p = Process()
        p.executableURL = URL(fileURLWithPath: binary)
        p.arguments = ["-I", "-u", launcher.path, String(appPort)]
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "\(envDir())/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        p.environment = env
        p.currentDirectoryURL = URL(fileURLWithPath: homeDir())

        FileManager.default.createFile(atPath: logFile(), contents: nil)
        if let fh = try? FileHandle(forWritingTo: URL(fileURLWithPath: logFile())) {
            fh.seekToEndOfFile()
            p.standardOutput = fh
            p.standardError = fh
        }

        do {
            try p.run()
        } catch {
            alert("服务启动失败", "\(error.localizedDescription)\n路径：\(binary)")
            NSApp.terminate(nil)
            return
        }

        serverProcess = p
        bootTicks = 0

        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] t in
            guard let self else { return }
            self.bootTicks += 1
            if self.serverProcess?.isRunning == true, self.probe() {
                t.invalidate()
                self.bootTimer = nil
                self.closeProgressWindow()
                self.setStatus("译")
                self.showUI()
            } else if !(self.serverProcess?.isRunning ?? false) {
                t.invalidate()
                self.bootTimer = nil
                self.closeProgressWindow()
                if self.portHasListener() {
                    self.showPortConflict()
                } else {
                    self.setStatus("失败")
                    self.alert("服务已退出", "详情见日志：\(logFile())")
                }
            } else if self.bootTicks > 240 {
                t.invalidate()
                self.bootTimer = nil
                self.closeProgressWindow()
                self.setStatus("超时")
                self.alert("启动超时", "服务 4 分钟内未就绪，详情见日志：\(logFile())")
            }
        }
        bootTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    @objc func restart() {
        stopServer()
        if portHasListener() {
            showPortConflict()
            return
        }
        startServer()
    }

    func stopServer() {
        bootTimer?.invalidate()
        bootTimer = nil
        let previous = serverProcess
        serverProcess = nil
        guard let p = previous, p.isRunning else { return }
        p.terminate()
        let deadline = Date().addingTimeInterval(4)
        while p.isRunning && Date() < deadline { usleep(100_000) }
        if p.isRunning, kill(p.processIdentifier, SIGKILL) == 0 { p.waitUntilExit() }
    }
}

// 无界面安装环境：pdf2zh --install-env <环境包>（安装脚本 / CI / 排错用）
let cliArgs = CommandLine.arguments
if let idx = cliArgs.firstIndex(of: "--install-env") {
    guard cliArgs.count > idx + 1 else {
        FileHandle.standardError.write(Data("用法：pdf2zh --install-env <pdf2zh-env-*.tar.gz 或 *.tar.zst>\n".utf8))
        exit(2)
    }
    do {
        try AppDelegate.extractEnvironment(payload: cliArgs[idx + 1])
        print("运行环境已就绪：\(envDir())")
        exit(0)
    } catch {
        FileHandle.standardError.write(Data("安装失败：\(error.localizedDescription)\n".utf8))
        exit(1)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
