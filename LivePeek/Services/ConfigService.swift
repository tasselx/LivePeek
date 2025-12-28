//
//  ConfigService.swift
//  LivePeek
//
//  服务：配置管理（CRUD + 刷新）
//

import Foundation
import SwiftData

/// 配置服务
@MainActor
final class ConfigService: ObservableObject {
    static let shared = ConfigService()
    
    @Published var isRefreshing = false
    @Published var lastError: Error?
    
    private var modelContext: ModelContext?
    
    private init() {}
    
    func setModelContext(_ context: ModelContext) {
        self.modelContext = context
    }
    
    // MARK: - CRUD 操作
    
    /// 创建订阅配置
    func createSubscription(name: String, url: String, epgURL: String? = nil, refreshInterval: Int = 24) async throws -> AppConfig {
        guard let context = modelContext else {
            throw ConfigError.noContext
        }
        
        // 验证 URL
        guard URL(string: url) != nil else {
            throw ConfigError.invalidURL
        }
        
        let config = AppConfig(
            name: name,
            type: .subscription,
            sourceURL: url,
            epgURL: epgURL,
            refreshIntervalHours: refreshInterval
        )
        
        context.insert(config)
        try context.save()
        
        // 立即刷新获取频道
        try await refreshConfig(config)
        
        return config
    }
    
    /// 创建本地文件配置
    func createLocalConfig(name: String, fileURL: URL, epgURL: String? = nil) async throws -> AppConfig {
        guard let context = modelContext else {
            throw ConfigError.noContext
        }
        
        let config = AppConfig(
            name: name,
            type: .local,
            localPath: fileURL.path,
            epgURL: epgURL,
            refreshIntervalHours: 0
        )
        
        context.insert(config)
        try context.save()
        
        // 解析本地文件
        try await refreshConfig(config)
        
        return config
    }
    
    /// 创建空白配置
    func createBlankConfig(name: String) throws -> AppConfig {
        guard let context = modelContext else {
            throw ConfigError.noContext
        }
        
        let config = AppConfig(
            name: name,
            type: .blank
        )
        
        context.insert(config)
        try context.save()
        
        return config
    }
    
    /// 更新配置
    func updateConfig(_ config: AppConfig, name: String? = nil, sourceURL: String? = nil, epgURL: String? = nil, refreshInterval: Int? = nil, isEnabled: Bool? = nil) throws {
        guard let context = modelContext else {
            throw ConfigError.noContext
        }
        
        if let name = name { config.name = name }
        if let url = sourceURL { config.sourceURL = url }
        if let epg = epgURL { config.epgURL = epg }
        if let interval = refreshInterval { config.refreshIntervalHours = interval }
        if let enabled = isEnabled { config.isEnabled = enabled }
        config.updatedAt = Date()
        
        try context.save()
    }
    
    /// 删除配置
    func deleteConfig(_ config: AppConfig) throws {
        guard let context = modelContext else {
            throw ConfigError.noContext
        }
        
        context.delete(config)
        try context.save()
    }
    
    /// 切换配置启用状态
    func toggleConfig(_ config: AppConfig) throws {
        guard let context = modelContext else {
            throw ConfigError.noContext
        }
        
        config.isEnabled.toggle()
        config.updatedAt = Date()
        try context.save()
    }
    
    // MARK: - 刷新操作
    
    /// 刷新配置（重新解析播放列表）
    func refreshConfig(_ config: AppConfig) async throws {
        guard let context = modelContext else {
            throw ConfigError.noContext
        }
        
        isRefreshing = true
        defer { isRefreshing = false }
        
        let parser = PlaylistParserService.shared
        let result: ParseResult
        
        switch config.type {
        case .subscription:
            guard let urlString = config.sourceURL, let url = URL(string: urlString) else {
                throw ConfigError.invalidURL
            }
            result = try await parser.parse(from: url)
            
        case .local:
            guard let path = config.localPath else {
                throw ConfigError.invalidPath
            }
            let fileURL = URL(fileURLWithPath: path)
            result = try await parser.parseLocalFile(at: fileURL)
            
        case .blank:
            // 空白配置不需要刷新
            return
        }
        
        // 清除旧频道
        if let oldChannels = config.channels {
            for channel in oldChannels {
                context.delete(channel)
            }
        }
        
        // 添加新频道
        for parsed in result.channels {
            let channel = Channel(
                name: parsed.name,
                streamURL: parsed.streamURL,
                groupTitle: parsed.groupTitle,
                logoURL: parsed.logoURL,
                tvgId: parsed.tvgId,
                tvgName: parsed.tvgName,
                catchupType: parsed.catchupType,
                catchupDays: parsed.catchupDays,
                catchupSource: parsed.catchupSource
            )
            channel.config = config
            context.insert(channel)
        }
        
        config.lastRefreshDate = Date()
        config.updatedAt = Date()
        
        try context.save()
        
        // 如果有错误，记录但不抛出
        if !result.errors.isEmpty {
            print("解析警告: \(result.errors.count) 个错误")
        }
    }
    
    /// 刷新所有需要刷新的配置
    func refreshAllIfNeeded() async {
        guard let context = modelContext else { return }
        
        let descriptor = FetchDescriptor<AppConfig>(
            predicate: #Predicate<AppConfig> { config in
                config.isEnabled
            }
        )
        
        guard let configs = try? context.fetch(descriptor) else { return }
        
        // 在代码中过滤订阅类型
        let subscriptionConfigs = configs.filter { $0.type == .subscription }
        
        for config in subscriptionConfigs where config.needsRefresh {
            do {
                try await refreshConfig(config)
            } catch {
                print("刷新配置 \(config.name) 失败: \(error)")
            }
        }
    }
    
    // MARK: - 频道操作
    
    /// 添加单个频道到空白配置
    func addChannel(to config: AppConfig, name: String, streamURL: String, groupTitle: String = "未分组", logoURL: String? = nil) throws {
        guard let context = modelContext else {
            throw ConfigError.noContext
        }
        
        guard config.type == .blank else {
            throw ConfigError.invalidOperation("只能向空白配置添加频道")
        }
        
        guard URL(string: streamURL) != nil else {
            throw ConfigError.invalidURL
        }
        
        let channel = Channel(
            name: name,
            streamURL: streamURL,
            groupTitle: groupTitle,
            logoURL: logoURL
        )
        channel.config = config
        context.insert(channel)
        
        config.updatedAt = Date()
        try context.save()
    }
    
    /// 删除频道
    func deleteChannel(_ channel: Channel) throws {
        guard let context = modelContext else {
            throw ConfigError.noContext
        }
        
        context.delete(channel)
        try context.save()
    }
    
    /// 切换收藏状态
    func toggleFavorite(_ channel: Channel) throws {
        guard let context = modelContext else {
            throw ConfigError.noContext
        }
        
        channel.isFavorite.toggle()
        channel.updatedAt = Date()
        try context.save()
    }
}

// MARK: - 错误类型

enum ConfigError: LocalizedError {
    case noContext
    case invalidURL
    case invalidPath
    case invalidOperation(String)
    
    var errorDescription: String? {
        switch self {
        case .noContext:
            return "数据库未初始化"
        case .invalidURL:
            return "无效的 URL 地址"
        case .invalidPath:
            return "无效的文件路径"
        case .invalidOperation(let msg):
            return msg
        }
    }
}
