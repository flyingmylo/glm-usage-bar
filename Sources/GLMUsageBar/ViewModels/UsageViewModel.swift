import Foundation
import SwiftUI

@MainActor
class UsageViewModel: ObservableObject {
    // MARK: - Published

    @Published var apiKey = ""
    @Published var isConfigured = false
    @Published var isLoading = false
    @Published var errorMessage: String?

    // Token 配额（5h）
    @Published var tokenPercentage: Double?
    @Published var tokenResetTime: String?
    // Token 配额（周），新套餐才有
    @Published var weeklyPercentage: Double?
    @Published var weeklyResetTime: String?
    // MCP 配额（月）
    @Published var mcpUsed: String?
    @Published var mcpTotal: String?
    @Published var mcpResetTime: String?
    // 套餐等级
    @Published var planLevel: String?

    // 使用量
    @Published var todayUsage: String = "--"
    @Published var weekUsage: String = "--"
    @Published var fifteenDaysUsage: String = "--"

    // 状态栏
    @Published var menuBarTitle: String = "GLM"
    @Published var menuBarColor: Color = .secondary

    // 刷新间隔（分钟）
    @Published var refreshInterval: Int {
        didSet { UserDefaults.standard.set(refreshInterval, forKey: Keys.refreshInterval) }
    }

    private var refreshTimer: Timer?

    private enum Keys {
        static let refreshInterval = "refreshInterval"
    }

    var menuBarNSColor: NSColor {
        guard let pct = tokenPercentage else { return .labelColor }
        if pct > 80 { return NSColor(red: 0.72, green: 0.38, blue: 0.38, alpha: 1.0) }
        if pct > 50 { return NSColor(red: 0.72, green: 0.55, blue: 0.30, alpha: 1.0) }
        return NSColor(red: 0.38, green: 0.62, blue: 0.42, alpha: 1.0)
    }

    // MARK: - Init

    init() {
        self.refreshInterval = UserDefaults.standard.integer(forKey: Keys.refreshInterval)
        if self.refreshInterval == 0 { self.refreshInterval = 30 }

        if let saved = KeychainService.load() {
            apiKey = saved
            isConfigured = true
        }
        startAutoRefresh()
    }

    // MARK: - Auto Refresh

    func startAutoRefresh() {
        refreshTimer?.invalidate()
        let interval = refreshInterval
        refreshTimer = Timer.scheduledTimer(
            withTimeInterval: TimeInterval(interval * 60),
            repeats: true
        ) { _ in
            Task { @MainActor [weak self] in
                await self?.loadData()
            }
        }
    }

    func updateRefreshInterval(_ minutes: Int) {
        refreshInterval = minutes
        startAutoRefresh()
    }

    // MARK: - API Key

    func saveAPIKey(_ key: String) {
        if KeychainService.save(apiKey: key) {
            apiKey = key
            isConfigured = true
            errorMessage = nil
        }
    }

    func removeAPIKey() {
        _ = KeychainService.delete()
        apiKey = ""
        isConfigured = false
        resetData()
    }

    // MARK: - 加载数据

    func loadData() async {
        guard isConfigured, !apiKey.isEmpty else { return }
        isLoading = true
        errorMessage = nil

        // 从 apiKey 推断平台
        let baseURL: String
        // 智谱 key 通常含 "open.bigmodel" 或以特定前缀开头
        baseURL = "https://open.bigmodel.cn"

        let service = APIService(baseURL: baseURL, apiKey: apiKey)
        let calendar = Calendar.current
        let now = Date()
        let todayStart = calendar.startOfDay(for: now)

        do {
            async let quotaTask = service.fetchQuotaLimit()
            async let todayTask = service.fetchModelUsage(startTime: todayStart, endTime: now)
            async let weekTask = service.fetchModelUsage(
                startTime: calendar.date(byAdding: .day, value: -7, to: todayStart) ?? todayStart,
                endTime: now
            )
            async let fifteenTask = service.fetchModelUsage(
                startTime: calendar.date(byAdding: .day, value: -15, to: todayStart) ?? todayStart,
                endTime: now
            )

            let (quotaData, today, week, fifteen) = try await (quotaTask, todayTask, weekTask, fifteenTask)
            processQuota(quotaData)
            processUsage(today: today, week: week, fifteen: fifteen)
        } catch {
            errorMessage = error.localizedDescription
        }

        isLoading = false
    }

