//
//  AppConfig.swift
//  LivePeek
//
//  数据模型：配置（频道容器）
//

import Foundation
import SwiftData

/// 配置类型
enum ConfigType: String, Codable, CaseIterable {
    case subscription = "subscription"  // 订阅 URL
    case local = "local"                // 本地文件
    case blank = "blank"                // 空白配置（手动添加）
    
    var displayName: String {
        switch self {
        case .subscription: return "订阅源"
        case .local: return "本地文件"
        case .blank: return "自定义"
        }
    }
    
    var icon: String {
        switch self {
        case .subscription: return "link"
        case .local: return "doc"
        case .blank: return "plus.square"
        }
    }
}

/// 配置模型 - 每个配置是一个"频道容器"
@Model
final class AppConfig {
    @Attribute(.unique) var id: UUID
    var name: String
    var type: ConfigType
    var sourceURL: String?          // 订阅 URL（subscription 类型）
    var localPath: String?          // 本地文件路径（local 类型）
    var isEnabled: Bool
    var epgURL: String?             // EPG 地址
    var refreshIntervalHours: Int   // 自动刷新间隔（小时）
    var lastRefreshDate: Date?
    var createdAt: Date
    var updatedAt: Date
    
    @Relationship(deleteRule: .cascade, inverse: \Channel.config)
    var channels: [Channel]?
    
    init(
        id: UUID = UUID(),
        name: String,
        type: ConfigType,
        sourceURL: String? = nil,
        localPath: String? = nil,
        isEnabled: Bool = true,
        epgURL: String? = nil,
        refreshIntervalHours: Int = 24
    ) {
        self.id = id
        self.name = name
        self.type = type
        self.sourceURL = sourceURL
        self.localPath = localPath
        self.isEnabled = isEnabled
        self.epgURL = epgURL
        self.refreshIntervalHours = refreshIntervalHours
        self.createdAt = Date()
        self.updatedAt = Date()
    }
    
    /// 是否需要刷新
    var needsRefresh: Bool {
        guard type == .subscription, let lastRefresh = lastRefreshDate else {
            return type == .subscription
        }
        let interval = TimeInterval(refreshIntervalHours * 3600)
        return Date().timeIntervalSince(lastRefresh) > interval
    }
    
    /// 频道数量
    var channelCount: Int {
        channels?.count ?? 0
    }
}
