import Cocoa
import Foundation

private final class FlippedCanvasView: NSView {
    override var isFlipped: Bool { true }
}

private func descendantThreadRow(in view: NSView, threadID: String) -> ThreadRowView? {
    if let row = view as? ThreadRowView, row.representedThreadID == threadID {
        return row
    }
    for child in view.subviews {
        if let row = descendantThreadRow(in: child, threadID: threadID) {
            return row
        }
    }
    return nil
}

private func printThreads() {
    let items = ReadStateStore()
        .visibleThreads(from: CodexActivityReader().read(limit: taskBarCandidateThreadLimit))
        .sorted(by: stableThreadOrder)
        .limitedForTaskBar(limit: taskBarVisibleThreadLimit)
    if items.isEmpty {
        print("No running or unread Codex, Gemini, Claude, or OpenCode turns")
        return
    }
    func printItem(_ item: CodexThreadItem, prefix: String = "") {
        let folder = shortFolderName(item.cwd)
        let timing = item.status == .running
            ? item.startedAt.map { "elapsed \(durationSince($0))" } ?? relative(item.lastActivity)
            : relative(item.lastActivity)
        let preview = item.preview.map { "\t\($0)" } ?? ""
        let label = item.isSubtask ? "Subtask \(statusLabel(item.status))" : statusLabel(item.status)
        let identity = item.isSubtask
            ? [item.agentNickname, item.agentPath].compactMap { $0 }.joined(separator: " · ")
            : item.title
        let plan = item.plan.map { "\tplan=\($0.displayedStepNumber)/\($0.steps.count)" } ?? ""
        let usage = "\tturns=\(item.turns)\tmodel=\(item.model ?? "-")"
            + "\ttokens=\(item.tokenBreakdown.displayTotal.map(String.init) ?? "-")"
            + "\tin=\(item.tokenBreakdown.input)\tcached=\(item.tokenBreakdown.cachedInput)\tout=\(item.tokenBreakdown.output)"
        print("\(prefix)\(label)\t\(timing)\t\(folder)\t\(identity)\t\(item.id)\t\(item.source)\(usage)\(preview)\(plan)")
    }
    for item in items.primaryThreads {
        printItem(item)
        for subtask in items.subtasks(parentID: item.id) {
            printItem(subtask, prefix: "  ↳ ")
        }
    }
}

private func testPlanParser() {
    let arguments = #"{"explanation":"fixture","plan":[{"step":"读取数据","status":"completed"},{"step":"实现界面","status":"in_progress"},{"step":"验证结果","status":"pending"}]}"#
    let payload: [String: Any] = [
        "type": "function_call",
        "name": "update_plan",
        "arguments": arguments
    ]
    let object: [String: Any] = [
        "type": "response_item",
        "payload": payload
    ]
    guard let data = try? JSONSerialization.data(withJSONObject: object),
          let line = String(data: data, encoding: .utf8),
          let plan = parseTaskPlanFunctionCall(line),
          plan.steps.count == 3,
          plan.displayedStepNumber == 2,
          Int(round(plan.progress * 100)) == 67,
          plan.currentStepText == "实现界面" else {
        fputs("plan parser self-test failed\n", stderr)
        exit(1)
    }
    let customPayload: [String: Any] = [
        "type": "custom_tool_call",
        "name": "exec",
        "input": #"const result = await tools.update_plan({explanation:"fixture",plan:[{step:"读取数据",status:"completed"},{step:"实现界面",status:"in_progress"},{step:"验证结果",status:"pending"}]});"#
    ]
    let customObject: [String: Any] = [
        "type": "response_item",
        "payload": customPayload
    ]
    guard let customData = try? JSONSerialization.data(withJSONObject: customObject),
          let customLine = String(data: customData, encoding: .utf8),
          let customPlan = parseTaskPlan(inRolloutLine: customLine),
          customPlan.steps.count == 3,
          customPlan.displayedStepNumber == 2,
          customPlan.currentStepText == "实现界面" else {
        fputs("custom tool plan parser self-test failed\n", stderr)
        exit(1)
    }
    let temporaryURL = FileManager.default.temporaryDirectory
        .appendingPathComponent("task-bar-plan-\(UUID().uuidString).jsonl")
    defer { try? FileManager.default.removeItem(at: temporaryURL) }
    let filler = String(repeating: "x", count: 600 * 1024)
    let fixture = [
        #"{"type":"event_msg","payload":{"type":"agent_message","message":"\#(filler)"}}"#,
        customLine,
        #"{"type":"event_msg","payload":{"type":"agent_message","message":"\#(filler)"}}"#
    ].joined(separator: "\n") + "\n"
    do {
        try Data(fixture.utf8).write(to: temporaryURL)
    } catch {
        fputs("plan history self-test fixture failed: \(error)\n", stderr)
        exit(1)
    }
    guard let recovered = latestTaskPlan(inRollout: temporaryURL),
          recovered.steps.count == 3,
          recovered.displayedStepNumber == 2 else {
        fputs("plan history self-test failed\n", stderr)
        exit(1)
    }
    print("plan parser self-test passed: \(plan.displayedStepNumber)/\(plan.steps.count), custom tool and restart recovery passed")
}

