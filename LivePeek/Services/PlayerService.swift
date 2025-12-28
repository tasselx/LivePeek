//
//  PlayerService.swift
//  LivePeek
//
//  服务：播放器管理（单例播放、切台）
//

import Foundation
import AVFoundation
import Combine

/// 播放状态
enum PlaybackState: Equatable {
    case idle
    case loading
    case playing
    case paused
    case error(String)
    
    var isPlaying: Bool {
        if case .playing = self { return true }
        return false
    }
}

/// 画面比例
enum VideoAspectRatio: String, CaseIterable {
    case fit = "fit"
    case fill = "fill"
    case stretch = "stretch"
    
    var displayName: String {
        switch self {
        case .fit: return "适应"
        case .fill: return "填充"
        case .stretch: return "拉伸"
        }
    }
}

/// 播放器服务（单例）
@MainActor
final class PlayerService: ObservableObject {
    static let shared = PlayerService()
    
    // MARK: - Published Properties
    
    @Published private(set) var player: AVPlayer
    @Published private(set) var currentChannel: Channel?
    @Published private(set) var state: PlaybackState = .idle
    @Published var volume: Float = 1.0 {
        didSet { player.volume = volume }
    }
    @Published var isMuted: Bool = false {
        didSet { player.isMuted = isMuted }
    }
    @Published var aspectRatio: VideoAspectRatio = .fit
    @Published private(set) var latencyMs: Int?
    
    // 频道列表（用于换台）
    @Published var channelList: [Channel] = []
    @Published var currentIndex: Int = 0
    
    // MARK: - Private Properties
    
    private var cancellables = Set<AnyCancellable>()
    private var timeObserver: Any?
    private var playStartTime: Date?
    private var itemStatusObserver: NSKeyValueObservation?
    
    // MARK: - Init
    
    private init() {
        self.player = AVPlayer()
        setupObservers()
    }
    
    // MARK: - 播放控制
    
    /// 播放频道
    func play(_ channel: Channel) {
        guard let url = URL(string: channel.streamURL) else {
            state = .error("无效的播放地址")
            return
        }
        
        // 记录开始时间（用于计算延迟）
        playStartTime = Date()
        state = .loading
        currentChannel = channel
        latencyMs = nil
        
        // 更新当前索引
        if let index = channelList.firstIndex(where: { $0.id == channel.id }) {
            currentIndex = index
        }
        
        // 创建播放项
        let asset = AVURLAsset(url: url, options: [
            "AVURLAssetHTTPHeaderFieldsKey": [
                "User-Agent": "LivePeek/1.0"
            ]
        ])
        
        let item = AVPlayerItem(asset: asset)
        
        // 监听播放项状态
        itemStatusObserver?.invalidate()
        itemStatusObserver = item.observe(\.status, options: [.new]) { [weak self] item, _ in
            Task { @MainActor in
                self?.handleItemStatus(item.status, error: item.error)
            }
        }
        
        player.replaceCurrentItem(with: item)
        player.play()
    }
    
    /// 暂停
    func pause() {
        player.pause()
        state = .paused
    }
    
    /// 继续播放
    func resume() {
        player.play()
        state = .playing
    }
    
    /// 停止
    func stop() {
        player.pause()
        player.replaceCurrentItem(with: nil)
        currentChannel = nil
        state = .idle
        latencyMs = nil
    }
    
    /// 切换播放/暂停
    func togglePlayPause() {
        if state.isPlaying {
            pause()
        } else if case .paused = state {
            resume()
        }
    }
    
    // MARK: - 换台
    
    /// 上一台
    func previousChannel() {
        guard !channelList.isEmpty else { return }
        currentIndex = (currentIndex - 1 + channelList.count) % channelList.count
        play(channelList[currentIndex])
    }
    
    /// 下一台
    func nextChannel() {
        guard !channelList.isEmpty else { return }
        currentIndex = (currentIndex + 1) % channelList.count
        play(channelList[currentIndex])
    }
    
    /// 跳转到指定频道
    func jumpToChannel(at index: Int) {
        guard index >= 0 && index < channelList.count else { return }
        currentIndex = index
        play(channelList[currentIndex])
    }
    
    // MARK: - 音量控制
    
    func increaseVolume() {
        volume = min(1.0, volume + 0.1)
    }
    
    func decreaseVolume() {
        volume = max(0.0, volume - 0.1)
    }
    
    func toggleMute() {
        isMuted.toggle()
    }
    
    // MARK: - Private Methods
    
    private func setupObservers() {
        // 监听播放器时间控制状态
        player.publisher(for: \.timeControlStatus)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] status in
                self?.handleTimeControlStatus(status)
            }
            .store(in: &cancellables)
        
        // 监听播放错误
        NotificationCenter.default.publisher(for: .AVPlayerItemFailedToPlayToEndTime)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] notification in
                if let error = notification.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error {
                    self?.state = .error(error.localizedDescription)
                }
            }
            .store(in: &cancellables)
        
        // 监听播放结束
        NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                // 直播流通常不会结束，但如果结束了可以尝试重连
                self?.handlePlaybackEnded()
            }
            .store(in: &cancellables)
    }
    
    private func handleItemStatus(_ status: AVPlayerItem.Status, error: Error?) {
        switch status {
        case .readyToPlay:
            // 计算首帧延迟
            if let startTime = playStartTime {
                let latency = Int(Date().timeIntervalSince(startTime) * 1000)
                self.latencyMs = latency
                
                // 更新频道的延迟记录
                currentChannel?.recordPlay(latencyMs: latency)
            }
            state = .playing
            
        case .failed:
            let errorMessage = error?.localizedDescription ?? "播放失败"
            state = .error(parsePlaybackError(error))
            
        case .unknown:
            break
            
        @unknown default:
            break
        }
    }
    
    private func handleTimeControlStatus(_ status: AVPlayer.TimeControlStatus) {
        switch status {
        case .playing:
            if case .loading = state {
                // 首次开始播放，计算延迟
                if let startTime = playStartTime, latencyMs == nil {
                    latencyMs = Int(Date().timeIntervalSince(startTime) * 1000)
                }
            }
            state = .playing
            
        case .paused:
            if case .playing = state {
                state = .paused
            }
            
        case .waitingToPlayAtSpecifiedRate:
            if case .playing = state {
                // 缓冲中，保持播放状态
            }
            
        @unknown default:
            break
        }
    }
    
    private func handlePlaybackEnded() {
        // 对于直播流，尝试重新播放
        if let channel = currentChannel {
            play(channel)
        }
    }
    
    private func parsePlaybackError(_ error: Error?) -> String {
        guard let error = error as NSError? else {
            return "未知播放错误"
        }
        
        switch error.code {
        case -1003:
            return "无法找到服务器"
        case -1004:
            return "无法连接到服务器"
        case -1009:
            return "网络连接已断开"
        case -1200:
            return "SSL 连接错误"
        case -12939:
            return "不支持的媒体格式"
        case -16840:
            return "访问被拒绝 (403)"
        case -12660:
            return "资源不存在 (404)"
        default:
            return error.localizedDescription
        }
    }
}
