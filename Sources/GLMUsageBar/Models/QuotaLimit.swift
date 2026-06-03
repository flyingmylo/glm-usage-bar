import Foundation

// MARK: - /api/monitor/usage/quota/limit

struct QuotaLimitData: Decodable {
    let level: String?
    let limits: [QuotaLimit]?
}

struct QuotaLimit: Decodable {
    let type: String?
    let percentage: Double?
    let currentValue: Double?
    let usage: Double?
    let remaining: Double?
    let nextResetTime: Double?   // 毫秒时间戳

    var isTokenLimit: Bool { type == "TOKENS_LIMIT" }
    var isMCPLimit: Bool { type == "TIME_LIMIT" }
}

// MARK: - /api/monitor/usage/model-usage

struct ModelUsageItem: Decodable {
    let model: String?
    let usage: Double?
    let cost: Double?
}
