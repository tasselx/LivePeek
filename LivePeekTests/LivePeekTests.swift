//
//  LivePeekTests.swift
//  LivePeekTests
//
//  主测试文件
//

import XCTest
@testable import LivePeek

final class LivePeekTests: XCTestCase {
    
    // MARK: - Channel Model Tests
    
    func testChannelEPGMatchId() {
        // 优先使用 tvgId
        let channel1 = Channel(name: "Test", streamURL: "http://test.com", tvgId: "tvg123", tvgName: "TvgName")
        XCTAssertEqual(channel1.epgMatchId, "tvg123")
        
        // 其次使用 tvgName
        let channel2 = Channel(name: "Test", streamURL: "http://test.com", tvgName: "TvgName")
        XCTAssertEqual(channel2.epgMatchId, "TvgName")
        
        // 最后使用 name
        let channel3 = Channel(name: "Test Channel", streamURL: "http://test.com")
        XCTAssertEqual(channel3.epgMatchId, "Test Channel")
    }
    
    func testChannelSupportsCatchup() {
        let channelWithCatchup = Channel(
            name: "Test",
            streamURL: "http://test.com",
            catchupType: "shift",
            catchupDays: 7
        )
        XCTAssertTrue(channelWithCatchup.supportsCatchup)
        
        let channelWithoutCatchup = Channel(name: "Test", streamURL: "http://test.com")
        XCTAssertFalse(channelWithoutCatchup.supportsCatchup)
        
        let channelWithZeroDays = Channel(
            name: "Test",
            streamURL: "http://test.com",
            catchupType: "shift",
            catchupDays: 0
        )
        XCTAssertFalse(channelWithZeroDays.supportsCatchup)
    }
    
    // MARK: - EPGProgram Model Tests
    
    func testEPGProgramIsNowPlaying() {
        let now = Date()
        let oneHourAgo = now.addingTimeInterval(-3600)
        let oneHourLater = now.addingTimeInterval(3600)
        let twoHoursLater = now.addingTimeInterval(7200)
        
        // 正在播出
        let currentProgram = EPGProgram(
            channelId: "ch1",
            title: "Current",
            startDate: oneHourAgo,
            endDate: oneHourLater
        )
        XCTAssertTrue(currentProgram.isNowPlaying)
        
        // 已结束
        let pastProgram = EPGProgram(
            channelId: "ch1",
            title: "Past",
            startDate: oneHourAgo.addingTimeInterval(-7200),
            endDate: oneHourAgo
        )
        XCTAssertFalse(pastProgram.isNowPlaying)
        
        // 未开始
        let futureProgram = EPGProgram(
            channelId: "ch1",
            title: "Future",
            startDate: oneHourLater,
            endDate: twoHoursLater
        )
        XCTAssertFalse(futureProgram.isNowPlaying)
    }
    
    func testEPGProgramDuration() {
        let start = Date()
        let end = start.addingTimeInterval(5400) // 90 分钟
        
        let program = EPGProgram(
            channelId: "ch1",
            title: "Test",
            startDate: start,
            endDate: end
        )
        
        XCTAssertEqual(program.durationMinutes, 90)
    }
    
    func testEPGProgramProgress() {
        let now = Date()
        let start = now.addingTimeInterval(-1800) // 30 分钟前开始
        let end = now.addingTimeInterval(1800)    // 30 分钟后结束
        
        let program = EPGProgram(
            channelId: "ch1",
            title: "Test",
            startDate: start,
            endDate: end
        )
        
        // 进度应该约为 50%
        XCTAssertEqual(program.progress, 0.5, accuracy: 0.01)
    }
    
    func testEPGProgramTimeRange() {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        
        let start = formatter.date(from: "2023-12-25 14:00")!
        let end = formatter.date(from: "2023-12-25 15:30")!
        
        let program = EPGProgram(
            channelId: "ch1",
            title: "Test",
            startDate: start,
            endDate: end
        )
        
        XCTAssertEqual(program.timeRange, "14:00 - 15:30")
    }
    
    // MARK: - AppConfig Model Tests
    
    func testAppConfigNeedsRefresh() {
        // 订阅配置，从未刷新
        let newSubscription = AppConfig(
            name: "Test",
            type: .subscription,
            sourceURL: "http://test.com/playlist.m3u"
        )
        XCTAssertTrue(newSubscription.needsRefresh)
        
        // 订阅配置，刚刚刷新
        let recentSubscription = AppConfig(
            name: "Test",
            type: .subscription,
            sourceURL: "http://test.com/playlist.m3u",
            refreshIntervalHours: 24
        )
        recentSubscription.lastRefreshDate = Date()
        XCTAssertFalse(recentSubscription.needsRefresh)
        
        // 订阅配置，超过刷新间隔
        let oldSubscription = AppConfig(
            name: "Test",
            type: .subscription,
            sourceURL: "http://test.com/playlist.m3u",
            refreshIntervalHours: 24
        )
        oldSubscription.lastRefreshDate = Date().addingTimeInterval(-25 * 3600)
        XCTAssertTrue(oldSubscription.needsRefresh)
        
        // 本地配置不需要自动刷新
        let localConfig = AppConfig(
            name: "Test",
            type: .local,
            localPath: "/path/to/file.m3u"
        )
        XCTAssertFalse(localConfig.needsRefresh)
        
        // 空白配置不需要刷新
        let blankConfig = AppConfig(name: "Test", type: .blank)
        XCTAssertFalse(blankConfig.needsRefresh)
    }
    
    // MARK: - ConfigType Tests
    
    func testConfigTypeDisplayName() {
        XCTAssertEqual(ConfigType.subscription.displayName, "订阅源")
        XCTAssertEqual(ConfigType.local.displayName, "本地文件")
        XCTAssertEqual(ConfigType.blank.displayName, "自定义")
    }
    
    func testConfigTypeIcon() {
        XCTAssertEqual(ConfigType.subscription.icon, "link")
        XCTAssertEqual(ConfigType.local.icon, "doc")
        XCTAssertEqual(ConfigType.blank.icon, "plus.square")
    }
    
    // MARK: - PlaybackState Tests
    
    func testPlaybackStateIsPlaying() {
        XCTAssertFalse(PlaybackState.idle.isPlaying)
        XCTAssertFalse(PlaybackState.loading.isPlaying)
        XCTAssertTrue(PlaybackState.playing.isPlaying)
        XCTAssertFalse(PlaybackState.paused.isPlaying)
        XCTAssertFalse(PlaybackState.error("test").isPlaying)
    }
    
    // MARK: - VideoAspectRatio Tests
    
    func testVideoAspectRatioDisplayName() {
        XCTAssertEqual(VideoAspectRatio.fit.displayName, "适应")
        XCTAssertEqual(VideoAspectRatio.fill.displayName, "填充")
        XCTAssertEqual(VideoAspectRatio.stretch.displayName, "拉伸")
    }
}