private func testTaskLaunchRouting() {
    guard codexThreadLaunchTarget(source: "vscode", historyMode: "paginated") == .codexDesktop,
          codexThreadLaunchTarget(source: "vscode", historyMode: " PAGINATED ") == .codexDesktop,
          codexThreadLaunchTarget(source: "vscode", historyMode: "legacy") == .codexDesktop,
          codexThreadLaunchTarget(source: "vscode") == .codexDesktop,
          codexThreadLaunchTarget(source: " VSCode ") == .codexDesktop,
          codexThreadLaunchTarget(source: "desktop") == .codexDesktop,
          codexThreadLaunchTarget(source: nil) == .codexDesktop,
          codexThreadKind("guardian_review") == .internalApproval,
          codexThreadKind(" GUARDIAN_REVIEW ") == .internalApproval,
          codexThreadKind("subagent") == .subtask,
          codexThreadKind(nil) == .root,
          sourceLabel(mockTaskBarThreads().first { $0.source == "vscode" }
              ?? mockTaskBarThreads()[0]) == "Codex" else {
        fputs("task launch routing self-test failed\n", stderr)
        exit(1)
    }
    // Reproduce the visible-row failure, including metadata-only running reviews
    // and the older model-only form. Ordinary tasks may legitimately return JSON.
    func fixture(_ id: String, kind: CodexThreadKind, model: String? = nil,
                 preview: String? = nil, parentID: String? = nil) -> CodexThreadItem {
        CodexThreadItem(
            id: id, title: id, preview: preview, cwd: nil,
            lastActivity: Date(), startedAt: nil, externalReadAt: nil,
            status: .running, turns: 1, compressionCount: nil, source: "logs",
            isExplicitUnread: false, codexUpdatedAt: nil, tokensUsed: nil,
            tokenBreakdown: TokenBreakdown(), model: model, threadKind: kind,
            parentThreadID: parentID, agentNickname: nil, agentPath: nil,
            plan: nil, launchTarget: .codexDesktop
        )
    }
    let approvalJSON = #"{"outcome":"allow"}"#
    let fixtures = [
        fixture("guardian", kind: codexThreadKind("guardian_review")),
        fixture("model-only", kind: .root, model: "codex-auto-review"),
        fixture("parent", kind: .root, preview: approvalJSON),
        fixture("child", kind: .subtask, parentID: "parent"),
        fixture("old-approval", kind: .subtask, preview: approvalJSON, parentID: "parent")
    ]
    let visible = fixtures.limitedForTaskBar(limit: 1)
    guard fixtures.primaryThreads.map(\.id) == ["parent"],
          Set(visible.map(\.id)) == Set(["parent", "child"]),
          visible.subtasks(parentID: "parent").map(\.id) == ["child"] else {
        fputs("internal approval visibility self-test failed\n", stderr)
        exit(1)
    }

    // Verify Markdown stripping for previews & Gemini/Antigravity source routing.
    let markdownSample = "**建议用 Codex 这套测试。** 查看 `v1049` 与 [PR #298](https://example.com) # 标题"
    let stripped = stripMarkdownForPreview(markdownSample)
    guard stripped == "建议用 Codex 这套测试。 查看 v1049 与 PR #298 # 标题",
          !stripped.contains("**"),
          !stripped.contains("`"),
          stripMarkdownForPreview("### **标题**\n> 引用内容") == "标题 引用内容" else {
        fputs("markdown stripping self-test failed: \(stripped)\n", stderr)
        exit(1)
    }
    let geminiFixture = CodexThreadItem(
        id: "antigravity:test-1", title: "Gemini fixture", preview: nil, cwd: "/Users/demo/Projects/CodexTokenMeter",
        lastActivity: Date(), startedAt: nil, externalReadAt: nil,
        status: .running, turns: 2, compressionCount: nil, source: "antigravity",
        isExplicitUnread: false, codexUpdatedAt: nil, tokensUsed: 120_000,
        tokenBreakdown: TokenBreakdown(), model: "gemini-4-neon-high", threadKind: .root,
        parentThreadID: nil, agentNickname: nil, agentPath: nil, plan: nil, launchTarget: .codexDesktop
    )
    guard isAntigravityThread(geminiFixture),
          sourceLabel(geminiFixture) == "Gemini",
          tooltipModelName("gemini-4-neon-high") == "Gemini 4 Neon" else {
        fputs("gemini source routing self-test failed\n", stderr)
        exit(1)
    }
    print("task launch routing self-test passed: internal approvals hidden; ordinary roots and children preserved; markdown preview stripping and Gemini routing passed")
}

