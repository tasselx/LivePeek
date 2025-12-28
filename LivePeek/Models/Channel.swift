//
//  Channel.swift
//  LivePeek
//
//  数据模型：频道
//

import Foundation
import SwiftData

/// 频道模型
@Model
final class Channel {
    @Attribute(.unique) var id: UUID
    var name: String
    var streamURL: String
    var groupTitle: String
    var logoURL: String?
    var tvgId: String?
    var tvgName: String?
    var isFavorite: Bool
    var lastLatencyMs: Int?         // 最近一次延迟（毫秒）
    var lastPlayedAt: Date?
    var playCount: Int
    var createdAt: Date
    var updatedAt: Date
    
    // 回看支持
    var catchupType: String?        // shift, append, flussonic 等
    var catchupDays: Int?
    var catchupSource: String?
    
    var config: AppConfig?
    
    init(
        id: UUID = UUID(),
        name: String,
        streamURL: String,
        groupTitle: String = "未分组",
        logoURL: String? = nil,
        tvgId: String? = nil,
        tvgName: String? = nil,
        isFavorite: Bool = false,
        catchupType: String? = nil,
        catchupDays: Int? = nil,
        catchupSource: String? = nil
    ) {
        self.id = id
        self.name = name
        self.streamURL = streamURL
        self.groupTitle = groupTitle
        self.logoURL = logoURL
        self.tvgId = tvgId
        self.tvgName = tvgName
        self.isFavorite = isFavorite
        self.catchupType = catchupType
        self.catchupDays = catchupDays
        self.catchupSource = catchupSource
        self.playCount = 0
        self.createdAt = Date()
        self.updatedAt = Date()
    }
    
    /// 是否支持回看
    var supportsCatchup: Bool {
        catchupType != nil && catchupDays != nil && catchupDays! > 0
    }
    
    /// 用于 EPG 匹配的标识符
    var epgMatchId: String {
        tvgId ?? tvgName ?? name
    }
    
    /// 更新播放记录
    func recordPlay(latencyMs: Int? = nil) {
        lastPlayedAt = Date()
        playCount += 1
        if let latency = latencyMs {
            lastLatencyMs = latency
        }
        updatedAt = Date()
    }
}

// MARK: - 频道分组
struct ChannelGroup: Identifiable, Hashable {
    let id: String
    let name: String
    let icon: String
    var channels: [Channel]
    
    static let favorites = ChannelGroup(id: "favorites", name: "收藏", icon: "star.fill", channels: [])
    static let recent = ChannelGroup(id: "recent", name: "最近播放", icon: "clock.fill", channels: [])
    static let all = ChannelGroup(id: "all", name: "全部频道", icon: "tv", channels: [])
}
