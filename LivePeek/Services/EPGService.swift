//
//  EPGService.swift
//  LivePeek
//
//  服务：EPG 下载、解析、匹配、缓存
//

import Foundation
import SwiftData

/// EPG 服务
actor EPGService {
    static let shared = EPGService()
    
    // MARK: - 缓存
    
    private var channelCache: [String: EPGChannel] = [:]
    private var lastFetchDate: Date?
    private let cacheValidityHours: Int = 6
    
    private init() {}
    
    // MARK: - 公开方法
    
    /// 从 URL 加载 EPG
    func loadEPG(from url: URL) async throws {
        let (data, response) = try await URLSession.shared.data(from: url)
        
        guard let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode) else {
            throw EPGError.fetchFailed
        }
        
        // 解析 XMLTV
        let channels = try parseXMLTV(data: data)
        
        // 更新缓存
        for channel in channels {
            channelCache[channel.id] = channel
        }
        
        lastFetchDate = Date()
    }
    
    /// 获取频道的当前节目
    func getCurrentProgram(for channel: Channel) -> EPGProgram? {
        let epgChannel = findEPGChannel(for: channel)
        return epgChannel?.currentProgram
    }
    
    /// 获取频道的下一个节目
    func getNextProgram(for channel: Channel) -> EPGProgram? {
        let epgChannel = findEPGChannel(for: channel)
        return epgChannel?.nextProgram
    }
    
    /// 获取频道的节目列表
    func getPrograms(for channel: Channel, date: Date = Date()) -> [EPGProgram] {
        guard let epgChannel = findEPGChannel(for: channel) else {
            return []
        }
        
        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: date)
        let endOfDay = calendar.date(byAdding: .day, value: 1, to: startOfDay)!
        
        return epgChannel.programs.filter { program in
            program.startDate >= startOfDay && program.startDate < endOfDay
        }.sorted { $0.startDate < $1.startDate }
    }
    
    /// 检查缓存是否有效
    func isCacheValid() -> Bool {
        guard let lastFetch = lastFetchDate else { return false }
        let validUntil = lastFetch.addingTimeInterval(TimeInterval(cacheValidityHours * 3600))
        return Date() < validUntil
    }
    
    /// 清除缓存
    func clearCache() {
        channelCache.removeAll()
        lastFetchDate = nil
    }
    
    // MARK: - 私有方法
    
    /// 查找匹配的 EPG 频道
    private func findEPGChannel(for channel: Channel) -> EPGChannel? {
        // 优先使用 tvg-id
        if let tvgId = channel.tvgId, let epgChannel = channelCache[tvgId] {
            return epgChannel
        }
        
        // 其次使用 tvg-name
        if let tvgName = channel.tvgName {
            for (_, epgChannel) in channelCache {
                if epgChannel.name.lowercased() == tvgName.lowercased() {
                    return epgChannel
                }
            }
        }
        
        // 最后使用频道名称模糊匹配
        let channelName = channel.name.lowercased()
        for (_, epgChannel) in channelCache {
            if epgChannel.name.lowercased().contains(channelName) ||
               channelName.contains(epgChannel.name.lowercased()) {
                return epgChannel
            }
        }
        
        return nil
    }
    
    // MARK: - XMLTV 解析
    
    private func parseXMLTV(data: Data) throws -> [EPGChannel] {
        let parser = XMLTVParser()
        return try parser.parse(data: data)
    }
}

// MARK: - XMLTV 解析器

private class XMLTVParser: NSObject, XMLParserDelegate {
    private var channels: [String: EPGChannel] = [:]
    private var programs: [String: [EPGProgram]] = [:]
    
    private var currentElement = ""
    private var currentChannelId = ""
    private var currentChannelName = ""
    private var currentChannelIcon: String?
    
    private var currentProgramChannelId = ""
    private var currentProgramTitle = ""
    private var currentProgramDesc = ""
    private var currentProgramCategory = ""
    private var currentProgramStart: Date?
    private var currentProgramEnd: Date?
    
    private var elementContent = ""
    
    private let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMddHHmmss Z"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return formatter
    }()
    
    func parse(data: Data) throws -> [EPGChannel] {
        let parser = XMLParser(data: data)
        parser.delegate = self
        
        guard parser.parse() else {
            throw EPGError.parseFailed
        }
        
        // 组合频道和节目
        var result: [EPGChannel] = []
        for (id, channel) in channels {
            var updatedChannel = channel
            updatedChannel.programs = programs[id] ?? []
            result.append(updatedChannel)
        }
        
        return result
    }
    
    // MARK: - XMLParserDelegate
    
    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String : String] = [:]) {
        currentElement = elementName
        elementContent = ""
        
        switch elementName {
        case "channel":
            currentChannelId = attributeDict["id"] ?? ""
            currentChannelName = ""
            currentChannelIcon = nil
            
        case "programme":
            currentProgramChannelId = attributeDict["channel"] ?? ""
            currentProgramTitle = ""
            currentProgramDesc = ""
            currentProgramCategory = ""
            
            if let startStr = attributeDict["start"] {
                currentProgramStart = parseDate(startStr)
            }
            if let endStr = attributeDict["stop"] {
                currentProgramEnd = parseDate(endStr)
            }
            
        case "icon":
            if !currentChannelId.isEmpty {
                currentChannelIcon = attributeDict["src"]
            }
            
        default:
            break
        }
    }
    
    func parser(_ parser: XMLParser, foundCharacters string: String) {
        elementContent += string
    }
    
    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        let content = elementContent.trimmingCharacters(in: .whitespacesAndNewlines)
        
        switch elementName {
        case "channel":
            if !currentChannelId.isEmpty {
                channels[currentChannelId] = EPGChannel(
                    id: currentChannelId,
                    name: currentChannelName,
                    icon: currentChannelIcon,
                    programs: []
                )
            }
            
        case "display-name":
            if !currentChannelId.isEmpty && currentChannelName.isEmpty {
                currentChannelName = content
            }
            
        case "programme":
            if !currentProgramChannelId.isEmpty,
               let start = currentProgramStart,
               let end = currentProgramEnd {
                let program = EPGProgram(
                    channelId: currentProgramChannelId,
                    title: currentProgramTitle,
                    startDate: start,
                    endDate: end,
                    desc: currentProgramDesc.isEmpty ? nil : currentProgramDesc,
                    category: currentProgramCategory.isEmpty ? nil : currentProgramCategory
                )
                
                if programs[currentProgramChannelId] == nil {
                    programs[currentProgramChannelId] = []
                }
                programs[currentProgramChannelId]?.append(program)
            }
            
        case "title":
            currentProgramTitle = content
            
        case "desc":
            currentProgramDesc = content
            
        case "category":
            currentProgramCategory = content
            
        default:
            break
        }
        
        currentElement = ""
    }
    
    private func parseDate(_ string: String) -> Date? {
        // XMLTV 日期格式: 20231225120000 +0800
        var dateString = string
        
        // 处理没有空格的时区
        if dateString.count >= 14 && !dateString.contains(" ") {
            let index = dateString.index(dateString.startIndex, offsetBy: 14)
            dateString = String(dateString[..<index]) + " " + String(dateString[index...])
        }
        
        return dateFormatter.date(from: dateString)
    }
}

// MARK: - 错误类型

enum EPGError: LocalizedError {
    case fetchFailed
    case parseFailed
    case noData
    
    var errorDescription: String? {
        switch self {
        case .fetchFailed:
            return "EPG 数据获取失败"
        case .parseFailed:
            return "EPG 数据解析失败"
        case .noData:
            return "没有 EPG 数据"
        }
    }
}