private func testClosedPipeWrite() {
    let pipe = Pipe()
    try? pipe.fileHandleForReading.close()
    let writeSucceeded = TaskBarProcessRunner.write(
        Data("closed pipe".utf8),
        toPipe: pipe.fileHandleForWriting
    )
    try? pipe.fileHandleForWriting.close()
    guard !writeSucceeded else {
        fputs("closed pipe self-test failed: write unexpectedly succeeded\n", stderr)
        exit(1)
    }
    print("closed pipe self-test passed: EPIPE handled without SIGPIPE termination")
}

private func testHoverCost() {
    let luna = CodexThreadItem(
        id: "cost-fixture", title: "cost-fixture", preview: nil, cwd: nil,
        lastActivity: Date(), startedAt: nil, externalReadAt: nil,
        status: .unread, turns: 1, compressionCount: nil, source: "codex",
        isExplicitUnread: false, codexUpdatedAt: nil, tokensUsed: 2_000_000,
        tokenBreakdown: TokenBreakdown(
            input: 1_500_000, cachedInput: 500_000, output: 500_000,
            reasoningOutput: 100_000, total: 2_000_000, hasDetailedCounters: true
        ),
        model: "gpt-5.6-luna", threadKind: .root, parentThreadID: nil,
        agentNickname: nil, agentPath: nil, plan: nil, launchTarget: .codexDesktop
    )
    let gemini = CodexThreadItem(
        id: "antigravity:cost-fixture", title: "gemini-cost", preview: nil, cwd: nil,
        lastActivity: Date(), startedAt: nil, externalReadAt: nil,
        status: .running, turns: 2, compressionCount: nil, source: "antigravity",
        isExplicitUnread: false, codexUpdatedAt: nil, tokensUsed: 2_000_000,
        tokenBreakdown: TokenBreakdown(
            input: 1_500_000, cachedInput: 600_000, output: 500_000,
            reasoningOutput: 0, total: 2_000_000, hasDetailedCounters: true
        ),
        model: "gemini-4-neon-high", threadKind: .root, parentThreadID: nil,
        agentNickname: nil, agentPath: nil, plan: nil, launchTarget: .codexDesktop
    )
    guard let lunaValue = TaskCostEstimator.usdValue(for: luna),
          abs(lunaValue - 0.81) < 0.000_001,
          TaskCostEstimator.displayUSD(lunaValue) == "USD 0.8100",
          tooltipRow(for: .cost, item: luna)?.value == "USD 0.8100",
          let geminiValue = TaskCostEstimator.usdValue(for: gemini),
          abs(geminiValue - 10.29) < 0.000_001,
          TaskCostEstimator.displayUSD(geminiValue) == "USD 10.29",
          tooltipRow(for: .cost, item: gemini)?.value == "USD 10.29" else {
        let lv = TaskCostEstimator.usdValue(for: luna).map { String($0) } ?? "nil"
        let gv = TaskCostEstimator.usdValue(for: gemini).map { String($0) } ?? "nil"
        fputs("hover cost self-test failed (luna=\(lv), gemini=\(gv))\n", stderr)
        exit(1)
    }
    print("hover cost self-test passed: cached input and output priced as API equivalent (Codex + Gemini)")
}

