import SwiftUI
import ServiceManagement

struct PopoverView: View {
    @ObservedObject var vm: UsageViewModel
    @State private var showSettings = false

    var body: some View {
        Group {
            if showSettings {
                settingsContent
            } else {
                mainContent
            }
        }
        .frame(width: 280)
        .fixedSize(horizontal: false, vertical: true)
        .background(Color(NSColor.windowBackgroundColor))
        .task {
            if vm.isConfigured { await vm.loadData() }
        }
    }

    // MARK: - 主内容

    private var mainContent: some View {
        VStack(spacing: 0) {
            headerBar

            if !vm.isConfigured {
                Spacer().frame(height: 32)
                unconfiguredContent
                Spacer().frame(height: 32)
            } else {
                VStack(spacing: 8) {
                    if let error = vm.errorMessage {
                        errorBanner(error)
                    }
                    tokenCard
                    if vm.weeklyPercentage != nil {
                        weeklyCard
                    }
                    mcpCard
                    usageCard
                }
                .padding(.horizontal, 10)
                .padding(.top, 8)
                .padding(.bottom, 8)
            }

            Divider()
            actionBar
        }
    }

    // MARK: - 设置

    private var settingsContent: some View {
        VStack(spacing: 0) {
            HStack {
                Button { showSettings = false } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 11, weight: .semibold))
                        Text("设置")
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .foregroundColor(.primary)
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .hoverCursor(.pointingHand)
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    sectionHeader("API Key")
                    VStack(alignment: .leading, spacing: 8) {
                        SecureField("输入你的 API Key", text: $settingsInputKey)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 12))
                        HStack(spacing: 8) {
                            Button {
                                let key = settingsInputKey.trimmingCharacters(in: .whitespacesAndNewlines)
                                guard !key.isEmpty else { return }
                                vm.saveAPIKey(key)
                                showSettings = false
                                Task { await vm.loadData() }
                            } label: {
                                Text("保存")
                                    .font(.system(size: 12, weight: .medium))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 4)
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(settingsInputKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            .hoverCursor(.pointingHand)
                            if vm.isConfigured {
                                Button {
                                    vm.removeAPIKey()
                                    settingsInputKey = ""
                                } label: {
                                    Text("删除")
                                        .font(.system(size: 12, weight: .medium))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 4)
                                }
                                .buttonStyle(.bordered)
                                .foregroundColor(.red)
                                .hoverCursor(.pointingHand)
                            }
                        }
                    }

                    Divider()

                    sectionHeader("刷新间隔")
                    Picker("", selection: $refreshInterval) {
                        ForEach(RefreshInterval.allCases, id: \.self) { interval in
                            Text(interval.label).tag(interval)
                        }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: refreshInterval) { newValue in
                        vm.updateRefreshInterval(newValue.minutes)
                    }

                    Divider()

                    sectionHeader("系统")
                    Toggle("开机自启", isOn: $launchAtLogin)
                        .font(.system(size: 12))
                        .toggleStyle(.checkbox)
                        .onChange(of: launchAtLogin) { newValue in
                            toggleLaunchAtLogin(newValue)
                        }
                }
                .padding(12)
            }
        }
    }

    @State private var settingsInputKey = ""
    @State private var refreshInterval: RefreshInterval = .normal
    @State private var launchAtLogin: Bool = false

    private func initializeSettings() {
        refreshInterval = RefreshInterval(rawValue: vm.refreshInterval) ?? .normal
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    private func toggleLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            print("Launch at login error: \(error)")
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .foregroundColor(.secondary)
            .textCase(.uppercase)
    }

    private enum RefreshInterval: Int, CaseIterable {
        case fast = 5
        case normal = 30
        case slow = 60

        var label: String {
            switch self {
            case .fast: return "5 分钟"
            case .normal: return "30 分钟"
            case .slow: return "1 小时"
            }
        }

        var minutes: Int { rawValue }
    }

    // MARK: - 头部

    private var headerBar: some View {
        HStack {
            Text(vm.planLevel != nil ? "GLM \(vm.planLevel!)" : "GLM Usage")
                .font(.system(size: 14, weight: .bold))
            Spacer()
            if vm.isLoading {
                ProgressView()
                    .controlSize(.small)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    // MARK: - 未配置

    private var unconfiguredContent: some View {
        VStack(spacing: 12) {
            Image(systemName: "key.fill")
                .font(.system(size: 28))
                .foregroundColor(.secondary.opacity(0.5))
            Text("请先设置 API Key")
                .font(.system(size: 13))
                .foregroundColor(.secondary)
            Button {
                settingsInputKey = ""
                initializeSettings()
                showSettings = true
            } label: {
                Text("设置 API Key")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
    }

    // MARK: - 错误

    private func errorBanner(_ error: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(.orange)
                .font(.system(size: 12))
            Text(error)
                .font(.system(size: 11))
                .foregroundColor(.secondary)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.red.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    // MARK: - Token 5h 卡片

    private var tokenCard: some View {
        card {
            HStack {
                Label("Token · 5h", systemImage: "bolt.fill")
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                if let pct = vm.tokenPercentage {
                    Text(String(format: "%.1f%%", pct))
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundColor(colorForPct(pct))
                }
            }
            if let pct = vm.tokenPercentage {
                progressBar(pct).padding(.top, 6)
            }
            if let reset = vm.tokenResetTime {
                resetLabel(reset)
            }
        }
    }

    // MARK: - Token 每周卡片

    private var weeklyCard: some View {
        card {
            HStack {
                Label("Token · 每周", systemImage: "bolt.horizontal.fill")
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                if let pct = vm.weeklyPercentage {
                    Text(String(format: "%.1f%%", pct))
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundColor(colorForPct(pct))
                }
            }
            if let pct = vm.weeklyPercentage {
                progressBar(pct).padding(.top, 6)
            }
            if let reset = vm.weeklyResetTime {
                resetLabel(reset)
            }
        }
    }

    // MARK: - MCP 卡片

    private var mcpCard: some View {
        card {
            HStack {
                Label("MCP · 每月", systemImage: "puzzlepiece.fill")
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                if let used = vm.mcpUsed, let total = vm.mcpTotal {
                    Text("\(used) / \(total)")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundColor(.secondary)
                }
            }
            if let used = vm.mcpUsed, let total = vm.mcpTotal, let u = Double(used), let t = Double(total), t > 0 {
                progressBar(u / t * 100).padding(.top, 6)
            }
            if let reset = vm.mcpResetTime {
                resetLabel(reset)
            }
        }
    }

    // MARK: - 用量卡片

    private var usageCard: some View {
        card {
            Label("使用量", systemImage: "chart.bar.fill")
                .font(.system(size: 12, weight: .semibold))

            VStack(spacing: 4) {
                usageRow(label: "今天", value: vm.todayUsage)
                Divider().padding(.horizontal, 4)
                usageRow(label: "近 7 天", value: vm.weekUsage)
                Divider().padding(.horizontal, 4)
                usageRow(label: "近 15 天", value: vm.fifteenDaysUsage)
            }
            .padding(.top, 6)
        }
    }

    // MARK: - 底部操作栏

    private var actionBar: some View {
        HStack {
            Button {
                Task { await vm.loadData() }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.clockwise")
                    Text("刷新")
                }
                .font(.system(size: 11))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundColor(.secondary)
            .disabled(vm.isLoading || !vm.isConfigured)
            .hoverCursor(.pointingHand)

            Spacer()

            Button {
                settingsInputKey = ""
                initializeSettings()
                showSettings = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "gearshape")
                    Text("设置")
                }
                .font(.system(size: 11))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundColor(.secondary)
            .hoverCursor(.pointingHand)

            Button {
                NSApplication.shared.terminate(nil)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "power")
                    Text("退出")
                }
                .font(.system(size: 11))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundColor(.secondary)
            .hoverCursor(.pointingHand)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    // MARK: - 组件

    private func card(@ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            content()
        }
        .padding(10)
        .background(Color(NSColor.controlBackgroundColor).opacity(0.5))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private func progressBar(_ percentage: Double) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(.quaternary)
                    .frame(height: 4)
                RoundedRectangle(cornerRadius: 2)
                    .fill(colorForPct(percentage))
                    .frame(width: max(geo.size.width * min(percentage, 100) / 100, 4), height: 4)
            }
        }
        .frame(height: 4)
    }

    private func resetLabel(_ text: String) -> some View {
        HStack(spacing: 3) {
            Image(systemName: "clock")
                .font(.system(size: 9))
            Text(text)
                .font(.system(size: 10))
        }
        .foregroundColor(.secondary)
        .padding(.top, 3)
    }

    private func usageRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11))
                .foregroundColor(.secondary)
            Spacer()
            Text(value)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
        }
        .padding(.vertical, 1)
    }

    private func colorForPct(_ pct: Double) -> Color {
        pct > 80 ? .red : pct > 50 ? .orange : .green
    }
}

// MARK: - Hover Cursor 修饰符

extension View {
    func hoverCursor(_ cursor: NSCursor) -> some View {
        self.onHover { hovering in
            if hovering {
                cursor.push()
            } else {
                NSCursor.pop()
            }
        }
    }
}
