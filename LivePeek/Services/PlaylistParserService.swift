//
//  PlaylistParserService.swift
//  LivePeek
//
//  服务：M3U/M3U8/TXT 播放列表解析
//

import Foundation

/// 解析结果
struct ParseResult {
    let channels: [ParsedChannel]
    let errors: [ParseError]
    let warnings: [String]
    
    var isSuccess: Bool { !channels.isEmpty }
    var summary: String {
        var parts: [String] = []
        parts.append("成功解析 \(channels.count) 个频道")
        if !errors.isEmpty {
            parts.append("\(errors.count) 个错误")
        }
        if !warnings.isEmpty {
            parts.append("\(warnings.count) 个警告")
        }
        return parts.joined(separator: "，")
    }
}

/// 解析错误
struct ParseError: Identifiable {
    let id = UUID()
    let line: Int
    let content: String
    let reason: String
}

/// 解析出的频道（临时结构）
struct ParsedChannel {
    let name: String
    let streamURL: String
    let groupTitle: String
    let logoURL: String?
    let tvgId: String?
    let tvgName: String?
    let catchupType: String?
    let catchupDays: Int?
    let catchupSource: String?
}

/// 播放列表解析服务
actor PlaylistParserService {
    static let shared = PlaylistParserService()
    
    private init() {}
    
    // MARK: - 公开方法
    
    /// 从 URL 解析播放列表
    func parse(from url: URL) async throws -> ParseResult {
        let (data, response) = try await URLSession.shared.data(from: url)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw ParserError.invalidResponse
        }
        
        guard (200...299).contains(httpResponse.statusCode) else {
            throw ParserError.httpError(httpResponse.statusCode)
        }
        
        guard let content = String(data: data, encoding: .utf8) 
              ?? String(data: data, encoding: .isoLatin1) else {
            throw ParserError.encodingError
        }
        
        return parse(content: content)
    }
    
    /// 从本地文件解析
    func parseLocalFile(at fileURL: URL) async throws -> ParseResult {
        let content = try String(contentsOf: fileURL, encoding: .utf8)
        return parse(content: content)
    }
    
    /// 解析内容字符串
    func parse(content: String) -> ParseResult {
        let lines = content.components(separatedBy: .newlines)
        
        // 检测格式
        if content.hasPrefix("#EXTM3U") || content.contains("#EXTINF") {
            return parseM3U(lines: lines)
        } else {
            return parseTXT(lines: lines)
        }
    }
    
    // MARK: - M3U 解析
    
    private func parseM3U(lines: [String]) -> ParseResult {
        var channels: [ParsedChannel] = []
        var errors: [ParseError] = []
        var warnings: [String] = []
        
        var currentInfo: ExtInfInfo?
        var lineNumber = 0
        
        for line in lines {
            lineNumber += 1
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            
            // 跳过空行和注释
            if trimmed.isEmpty { continue }
            if trimmed.hasPrefix("#EXTM3U") { continue }
            
            // 解析 #EXTINF 行
            if trimmed.hasPrefix("#EXTINF") {
                currentInfo = parseExtInf(line: trimmed, lineNumber: lineNumber)
                continue
            }
            
            // 跳过其他 # 开头的行
            if trimmed.hasPrefix("#") { continue }
            
            // URL 行
            if let info = currentInfo {
                if isValidURL(trimmed) {
                    let channel = ParsedChannel(
                        name: info.name,
                        streamURL: trimmed,
                        groupTitle: info.groupTitle ?? "未分组",
                        logoURL: info.logoURL,
                        tvgId: info.tvgId,
                        tvgName: info.tvgName,
                        catchupType: info.catchupType,
                        catchupDays: info.catchupDays,
                        catchupSource: info.catchupSource
                    )
                    channels.append(channel)
                } else {
                    errors.append(ParseError(
                        line: lineNumber,
                        content: trimmed,
                        reason: "无效的 URL 格式"
                    ))
                }
                currentInfo = nil
            } else if isValidURL(trimmed) {
                // 没有 EXTINF 的 URL，使用 URL 作为名称
                warnings.append("第 \(lineNumber) 行：URL 缺少频道信息，已使用 URL 作为名称")
                let channel = ParsedChannel(
                    name: URL(string: trimmed)?.lastPathComponent ?? "未知频道",
                    streamURL: trimmed,
                    groupTitle: "未分组",
                    logoURL: nil,
                    tvgId: nil,
                    tvgName: nil,
                    catchupType: nil,
                    catchupDays: nil,
                    catchupSource: nil
                )
                channels.append(channel)
            }
        }
        
        return ParseResult(channels: channels, errors: errors, warnings: warnings)
    }
    
    // MARK: - EXTINF 解析
    
    private struct ExtInfInfo {
        let name: String
        let groupTitle: String?
        let logoURL: String?
        let tvgId: String?
        let tvgName: String?
        let catchupType: String?
        let catchupDays: Int?
        let catchupSource: String?
    }
    
    private func parseExtInf(line: String, lineNumber: Int) -> ExtInfInfo? {
        // #EXTINF:-1 tvg-id="xxx" tvg-name="xxx" tvg-logo="xxx" group-title="xxx",频道名
        
        // 提取频道名（逗号后面的部分）
        guard let commaIndex = line.lastIndex(of: ",") else {
            return ExtInfInfo(
                name: "未知频道",
                groupTitle: nil,
                logoURL: nil,
                tvgId: nil,
                tvgName: nil,
                catchupType: nil,
                catchupDays: nil,
                catchupSource: nil
            )
        }
        
        let name = String(line[line.index(after: commaIndex)...]).trimmingCharacters(in: .whitespaces)
        let attributes = String(line[..<commaIndex])
        
        // 解析属性
        let tvgId = extractAttribute(from: attributes, key: "tvg-id")
        let tvgName = extractAttribute(from: attributes, key: "tvg-name")
        let logoURL = extractAttribute(from: attributes, key: "tvg-logo")
        let groupTitle = extractAttribute(from: attributes, key: "group-title")
        let catchupType = extractAttribute(from: attributes, key: "catchup")
        let catchupDaysStr = extractAttribute(from: attributes, key: "catchup-days")
        let catchupSource = extractAttribute(from: attributes, key: "catchup-source")
        
        return ExtInfInfo(
            name: name.isEmpty ? "未知频道" : name,
            groupTitle: groupTitle,
            logoURL: logoURL,
            tvgId: tvgId,
            tvgName: tvgName,
            catchupType: catchupType,
            catchupDays: catchupDaysStr.flatMap { Int($0) },
            catchupSource: catchupSource
        )
    }
    
    private func extractAttribute(from text: String, key: String) -> String? {
        // 匹配 key="value" 或 key='value'
        let patterns = [
            "\(key)=\"([^\"]+)\"",
            "\(key)='([^']+)'"
        ]
        
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
               let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
               let range = Range(match.range(at: 1), in: text) {
                return String(text[range])
            }
        }
        return nil
    }
    
    // MARK: - TXT 解析
    
    private func parseTXT(lines: [String]) -> ParseResult {
        var channels: [ParsedChannel] = []
        var errors: [ParseError] = []
        var warnings: [String] = []
        var currentGroup = "未分组"
        var lineNumber = 0
        
        for line in lines {
            lineNumber += 1
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            
            if trimmed.isEmpty { continue }
            
            // 检查是否是分组行（以 # 开头或不包含分隔符）
            if trimmed.hasPrefix("#") {
                currentGroup = String(trimmed.dropFirst()).trimmingCharacters(in: .whitespaces)
                if currentGroup.isEmpty { currentGroup = "未分组" }
                continue
            }
            
            // 尝试解析 "name,url" 或 "name|url" 格式
            var name: String?
            var url: String?
            
            if trimmed.contains(",") {
                let parts = trimmed.components(separatedBy: ",")
                if parts.count >= 2 {
                    name = parts[0].trimmingCharacters(in: .whitespaces)
                    url = parts[1...].joined(separator: ",").trimmingCharacters(in: .whitespaces)
                }
            } else if trimmed.contains("|") {
                let parts = trimmed.components(separatedBy: "|")
                if parts.count >= 2 {
                    name = parts[0].trimmingCharacters(in: .whitespaces)
                    url = parts[1...].joined(separator: "|").trimmingCharacters(in: .whitespaces)
                }
            }
            
            if let channelName = name, let channelURL = url {
                if isValidURL(channelURL) {
                    channels.append(ParsedChannel(
                        name: channelName,
                        streamURL: channelURL,
                        groupTitle: currentGroup,
                        logoURL: nil,
                        tvgId: nil,
                        tvgName: nil,
                        catchupType: nil,
                        catchupDays: nil,
                        catchupSource: nil
                    ))
                } else {
                    errors.append(ParseError(
                        line: lineNumber,
                        content: trimmed,
                        reason: "无效的 URL: \(channelURL)"
                    ))
                }
            } else {
                errors.append(ParseError(
                    line: lineNumber,
                    content: trimmed,
                    reason: "无法解析，请使用 \"名称,URL\" 或 \"名称|URL\" 格式"
                ))
            }
        }
        
        return ParseResult(channels: channels, errors: errors, warnings: warnings)
    }
    
    // MARK: - 辅助方法
    
    private func isValidURL(_ string: String) -> Bool {
        guard let url = URL(string: string) else { return false }
        let validSchemes = ["http", "https", "rtmp", "rtsp", "mms", "udp", "rtp"]
        return url.scheme.map { validSchemes.contains($0.lowercased()) } ?? false
    }
}

// MARK: - 错误类型

enum ParserError: LocalizedError {
    case invalidResponse
    case httpError(Int)
    case encodingError
    case emptyContent
    case invalidFormat
    
    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "无效的服务器响应"
        case .httpError(let code):
            return "HTTP 错误: \(code)"
        case .encodingError:
            return "文件编码错误，请确保使用 UTF-8 编码"
        case .emptyContent:
            return "文件内容为空"
        case .invalidFormat:
            return "无法识别的文件格式"
        }
    }
}