private func mockTaskBarThreads() -> [CodexThreadItem] {
    func item(
        id: String,
        title: String,
        preview: String,
        status: ThreadRunStatus,
        ago: TimeInterval,
        source: String,
        kind: CodexThreadKind = .root,
        parentID: String? = nil,
        nickname: String? = nil,
        agentPath: String? = nil,
        plan: TaskPlan? = nil,
        launchTarget: TaskLaunchTarget = .codexDesktop,
        model: String = "gpt-5-codex",
        cwd: String = "/Users/demo/Projects/CodexTokenMeter"
    ) -> CodexThreadItem {
        CodexThreadItem(
            id: id,
            title: title,
            preview: preview,
            cwd: cwd,
            lastActivity: Date().addingTimeInterval(-ago),
            startedAt: Date().addingTimeInterval(-ago),
            externalReadAt: nil,
            status: status,
            turns: 12,
            compressionCount: nil,
            source: source,
            isExplicitUnread: status == .unread,
            codexUpdatedAt: nil,
            tokensUsed: 1_100_000,
            tokenBreakdown: TokenBreakdown(
                input: 1_000_000,
                cachedInput: 600_000,
                output: 100_000,
                reasoningOutput: 20_000,
                total: 1_100_000,
                hasDetailedCounters: true
            ),
            model: model,
            threadKind: kind,
            parentThreadID: parentID,
            agentNickname: nickname,
            agentPath: agentPath,
            plan: plan,
            launchTarget: launchTarget
        )
    }
    let demoPlan = TaskPlan(
        explanation: "正在验证正式匹配的多竞品处理",
        steps: [
            TaskPlanStep(text: "梳理正式匹配现有多路召回与 small match 召回入口", status: .completed),
            TaskPlanStep(text: "设计并实现 small match 主产品与竞品多路召回及来源归因", status: .completed),
            TaskPlanStep(text: "补充单元与回归测试，覆盖去重、来源优先级、name/url 返回", status: .completed),
            TaskPlanStep(text: "运行 Arachne 目标测试及相关回归测试", status: .inProgress),
            TaskPlanStep(text: "整理改动、测试证据与后续测试环境验证项", status: .pending)
        ]
    )
    return [
        item(id: "codex:1", title: "我想上线 1049，1063 和 1067 还在和业务对齐", preview: "**建议用 Codex 这套测试。** 它交付的是你选定的 **v1049**，并已通过 `PR #298` 合并到 `main`。", status: .unread, ago: 75, source: "vscode", launchTarget: .visualStudioCode, model: "gpt-6.2-sol", cwd: "/Users/demo/Projects/CampaignStrategy"),
        item(id: "antigravity:ui-polish", title: "优化 Task Bar UI 与接入 Gemini 活跃任务", preview: "已完成 **Antigravity** 只读 SQLite 接入，正在运行 `build_petbar.sh` 与截图验收。", status: .running, ago: 185, source: "antigravity", plan: demoPlan, model: "gemini-4-neon-high", cwd: "/Users/demo/Projects/CodexTokenMeter"),
        item(id: "codex:poster", title: "我在川西行程之前做了个地图，帮忙加上一键最短路径", preview: "我会用 `generate-trip-map` 增加独立的“一键最短路径”按钮。", status: .running, ago: 482, source: "codex", plan: demoPlan, model: "gpt-6.2-astra", cwd: "/Users/demo/Projects/trip-map"),
        item(id: "codex:campaign", title: "等待确认测试环境发布窗口", preview: "测试 Mongo 查询已完成，等待确认是否合并 `test_base` 并触发部署。", status: .waiting, ago: 888, source: "codex", model: "gpt-6.1-sol", cwd: "/Users/demo/Projects/Arachne"),
        item(id: "codex:poster:wall", title: "构思 Codex 对战 Claude 海报", preview: "正在完善限额墙方案。", status: .running, ago: 86, source: "codex", kind: .subtask, parentID: "codex:poster", nickname: "Kepler", agentPath: "/root/poster_wall"),
        item(id: "codex:poster:kickdoor", title: "构思 Codex 对战 Claude 海报", preview: "踢门方案已经完成。", status: .unread, ago: 250, source: "codex", kind: .subtask, parentID: "codex:poster", nickname: "Locke", agentPath: "/root/poster_kickdoor"),
        item(id: "codex:poster:knockout", title: "构思 Codex 对战 Claude 海报", preview: "击倒方案已经完成。", status: .unread, ago: 280, source: "codex", kind: .subtask, parentID: "codex:poster", nickname: "Mill", agentPath: "/root/poster_knockout")
    ]
}

