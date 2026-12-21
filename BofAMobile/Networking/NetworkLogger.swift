//
//  NetworkLogger.swift
//  BofAMobile
//
//  Request/response tracing for development builds. Credentials, secrets and
//  payloads are never written to the device log, and release builds log nothing.
//

import BoAFoundation
import Foundation

enum NetworkLogger {

    #if DEBUG
    static var isEnabled = true
    #else
    static let isEnabled = false
    #endif

    static let redacted = "<redacted>"

    /// Headers whose values are safe to log. Every other header is redacted.
    static let loggableHeaders: Set<String> = ["accept", "content-type", "user-agent", "x-correlation-id"]

    static func log(request: URLRequest) {
        guard isEnabled else { return }
        NSLog("[BOANet] %@", describe(request: request))
    }

    static func log(response: HTTPURLResponse?, data: Data?, error: Error?, for request: URLRequest) {
        guard isEnabled else { return }
        NSLog("[BOANet] %@", describe(response: response, data: data, error: error, for: request))
    }

    static func describe(request: URLRequest) -> String {
        var lines = ["--> \(request.httpMethod ?? "GET") \(loggableURL(request.url))"]
        (request.allHTTPHeaderFields ?? [:]).sorted { $0.key < $1.key }.forEach { key, value in
            let shown = loggableHeaders.contains(key.lowercased()) ? value : redacted
            lines.append("    \(key): \(shown)")
        }
        if let body = request.httpBody {
            lines.append("    body: \(body.count) bytes")
        }
        return lines.joined(separator: "\n")
    }

    static func describe(response: HTTPURLResponse?, data: Data?, error: Error?, for request: URLRequest) -> String {
        let status = response.map { String($0.statusCode) } ?? "---"
        var lines = ["<-- \(status) \(loggableURL(request.url))"]
        if let error = error {
            lines.append("    error: \((error as NSError).domain) \((error as NSError).code)")
        }
        if let data = data {
            lines.append("    body: \(data.count) bytes")
        }
        return lines.joined(separator: "\n")
    }

    /// Scheme, host, port and path only: query strings and URL credentials can carry customer data.
    /// Numeric path segments (account numbers, CIFs) are masked to their last four digits.
    static func loggableURL(_ url: URL?) -> String {
        guard let url = url, var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return ""
        }
        components.query = nil
        components.fragment = nil
        components.user = nil
        components.password = nil
        components.path = components.path.split(separator: "/", omittingEmptySubsequences: false).map { segment in
            segment.count > 4 && segment.allSatisfy { $0.isNumber } ? AccountNumbers.mask(String(segment)) : String(segment)
        }.joined(separator: "/")
        return components.string ?? ""
    }
}
