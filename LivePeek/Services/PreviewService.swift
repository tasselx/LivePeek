//
//  PreviewService.swift
//  LivePeek
//
//  服务：实时预览管理（并发控制、复用）
//

import Foundation
import AVFoundation
import AppKit
import Combine

/// 预览项
struct PreviewItem: Identifiable {
    let id: UUID
    let channelId: UUID
    let player: AVPlayer
    var thumbnail: NSImage?
    var isActive: Bool
    var lastUpdate: Date
}

/// 预览服务 - 控制实时预览的并发和资源
actor PreviewService {
    static let shared = PreviewService()
    
    // MARK: - 配置
    
    /// 最大同时预览数
    private let maxConcurrentPreviews = 4
    
    /// 预览缓冲时间（秒）
    private let previewBufferDuration: TimeInterval = 2.0
    
    /// 缩略图更新间隔（秒）
    private let thumbnailUpdateInterval: TimeInterval = 5.0
    
    // MARK: - 状态
    
    private var activePreviews: [UUID: PreviewItem] = [:]
    private var pendingRequests: [UUID] = []
    private var thumbnailCache: [UUID: NSImage] = [:]
    private var thumbnailGenerators: [UUID: AVAssetImageGenerator] = [:]
    
    // 性能监控
    private var previewStartTimes: [UUID: Date] = [:]
    
    private init() {}
    
    // MARK: - 公开方法
    
    /// 请求预览播放器
    func requestPreview(for channel: Channel) async -> AVPlayer? {
        let channelId = channel.id
        
        // 如果已有活跃预览，直接返回
        if let existing = activePreviews[channelId], existing.isActive {
            return existing.player
        }
        
        // 检查是否达到并发上限
        if activePreviews.count >= maxConcurrentPreviews {
            // 移除最旧的预览
            await removeOldestPreview()
        }
        
        // 创建新预览
        guard let url = URL(string: channel.streamURL) else { return nil }
        
        let player = createPreviewPlayer(url: url)
        let item = PreviewItem(
            id: UUID(),
            channelId: channelId,
            player: player,
            thumbnail: thumbnailCache[channelId],
            isActive: true,
            lastUpdate: Date()
        )
        
        activePreviews[channelId] = item
        previewStartTimes[channelId] = Date()
        
        // 开始播放（静音）
        player.play()
        
        // 异步生成缩略图
        Task {
            await generateThumbnail(for: channel)
        }
        
        return player
    }
    
    /// 释放预览
    func releasePreview(for channelId: UUID) {
        guard var item = activePreviews[channelId] else { return }
        
        item.player.pause()
        item.player.replaceCurrentItem(with: nil)
        item.isActive = false
        
        // 保存最后的缩略图
        if let thumbnail = item.thumbnail {
            thumbnailCache[channelId] = thumbnail
        }
        
        activePreviews.removeValue(forKey: channelId)
        previewStartTimes.removeValue(forKey: channelId)
    }
    
    /// 释放所有预览
    func releaseAllPreviews() {
        for (channelId, _) in activePreviews {
            releasePreview(for: channelId)
        }
    }
    
    /// 获取缓存的缩略图
    func getCachedThumbnail(for channelId: UUID) -> NSImage? {
        return thumbnailCache[channelId]
    }
    
    /// 获取当前活跃预览数
    func getActivePreviewCount() -> Int {
        return activePreviews.count
    }
    
    /// 获取性能统计
    func getPerformanceStats() -> PreviewPerformanceStats {
        let activeCount = activePreviews.count
        let cacheCount = thumbnailCache.count
        
        var avgStartupTime: TimeInterval = 0
        if !previewStartTimes.isEmpty {
            let totalTime = previewStartTimes.values.reduce(0) { $0 + Date().timeIntervalSince($1) }
            avgStartupTime = totalTime / Double(previewStartTimes.count)
        }
        
        return PreviewPerformanceStats(
            activePreviewCount: activeCount,
            cachedThumbnailCount: cacheCount,
            averageStartupTime: avgStartupTime,
            maxConcurrentPreviews: maxConcurrentPreviews
        )
    }
    
    // MARK: - 私有方法
    
    private func createPreviewPlayer(url: URL) -> AVPlayer {
        let asset = AVURLAsset(url: url, options: [
            "AVURLAssetHTTPHeaderFieldsKey": [
                "User-Agent": "LivePeek/1.0"
            ]
        ])
        
        let item = AVPlayerItem(asset: asset)
        
        // 设置较小的缓冲
        item.preferredForwardBufferDuration = previewBufferDuration
        
        let player = AVPlayer(playerItem: item)
        player.isMuted = true  // 预览静音
        player.volume = 0
        
        // 降低预览质量以节省资源
        if #available(macOS 12.0, *) {
            player.audiovisualBackgroundPlaybackPolicy = .pauses
        }
        
        return player
    }
    
    private func removeOldestPreview() async {
        // 找到最旧的预览
        guard let oldest = activePreviews.min(by: { $0.value.lastUpdate < $1.value.lastUpdate }) else {
            return
        }
        
        releasePreview(for: oldest.key)
    }
    
    private func generateThumbnail(for channel: Channel) async {
        guard let url = URL(string: channel.streamURL) else { return }
        
        let asset = AVURLAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 320, height: 180)
        
        thumbnailGenerators[channel.id] = generator
        
        do {
            let time = CMTime(seconds: 1, preferredTimescale: 600)
            let cgImage = try await generator.image(at: time).image
            let thumbnail = NSImage(cgImage: cgImage, size: NSSize(width: 320, height: 180))
            
            thumbnailCache[channel.id] = thumbnail
            
            if var item = activePreviews[channel.id] {
                item.thumbnail = thumbnail
                item.lastUpdate = Date()
                activePreviews[channel.id] = item
            }
        } catch {
            // 缩略图生成失败，使用占位图
            print("缩略图生成失败: \(error)")
        }
        
        thumbnailGenerators.removeValue(forKey: channel.id)
    }
}

// MARK: - 性能统计

struct PreviewPerformanceStats {
    let activePreviewCount: Int
    let cachedThumbnailCount: Int
    let averageStartupTime: TimeInterval
    let maxConcurrentPreviews: Int
    
    var utilizationPercentage: Double {
        Double(activePreviewCount) / Double(maxConcurrentPreviews) * 100
    }
    
    var formattedStartupTime: String {
        String(format: "%.1fs", averageStartupTime)
    }
}

// MARK: - 预览视图模型

@MainActor
final class ChannelPreviewViewModel: ObservableObject {
    @Published var player: AVPlayer?
    @Published var thumbnail: NSImage?
    @Published var isLoading = false
    @Published var hasError = false
    
    private let channel: Channel
    private var isVisible = false
    
    init(channel: Channel) {
        self.channel = channel
    }
    
    func onAppear() {
        guard !isVisible else { return }
        isVisible = true
        
        Task {
            isLoading = true
            
            // 先尝试获取缓存的缩略图
            if let cached = await PreviewService.shared.getCachedThumbnail(for: channel.id) {
                thumbnail = cached
            }
            
            // 请求实时预览
            if let previewPlayer = await PreviewService.shared.requestPreview(for: channel) {
                player = previewPlayer
            }
            
            isLoading = false
        }
    }
    
    func onDisappear() {
        guard isVisible else { return }
        isVisible = false
        
        Task {
            await PreviewService.shared.releasePreview(for: channel.id)
            player = nil
        }
    }
}