private func renderTaskBar(to path: String, showPlanHover: Bool = false, showRowHover: Bool = false) {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)

    var mock = mockTaskBarThreads().sorted(by: stableThreadOrder)
    if showPlanHover {
        mock = mock.filter { !$0.isSubtask }
    }
    if let countArg = CommandLine.arguments.first(where: { $0.hasPrefix("--count=") }),
       let count = Int(countArg.dropFirst("--count=".count)) {
        mock = Array(mock.prefix(max(0, count)))
    }
    let primary = mock.primaryThreads
    let running = primary.filter { $0.status == .running }.count
    let waiting = primary.filter { $0.status == .waiting }.count
    let unread = primary.filter { $0.status == .unread }.count

    let tabArg = CommandLine.arguments.first { $0.hasPrefix("--tab=") }.map { String($0.dropFirst(6)) }
    let selectedTab: TaskBarTab
    switch tabArg {
    case "running": selectedTab = .running
    case "waiting": selectedTab = .waiting
    case "done": selectedTab = .done
    default: selectedTab = .all
    }
    let layoutArg = CommandLine.arguments.first { $0.hasPrefix("--layout=") }.map { String($0.dropFirst(9)) }
    let renderRowLayout: TaskRowLayoutStyle
    switch layoutArg {
    case "standard": renderRowLayout = .standard
    case "compact": renderRowLayout = .compact
    default: renderRowLayout = TaskBarSettings.rowLayout
    }
    let content = TaskBarPopoverContentView(
        threads: mock,
        runningCount: running,
        waitingCount: waiting,
        unreadCount: unread,
        selectedTab: selectedTab,
        showPlatformLabels: true,
        rowLayout: renderRowLayout,
        onOpenThread: { _ in },
        onDismissThread: { _ in },
        onTogglePin: { _ in },
        collapsedThreadIDs: [],
        onSetSubtasksExpanded: { _, _ in },
        onSelectTab: { _ in },
        onOpenSettings: {},
        onQuit: {},
        initialSize: nil,
        usesExternalSurface: TaskBarBuild.isBeta,
        onResize: { _, _ in }
    )

    let renderedView: NSView
    if showPlanHover,
       let planItem = mock.first(where: { $0.plan != nil }),
       let plan = planItem.plan {
        let planView = taskPlanPreviewView(for: plan)
        let contentSize = content.frame.size
        let size = NSSize(
            width: contentSize.width + planView.frame.width - 12,
            height: max(contentSize.height, planView.frame.height)
        )
        let canvas = FlippedCanvasView(frame: NSRect(origin: .zero, size: size))
        canvas.wantsLayer = true
        canvas.layer?.backgroundColor = NSColor.clear.cgColor
        content.frame = NSRect(
            x: 0,
            y: (size.height - contentSize.height) / 2,
            width: contentSize.width,
            height: contentSize.height
        )
        canvas.addSubview(content)
        canvas.addSubview(planView)
        canvas.layoutSubtreeIfNeeded()
        content.layoutSubtreeIfNeeded()
        let row = descendantThreadRow(in: content, threadID: planItem.id)
        row?.setRenderPreviewHovering(true)
        row?.needsDisplay = true
        let rowRect = row.map { $0.convert($0.bounds, to: content) }
        let desiredY = content.frame.minY
            + (rowRect?.midY ?? contentSize.height / 2)
            - planView.frame.height / 2
        planView.frame.origin = NSPoint(
            x: contentSize.width - 12,
            y: min(max(0, desiredY), size.height - planView.frame.height)
        )
        renderedView = canvas
    } else {
        renderedView = content
        if showRowHover,
           let item = mock.primaryThreads.first(where: { selectedTab.matches($0.status) }),
           let row = descendantThreadRow(in: content, threadID: item.id) {
            row.setRenderPreviewHovering(true)
            row.needsDisplay = true
        }
    }
    let size = renderedView.frame.size
    let window = NSWindow(
        contentRect: NSRect(origin: .zero, size: size),
        styleMask: [.borderless],
        backing: .buffered,
        defer: false
    )
    window.appearance = NSAppearance(named: .darkAqua)
    window.contentView = renderedView
    window.setFrameOrigin(NSPoint(x: -10_000, y: -10_000))
    window.orderFront(nil)
    defer { window.orderOut(nil) }
    renderedView.frame = NSRect(origin: .zero, size: size)
    renderedView.layoutSubtreeIfNeeded()
    renderedView.needsDisplay = true
    renderedView.display()
    window.displayIfNeeded()
    RunLoop.current.run(until: Date().addingTimeInterval(0.08))
    renderedView.layoutSubtreeIfNeeded()
    window.displayIfNeeded()
    func displayHierarchy(_ view: NSView) {
        view.needsDisplay = true
        view.display()
        view.subviews.forEach(displayHierarchy)
    }
    displayHierarchy(renderedView)

    let scale = NSScreen.main?.backingScaleFactor ?? 2
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: Int(size.width * scale),
        pixelsHigh: Int(size.height * scale),
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ), let context = NSGraphicsContext(bitmapImageRep: rep), let layer = renderedView.layer else {
        print("render failed: no bitmap rep")
        return
    }
    rep.size = size
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    context.cgContext.scaleBy(x: scale, y: scale)
    context.cgContext.translateBy(x: 0, y: size.height)
    context.cgContext.scaleBy(x: 1, y: -1)
    layer.render(in: context.cgContext)
    NSGraphicsContext.restoreGraphicsState()
    guard let data = rep.representation(using: .png, properties: [:]) else {
        print("render failed: no png data")
        return
    }
    do {
        try data.write(to: URL(fileURLWithPath: path))
        print("wrote \(path) (\(Int(size.width))x\(Int(size.height)))")
    } catch {
        print("render failed: \(error)")
    }
}

