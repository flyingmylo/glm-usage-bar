import Foundation

enum APIError: LocalizedError {
    case invalidURL
    case noData
    case httpError(Int)
    case apiError(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "无效的 URL"
        case .noData: return "无数据返回"
        case .httpError(let code): return "HTTP \(code)"
        case .apiError(let msg): return msg
        }
    }
}

// 通用响应: { "code": 200, "msg": "...", "data": ... }
struct APIResponse<T: Decodable>: Decodable {
    let code: Int?
    let msg: String?
    let data: T?

    var isOK: Bool { code == 200 }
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

        if let decoded = try? JSONDecoder().decode(APIResponse<QuotaLimitData>.self, from: rawData),
           decoded.isOK, let d = decoded.data {
            return d
        }
        if let decoded = try? JSONDecoder().decode(QuotaLimitData.self, from: rawData) {
            return decoded
        }

        throw APIError.apiError("quota 解析失败\n原始: \(String(rawStr.prefix(2000)))")
    }

    // MARK: - 模型使用量
    // data 内部结构不确定，用通用 JSON 解析自动找数值数组求和

    func fetchModelUsage(startTime: Date, endTime: Date) async throws -> Double {
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let qs = "?startTime=\(fmt.string(from: startTime).urlEncoded)&endTime=\(fmt.string(from: endTime).urlEncoded)"
        let (rawData, rawStr) = try await makeRequest(path: "/api/monitor/usage/model-usage", queryParams: qs)

        // 通用 JSON 解析
        guard let json = try? JSONSerialization.jsonObject(with: rawData) as? [String: Any] else {
            throw APIError.apiError("usage 解析失败\n原始: \(String(rawStr.prefix(2000)))")
        }

        // 提取 data 字段
        let dataObj = (json["data"] as? [String: Any]) ?? json

        // 遍历 data 内所有字段，找到数值数组并求和
        var total: Double = 0
        for (_, value) in dataObj {
            if let numArr = value as? [Double] {
                total += numArr.reduce(0, +)
            } else if let numArr = value as? [Int] {
                total += Double(numArr.reduce(0, +))
            } else if let numArr = value as? [Any] {
                // 尝试将每个元素转为 Double
                for item in numArr {
                    if let d = item as? Double { total += d }
                    else if let i = item as? Int { total += Double(i) }
                }
            }
        }

        return total
    }
}

private extension String {
    var urlEncoded: String { addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? self }
}
