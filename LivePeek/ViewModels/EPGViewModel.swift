//
//  EPGViewModel.swift
//  LivePeek
//
//  视图模型：EPG 节目单
//

import Foundation
import SwiftData
import Combine

/// EPG 视图模型
@MainActor
final class EPGViewModel: ObservableObject {
    // MARK: - Published Properties
    
    @Published var programs: [EPGProgram] = []
    @Published var selectedDate: Date = Date()
    @Published var isLoading = false
    @Published var error: Error?
    @Published var showError = false
    @Published var lastUpdateTime: Date?
    
    // MARK: - Private Properties
    
    private let epgService = EPGService.shared
    private var currentChannel: Channel?
    
    // MARK: - Init
    
    init() {}
    
    // MARK: - 加载 EPG
    
    /// 从 URL 加载 EPG
    func loadEPG(from urlString: String) async {
        guard let url = URL(string: urlString) else {
            error = EPGError.fetchFailed
            showError = true
            return
        }
        
        isLoading = true
        defer { isLoading = false }
        
        do {
            try await epgService.loadEPG(from: url)
            lastUpdateTime = Date()
            
            // 如果有当前频道，刷新节目列表
            if let channel = currentChannel {
                await loadPrograms(for: channel)
            }
        } catch {
            self.error = error
            showError = true
        }
    }
    
    /// 加载频道的节目列表
    func loadPrograms(for channel: Channel) async {
        currentChannel = channel
        programs = await epgService.getPrograms(for: channel, date: selectedDate)
    }
    
    /// 获取当前节目
    func getCurrentProgram(for channel: Channel) async -> EPGProgram? {
        return await epgService.getCurrentProgram(for: channel)
    }
    
    /// 获取下一个节目
    func getNextProgram(for channel: Channel) async -> EPGProgram? {
        return await epgService.getNextProgram(for: channel)
    }
    
    // MARK: - 日期选择
    
    func selectDate(_ date: Date) async {
        selectedDate = date
        if let channel = currentChannel {
            await loadPrograms(for: channel)
        }
    }
    
    func goToPreviousDay() async {
        if let newDate = Calendar.current.date(byAdding: .day, value: -1, to: selectedDate) {
            await selectDate(newDate)
        }
    }
    
    func goToNextDay() async {
        if let newDate = Calendar.current.date(byAdding: .day, value: 1, to: selectedDate) {
            await selectDate(newDate)
        }
    }
    
    func goToToday() async {
        await selectDate(Date())
    }
    
    // MARK: - 缓存管理
    
    func clearCache() async {
        await epgService.clearCache()
        programs = []
        lastUpdateTime = nil
    }
    
    func isCacheValid() async -> Bool {
        return await epgService.isCacheValid()
    }
}

// MARK: - EPG 显示辅助

extension EPGProgram {
    /// 状态标签
    var statusLabel: String {
        if isNowPlaying {
            return "正在播出"
        } else if startDate > Date() {
            return "即将播出"
        } else {
            return "已结束"
        }
    }
    
    /// 状态颜色
    var statusColor: String {
        if isNowPlaying {
            return "green"
        } else if startDate > Date() {
            return "blue"
        } else {
            return "gray"
        }
    }
}