private func renderTaskBarSettings(to path: String) {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let settings = TaskBarSettingsView(onSettingsChanged: {})
    do {
        try settings.writePreview(to: path)
        print("wrote \(path) (\(Int(settings.bounds.width))x\(Int(settings.bounds.height)))")
    } catch {
        fputs("settings render failed: \(error)\n", stderr)
        exit(1)
    }
}

private func renderTaskBarHoverSettings(to path: String) {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let settings = TaskBarSettingsView(onSettingsChanged: {})
    do {
        try settings.writeHoverPreview(to: path)
        print("wrote \(path) (\(Int(settings.bounds.width))x\(Int(settings.bounds.height)))")
    } catch {
        fputs("hover settings render failed: \(error)\n", stderr)
        exit(1)
    }
}

private func renderTaskBarTooltip(to path: String) {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    guard let item = mockTaskBarThreads().first else {
        fputs("tooltip render failed: no fixture\n", stderr)
        exit(1)
    }
    do {
        try writeThreadTooltipPreview(for: item, to: path)
        print("wrote \(path)")
    } catch {
        fputs("tooltip render failed: \(error)\n", stderr)
        exit(1)
    }
}

if CommandLine.arguments.contains("--self-test-plan-parser") {
    testPlanParser()
} else if CommandLine.arguments.contains("--self-test-task-routing") {
    testTaskLaunchRouting()
} else if CommandLine.arguments.contains("--self-test-closed-pipe") {
    testClosedPipeWrite()
} else if CommandLine.arguments.contains("--self-test-hover-cost") {
    testHoverCost()
} else if CommandLine.arguments.contains("--print") {
    printThreads()
} else if let arg = CommandLine.arguments.first(where: { $0.hasPrefix("--render-taskbar=") }) {
    renderTaskBar(to: String(arg.dropFirst("--render-taskbar=".count)))
} else if let arg = CommandLine.arguments.first(where: { $0.hasPrefix("--render-taskbar-plan-hover=") }) {
    renderTaskBar(
        to: String(arg.dropFirst("--render-taskbar-plan-hover=".count)),
        showPlanHover: true
    )
} else if let arg = CommandLine.arguments.first(where: { $0.hasPrefix("--render-taskbar-row-hover=") }) {
    renderTaskBar(
        to: String(arg.dropFirst("--render-taskbar-row-hover=".count)),
        showRowHover: true
    )
} else if let arg = CommandLine.arguments.first(where: { $0.hasPrefix("--render-taskbar-settings=") }) {
    renderTaskBarSettings(to: String(arg.dropFirst("--render-taskbar-settings=".count)))
} else if let arg = CommandLine.arguments.first(where: { $0.hasPrefix("--render-taskbar-hover-settings=") }) {
    renderTaskBarHoverSettings(to: String(arg.dropFirst("--render-taskbar-hover-settings=".count)))
} else if let arg = CommandLine.arguments.first(where: { $0.hasPrefix("--render-taskbar-tooltip=") }) {
    renderTaskBarTooltip(to: String(arg.dropFirst("--render-taskbar-tooltip=".count)))
} else {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
