//
//  PlaybackHistory.swift
//  LivePeek
//
//  数据模型：播放历史
//

import Foundation
import SwiftData

/// 播放历史记录
@Model
final class PlaybackHistory {
    @Attribute(.unique) var id: UUID
    var channelId: UUID
    var channelName: String
    var streamURL: String
    var playedAt: Date
    var duration: TimeInterval       // 播放时长（秒）
    var latencyMs: Int?              // 首帧延迟
    
    init(
        id: UUID = UUID(),
        channelId: UUID,
        channelName: String,
        streamURL: String,
        playedAt: Date = Date(),
        duration: TimeInterval = 0,
        latencyMs: Int? = nil
    ) {
        self.id = id
        self.channelId = channelId
        self.channelName = channelName
        self.streamURL = streamURL
        self.playedAt = playedAt
        self.duration = duration
        self.latencyMs = latencyMs
    }
}

// MARK: - 播放统计
struct PlaybackStats {
    let totalPlayCount: Int
    let totalDuration: TimeInterval
    let averageLatency: Double?
    let mostPlayedChannels: [(name: String, count: Int)]
    
    var formattedDuration: String {
        let hours = Int(totalDuration) / 3600
        let minutes = (Int(totalDuration) % 3600) / 60
        if hours > 0 {
            return "\(hours)小时\(minutes)分钟"
        }
        return "\(minutes)分钟"
    }
    
    var formattedLatency: String {
        guard let latency = averageLatency else { return "N/A" }
        return "\(Int(latency))ms"
    }
}
