import Foundation

typealias JSON = [String: Any]

extension Dictionary where Key == String, Value == Any {
    func str(_ k: String) -> String? {
        if let s = self[k] as? String, !s.isEmpty { return s }
        if let n = self[k] as? NSNumber { return n.stringValue }
        return nil
    }
    func num(_ k: String) -> Double? {
        if let n = self[k] as? NSNumber { return n.doubleValue }
        if let s = self[k] as? String { return Double(s) }
        return nil
    }
    func int(_ k: String) -> Int? { num(k).map { Int($0) } }
    func dict(_ k: String) -> JSON? { self[k] as? JSON }
    func arr(_ k: String) -> [JSON] { self[k] as? [JSON] ?? [] }
}

extension String {
    /// Первые группы всех совпадений.
    func captures(_ pattern: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = self as NSString
        return re.matches(in: self, range: NSRange(location: 0, length: ns.length)).compactMap { m in
            guard m.numberOfRanges > 1, m.range(at: 1).location != NSNotFound else { return nil }
            return ns.substring(with: m.range(at: 1))
        }
    }

    func firstCapture(_ pattern: String) -> String? { firstGroups(pattern)?.first }

    /// Все группы первого совпадения.
    func firstGroups(_ pattern: String) -> [String]? {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = self as NSString
        guard let m = re.firstMatch(in: self, range: NSRange(location: 0, length: ns.length)) else { return nil }
        var out: [String] = []
        for i in 1..<max(m.numberOfRanges, 1) where m.range(at: i).location != NSNotFound {
            out.append(ns.substring(with: m.range(at: i)))
        }
        return out.isEmpty ? nil : out
    }
}

enum NetError: LocalizedError {
    case badURL
    case status(Int)
    case badData
    case unavailable(String)

    var errorDescription: String? {
        switch self {
        case .badURL: return "Неверный адрес"
        case .status(let c): return "Ошибка сервера (\(c))"
        case .badData: return "Некорректный ответ сервера"
        case .unavailable(let s): return "\(s): недоступно"
        }
    }
}

enum HTTP {
    static let userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1"

    static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 20
        c.timeoutIntervalForResource = 300
        c.httpMaximumConnectionsPerHost = 8
        c.waitsForConnectivity = false
        c.httpAdditionalHeaders = [
            "User-Agent": userAgent,
            "Accept-Language": "ru-RU,ru;q=0.9,en;q=0.8",
        ]
        c.urlCache = URLCache(memoryCapacity: 16_000_000, diskCapacity: 64_000_000)
        return URLSession(configuration: c)
    }()

    static func makeURL(_ base: String, _ query: [String: String] = [:]) throws -> URL {
        guard var c = URLComponents(string: base) else { throw NetError.badURL }
        if !query.isEmpty {
            let items = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
            c.queryItems = (c.queryItems ?? []) + items
            c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        }
        guard let u = c.url else { throw NetError.badURL }
        return u
    }

    static func data(_ url: URL,
                     method: String = "GET",
                     headers: [String: String] = [:],
                     body: Data? = nil,
                     timeout: TimeInterval = 15) async throws -> Data {
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.httpBody = body
        req.timeoutInterval = timeout
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        let (data, resp) = try await session.data(for: req)
        if let http = resp as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw NetError.status(http.statusCode)
        }
        return data
    }

    static func object(_ url: URL, headers: [String: String] = [:], timeout: TimeInterval = 15) async throws -> JSON {
        let d = try await data(url, headers: headers, timeout: timeout)
        guard let o = try JSONSerialization.jsonObject(with: d) as? JSON else { throw NetError.badData }
        return o
    }

    static func any(_ url: URL, headers: [String: String] = [:], timeout: TimeInterval = 15) async throws -> Any {
        let d = try await data(url, headers: headers, timeout: timeout)
        return try JSONSerialization.jsonObject(with: d)
    }

    static func download(_ url: URL, to dest: URL, headers: [String: String] = [:]) async throws {
        var req = URLRequest(url: url)
        req.timeoutInterval = 30
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        let (tmp, resp) = try await session.download(for: req)
        if let http = resp as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            try? FileManager.default.removeItem(at: tmp)
            throw NetError.status(http.statusCode)
        }
        let fm = FileManager.default
        try? fm.removeItem(at: dest)
        try fm.moveItem(at: tmp, to: dest)
        let size = (try? fm.attributesOfItem(atPath: dest.path)[.size] as? NSNumber)?.intValue ?? 0
        if size < 10_000 {
            try? fm.removeItem(at: dest)
            throw NetError.badData
        }
    }
}
