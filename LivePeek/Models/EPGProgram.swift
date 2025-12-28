//
//  EPGProgram.swift
//  LivePeek
//
//  数据模型：EPG 节目
//

import Foundation
import SwiftData

/// EPG 节目模型
@Model
final class EPGProgram {
    @Attribute(.unique) var id: UUID
    var channelId: String           // tvg-id
    var title: String
    var startDate: Date
    var endDate: Date
    var desc: String?
    var category: String?
    var icon: String?
    var createdAt: Date
    
    init(
        id: UUID = UUID(),
        channelId: String,
        title: String,
        startDate: Date,
        endDate: Date,
        desc: String? = nil,
        category: String? = nil,
        icon: String? = nil
    ) {
        self.id = id
        self.channelId = channelId
        self.title = title
        self.startDate = startDate
        self.endDate = endDate
        self.desc = desc
        self.category = category
        self.icon = icon
        self.createdAt = Date()
    }
    
    /// 是否正在播出
    var isNowPlaying: Bool {
        let now = Date()
        return startDate <= now && endDate > now
    }
    
    /// 节目时长（分钟）
    var durationMinutes: Int {
        Int(endDate.timeIntervalSince(startDate) / 60)
    }
    
    /// 播出进度（0-1）
    var progress: Double {
        guard isNowPlaying else { return 0 }
        let now = Date()
        let total = endDate.timeIntervalSince(startDate)
        let elapsed = now.timeIntervalSince(startDate)
        return min(1, max(0, elapsed / total))
    }
    
    /// 格式化时间
    var timeRange: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return "\(formatter.string(from: startDate)) - \(formatter.string(from: endDate))"
    }
}

// MARK: - EPG 频道信息（非持久化，用于解析）
struct EPGChannel: Identifiable {
    let id: String
    let name: String
    let icon: String?
    var programs: [EPGProgram]
    
    init(id: String, name: String, icon: String?, programs: [EPGProgram]) {
        self.id = id
        self.name = name
        self.icon = icon
        self.programs = programs
    }
    
    /// 当前节目
    var currentProgram: EPGProgram? {
        programs.first { $0.isNowPlaying }
    }
    
    /// 下一个节目
    var nextProgram: EPGProgram? {
        let now = Date()
        return programs.first { $0.startDate > now }
    }
}
