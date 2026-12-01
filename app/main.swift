import Cocoa

let appPort = 7860
let guiURL = URL(string: "http://localhost:7860")!

func homeDir() -> String { NSHomeDirectory() }
func envBinary() -> String { "\(homeDir())/.venvs/pdf2zh/bin/pdf2zh" }
func logFile() -> String { "\(homeDir())/Library/Logs/pdf2zh/pdf2zh.log" }

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var serverProcess: Process?
    private var ownsServer = false
    private var bootTimer: Timer?
    private var bootTicks = 0

    // MARK: - Lifecycle

    func applicationDidFinishLaunching(_ note: Notification) {
        NSApp.setActivationPolicy(.regular)
        setupStatusItem()
        try? FileManager.default.createDirectory(
            atPath: "\(homeDir())/Library/Logs/pdf2zh",
            withIntermediateDirectories: true)

        if probe() {
            ownsServer = false
            setStatus("译")
            openUI()
        } else {
            startServer()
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

    @objc func openUI() {
        NSWorkspace.shared.open(guiURL)
    }

    @objc func openLog() {
        NSWorkspace.shared.open(URL(fileURLWithPath: logFile()))
    }

    @objc func quit() {
        NSApp.terminate(nil)
    }

    // MARK: - Server

    func probe() -> Bool {
        var ok = false
        let sem = DispatchSemaphore(value: 0)
        var req = URLRequest(url: guiURL)
        req.timeoutInterval = 1.5
        let task = URLSession.shared.dataTask(with: req) { _, resp, _ in
            if let h = resp as? HTTPURLResponse, h.statusCode == 200 { ok = true }
            sem.signal()
        }
        task.resume()
        _ = sem.wait(timeout: .now() + 2.0)
        return ok
    }

    func startServer() {
        let binary = envBinary()
        guard FileManager.default.isExecutableFile(atPath: binary) else {
            alert("找不到运行环境",
                  "未找到 \(binary)。\n请先安装 pdf2zh 的 Python 环境（详见 ~/pdf2zh-test/README.md）。")
            NSApp.terminate(nil)
            return
        }

        setStatus("启动中")
        let p = Process()
        p.executableURL = URL(fileURLWithPath: binary)
        p.arguments = ["-i"]
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "\(homeDir())/.venvs/pdf2zh/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        env["PYTHONUNBUFFERED"] = "1"
        // gradio 用 inbrowser=True 自己会开一次浏览器，这里把它换成空操作，
        // 只由本 App 打开页面，避免出现两个重复的启动页。
        env["BROWSER"] = "/usr/bin/true"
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
        ownsServer = true
        bootTicks = 0

        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] t in
            guard let self else { return }
            self.bootTicks += 1
            if self.probe() {
                t.invalidate()
                self.bootTimer = nil
                self.setStatus("译")
                self.openUI()
            } else if !(self.serverProcess?.isRunning ?? false) {
                t.invalidate()
                self.bootTimer = nil
                self.setStatus("失败")
                self.alert("服务已退出", "详情见日志：\(logFile())")
            } else if self.bootTicks > 240 {
                t.invalidate()
                self.bootTimer = nil
                self.setStatus("超时")
                self.alert("启动超时", "服务 4 分钟内未就绪，详情见日志：\(logFile())")
            }
        }
        bootTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    @objc func restart() {
        stopServer()
        if probe() {
            alert("无法重启", "端口 7860 仍被占用，可能还有其他 pdf2zh 进程在运行。")
            return
        }
        startServer()
    }

    func stopServer() {
        guard ownsServer, let p = serverProcess, p.isRunning else { return }
        p.terminate()
        let deadline = Date().addingTimeInterval(4)
        while p.isRunning && Date() < deadline { usleep(100_000) }
        if p.isRunning { kill(p.processIdentifier, SIGKILL) }
        serverProcess = nil
        ownsServer = false
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
