import Foundation

enum APIError: LocalizedError {
    case invalidURL
    case noData
    case httpError(Int)
    case apiError(String)
    /// 接口鉴权失败（业务码 1000/1001/1003/1005）：Key 无效或已过期
    case authFailed(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "无效的 URL"
        case .noData: return "无数据返回"
        case .httpError(let code): return "HTTP \(code)"
        case .apiError(let msg): return msg
        case .authFailed(let msg): return "\(msg)\n请在「设置」中检查或更新 API Key。"
        }
    }

    /// 监控接口鉴权失败等业务错误时 HTTP 仍为 200，只在响应体的 code 中体现，
    /// 所以拿到 HTTP 200 之后还必须检查业务码。code 为 200 时返回 nil。
    static func fromEnvelope(code: Int, message: String?) -> APIError? {
        guard code != 200 else { return nil }
        let msg = (message ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        // 官方错误码表中对应 HTTP 401 的业务码
        let authCodes: Set<Int> = [1000, 1001, 1003, 1005]
        if authCodes.contains(code) {
            return .authFailed(msg.isEmpty ? "身份验证失败。" : msg)
        }
        return .apiError(msg.isEmpty ? "接口返回错误（code \(code)）" : msg)
    }
}

// 通用响应: { "code": 200, "msg": "...", "data": ... }
struct APIResponse<T: Decodable>: Decodable {
    let code: Int?
    let msg: String?
    let data: T?
}

struct APIService {
    let baseURL: String
    let apiKey: String

    private func makeRequest(path: String, queryParams: String = "") async throws -> (Data, String) {
        let urlStr = "\(baseURL)\(path)\(queryParams)"
        guard let url = URL(string: urlStr) else { throw APIError.invalidURL }

        var request = URLRequest(url: url)
        request.setValue(apiKey, forHTTPHeaderField: "Authorization")
        request.setValue("en-US,en", forHTTPHeaderField: "Accept-Language")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw APIError.noData }

        let rawStr = String(data: data, encoding: .utf8) ?? ""

        guard (200...299).contains(http.statusCode) else {
            throw APIError.httpError(http.statusCode)
        }
        return (data, rawStr)
    }

    // MARK: - 配额限制

    func fetchQuotaLimit() async throws -> QuotaLimitData {
        let (rawData, rawStr) = try await makeRequest(path: "/api/monitor/usage/quota/limit")
        let decoder = JSONDecoder()

        if let decoded = try? decoder.decode(APIResponse<QuotaLimitData>.self, from: rawData),
           let code = decoded.code {
            // 带信封的标准响应。鉴权失败时 HTTP 仍为 200，只在 code 里体现，必须在这里抛出
            if let failure = APIError.fromEnvelope(code: code, message: decoded.msg) { throw failure }
            guard let d = decoded.data else { throw APIError.noData }
            return d
        }
        // 兼容不带信封、直接返回数据对象的响应。
        // 注意：错误信封里没有 level/limits，而 QuotaLimitData 的字段全是 Optional，裸解会得到全 nil 而不报错，
        // 所以这里要排除全 nil 的结果，否则鉴权失败会被静默吞掉、界面只剩空卡片。
        if let d = try? decoder.decode(QuotaLimitData.self, from: rawData),
           d.level != nil || d.limits != nil {
            return d
        }

        throw APIError.apiError("quota 解析失败\n原始: \(String(rawStr.prefix(2000)))")
    }

    // MARK: - 模型使用量
    // data.totalUsage.totalTokensUsage 是接口给出的 token 总计；旧做法把 data 下所有数值数组求和，
    // 会把 modelCallCount（调用次数）也加进去。只在没有总计字段时，才对名字含 token 的数组求和兜底。

    func fetchModelUsage(startTime: Date, endTime: Date) async throws -> Double {
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let qs = "?startTime=\(fmt.string(from: startTime).urlEncoded)&endTime=\(fmt.string(from: endTime).urlEncoded)"
        let (rawData, rawStr) = try await makeRequest(path: "/api/monitor/usage/model-usage", queryParams: qs)

        // 通用 JSON 解析
        guard let json = try? JSONSerialization.jsonObject(with: rawData) as? [String: Any] else {
            throw APIError.apiError("usage 解析失败\n原始: \(String(rawStr.prefix(2000)))")
        }

        // 与 quota 接口一致：鉴权失败时 HTTP 为 200，只在业务码里体现
        if let code = (json["code"] as? NSNumber)?.intValue,
           let failure = APIError.fromEnvelope(code: code, message: json["msg"] as? String) {
            throw failure
        }

        // 提取 data 字段
        let dataObj = (json["data"] as? [String: Any]) ?? json

        if let total = ((dataObj["totalUsage"] as? [String: Any])?["totalTokensUsage"] as? NSNumber)?.doubleValue {
            return total
        }

        var total: Double = 0
        var found = false
        for (key, value) in dataObj where key.lowercased().contains("token") {
            guard let nums = (value as? [Any])?.compactMap({ ($0 as? NSNumber)?.doubleValue }) else { continue }
            found = true
            total += nums.reduce(0, +)
        }
        guard found else {
            throw APIError.apiError("usage 解析失败\n原始: \(String(rawStr.prefix(2000)))")
        }

        return total
    }
}

private extension String {
    var urlEncoded: String { addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? self }
}
