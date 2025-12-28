//
//  ChannelViewModel.swift
//  LivePeek
//
//  视图模型：频道列表
//

import Foundation
import SwiftData
import Combine

/// 频道列表视图模型
@MainActor
final class ChannelViewModel: ObservableObject {
    // MARK: - Published Properties
    
    @Published var channels: [Channel] = []
    @Published var filteredChannels: [Channel] = []
    @Published var groups: [ChannelGroup] = []
    @Published var selectedGroup: ChannelGroup?
    @Published var selectedChannel: Channel?
    
    @Published var searchText = ""
    @Published var isLoading = false
    @Published var error: Error?
    @Published var showError = false
    
    // 显示模式
    @Published var displayMode: DisplayMode = .list
    
    enum DisplayMode: String, CaseIterable {
        case list = "列表"
        case grid = "卡片"
    }
    
    // MARK: - Private Properties
    
    private var modelContext: ModelContext?
    private let configService = ConfigService.shared
    private var cancellables = Set<AnyCancellable>()
    
    // MARK: - Init
    
    init() {
        setupSearchDebounce()
    }
    
    func setModelContext(_ context: ModelContext) {
        self.modelContext = context
        configService.setModelContext(context)
        loadChannels()
    }
    
    // MARK: - 加载频道
    
    func loadChannels() {
        guard let context = modelContext else { return }
        
        // 先获取所有频道，然后在代码中过滤
        let descriptor = FetchDescriptor<Channel>(
            sortBy: [
                SortDescriptor(\.groupTitle),
                SortDescriptor(\.name)
            ]
        )
        
        do {
            let allChannels = try context.fetch(descriptor)
            // 只保留启用配置的频道
            channels = allChannels.filter { $0.config?.isEnabled == true }
            buildGroups()
            filterChannels()
        } catch {
            self.error = error
            showError = true
        }
    }
    
    // MARK: - 分组
    
    private func buildGroups() {
        var groupDict: [String: [Channel]] = [:]
        var favorites: [Channel] = []
        var recent: [Channel] = []
        
        for channel in channels {
            // 收藏
            if channel.isFavorite {
                favorites.append(channel)
            }
            
            // 最近播放（7天内）
            if let lastPlayed = channel.lastPlayedAt,
               Date().timeIntervalSince(lastPlayed) < 7 * 24 * 3600 {
                recent.append(channel)
            }
            
            // 按分组
            let group = channel.groupTitle
            if groupDict[group] == nil {
                groupDict[group] = []
            }
            groupDict[group]?.append(channel)
        }
        
        // 构建分组列表
        var result: [ChannelGroup] = []
        
        // 收藏（如果有）
        if !favorites.isEmpty {
            result.append(ChannelGroup(
                id: "favorites",
                name: "收藏",
                icon: "star.fill",
                channels: favorites.sorted { $0.name < $1.name }
            ))
        }
        
        // 最近播放（如果有）
        if !recent.isEmpty {
            result.append(ChannelGroup(
                id: "recent",
                name: "最近播放",
                icon: "clock.fill",
                channels: recent.sorted { ($0.lastPlayedAt ?? .distantPast) > ($1.lastPlayedAt ?? .distantPast) }
            ))
        }
        
        // 全部频道
        result.append(ChannelGroup(
            id: "all",
            name: "全部频道",
            icon: "tv",
            channels: channels
        ))
        
        // 其他分组
        for (name, groupChannels) in groupDict.sorted(by: { $0.key < $1.key }) {
            result.append(ChannelGroup(
                id: name,
                name: name,
                icon: "folder",
                channels: groupChannels.sorted { $0.name < $1.name }
            ))
        }
        
        groups = result
        
        // 默认选中第一个分组
        if selectedGroup == nil {
            selectedGroup = groups.first
        }
    }
    
    // MARK: - 搜索
    
    private func setupSearchDebounce() {
        $searchText
            .debounce(for: .milliseconds(300), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.filterChannels()
            }
            .store(in: &cancellables)
    }
    
    private func filterChannels() {
        let baseChannels = selectedGroup?.channels ?? channels
        
        if searchText.isEmpty {
            filteredChannels = baseChannels
        } else {
            let query = searchText.lowercased()
            filteredChannels = baseChannels.filter { channel in
                channel.name.lowercased().contains(query) ||
                channel.groupTitle.lowercased().contains(query)
            }
        }
    }
    
    func selectGroup(_ group: ChannelGroup) {
        selectedGroup = group
        filterChannels()
    }
    
    // MARK: - 收藏
    
    func toggleFavorite(_ channel: Channel) {
        do {
            try configService.toggleFavorite(channel)
            loadChannels()
        } catch {
            self.error = error
            showError = true
        }
    }
    
    // MARK: - 播放
    
    func playChannel(_ channel: Channel) {
        selectedChannel = channel
        
        // 更新播放器的频道列表
        let playerService = PlayerService.shared
        playerService.channelList = filteredChannels
        playerService.play(channel)
    }
    
    // MARK: - 添加频道（空白配置）
    
    func addChannel(to config: AppConfig, name: String, url: String, group: String = "未分组", logo: String? = nil) {
        do {
            try configService.addChannel(
                to: config,
                name: name,
                streamURL: url,
                groupTitle: group,
                logoURL: logo
            )
            loadChannels()
        } catch {
            self.error = error
            showError = true
        }
    }
    
    func deleteChannel(_ channel: Channel) {
        do {
            try configService.deleteChannel(channel)
            loadChannels()
        } catch {
            self.error = error
            showError = true
        }
    }
}