    // MARK: - 处理配额

    private func processQuota(_ data: QuotaLimitData) {
        planLevel = data.level?.uppercased()

        let tokenLimits = (data.limits ?? []).filter { $0.isTokenLimit }
            .sorted { ($0.nextResetTime ?? 0) < ($1.nextResetTime ?? 0) }

        // 第一个 Token 限额 = 5h
        if let first = tokenLimits.first {
            tokenPercentage = first.percentage
            tokenResetTime = formatResetTime(first.nextResetTime)
            if let pct = first.percentage {
                let exact = formatExactTime(first.nextResetTime)
                menuBarTitle = exact != nil ? String(format: "%.0f%% %@", pct, exact!) : String(format: "%.0f%%", pct)
                menuBarColor = colorForPct(pct)
            }
        }

        // 第二个 Token 限额 = 每周（新套餐）
        if tokenLimits.count > 1 {
            let second = tokenLimits[1]
            weeklyPercentage = second.percentage
            weeklyResetTime = formatResetTime(second.nextResetTime)
        }

        // MCP 限额
        if let mcp = (data.limits ?? []).first(where: { $0.isMCPLimit }) {
            if let current = mcp.currentValue {
                mcpUsed = "\(Int(current))"
            }
            if let total = mcp.usage {
                mcpTotal = "\(Int(total))"
            }
            mcpResetTime = formatResetTime(mcp.nextResetTime)
        }
    }

    private func processUsage(today: Double, week: Double, fifteen: Double) {
        todayUsage = formatNumber(today)
        weekUsage = formatNumber(week)
        fifteenDaysUsage = formatNumber(fifteen)
    }

    private func resetData() {
        tokenPercentage = nil
        tokenResetTime = nil
        weeklyPercentage = nil
        weeklyResetTime = nil
        mcpUsed = nil
        mcpTotal = nil
        mcpResetTime = nil
        planLevel = nil
        todayUsage = "--"
        weekUsage = "--"
        fifteenDaysUsage = "--"
        menuBarTitle = "GLM"
        menuBarColor = .secondary
    }

    // MARK: - 格式化

    private func formatNumber(_ value: Double) -> String {
        let m = value / 1_000_000
        return String(format: "%.2fM", m)
    }

    private func colorForPct(_ pct: Double) -> Color {
        pct > 80 ? .red : pct > 50 ? .orange : .green
    }

    /// 将毫秒时间戳转为 "x 天 x 小时后" 格式
    private func formatResetTime(_ msTimestamp: Double?) -> String? {
        guard let ts = msTimestamp, ts > 0 else { return nil }
        let target = Date(timeIntervalSince1970: ts / 1000.0)
        let diff = target.timeIntervalSinceNow
        guard diff > 0 else { return "即将重置" }

        let totalMin = Int(ceil(diff / 60))
        let hours = totalMin / 60
        let days = hours / 24

        if days > 0 {
            return "\(days) 天 \(hours % 24) 小时后"
        } else if hours > 0 {
            return "\(hours) 小时 \(totalMin % 60) 分钟后"
        } else {
            return "\(totalMin) 分钟后"
        }
    }

    /// 确切重置时间，用于状态栏：如 "14:30"
    private func formatExactTime(_ msTimestamp: Double?) -> String? {
        guard let ts = msTimestamp, ts > 0 else { return nil }
        let target = Date(timeIntervalSince1970: ts / 1000.0)
        let fmt = DateFormatter()
        fmt.dateFormat = "HH:mm"
        return fmt.string(from: target)
    }
}
