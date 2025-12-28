//
//  EPGParserTests.swift
//  LivePeekTests
//
//  EPG XMLTV 解析器单元测试
//

import XCTest
@testable import LivePeek

final class EPGParserTests: XCTestCase {
    
    // MARK: - EPGProgram 模型测试
    
    func testEPGProgramIsNowPlaying() {
        let now = Date()
        let oneHourAgo = now.addingTimeInterval(-3600)
        let oneHourLater = now.addingTimeInterval(3600)
        
        let program = EPGProgram(
            channelId: "ch1",
            title: "Test",
            startDate: oneHourAgo,
            endDate: oneHourLater
        )
        
        XCTAssertTrue(program.isNowPlaying)
    }
    
    func testEPGProgramNotPlaying() {
        let now = Date()
        let twoHoursAgo = now.addingTimeInterval(-7200)
        let oneHourAgo = now.addingTimeInterval(-3600)
        
        let program = EPGProgram(
            channelId: "ch1",
            title: "Past Program",
            startDate: twoHoursAgo,
            endDate: oneHourAgo
        )
        
        XCTAssertFalse(program.isNowPlaying)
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
        XCTAssertEqual(program.progress, 0.5, accuracy: 0.05)
    }
    
    func testEPGProgramTimeRange() {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        formatter.timeZone = TimeZone.current
        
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
    
    func testEPGProgramProgressNotPlaying() {
        let now = Date()
        let oneHourLater = now.addingTimeInterval(3600)
        let twoHoursLater = now.addingTimeInterval(7200)
        
        let futureProgram = EPGProgram(
            channelId: "ch1",
            title: "Future",
            startDate: oneHourLater,
            endDate: twoHoursLater
        )
        
        // 未开始的节目进度应为 0
        XCTAssertEqual(futureProgram.progress, 0)
    }
    
    // MARK: - EPGChannel 测试
    
    func testEPGChannelCurrentProgram() {
        let now = Date()
        let oneHourAgo = now.addingTimeInterval(-3600)
        let oneHourLater = now.addingTimeInterval(3600)
        let twoHoursLater = now.addingTimeInterval(7200)
        
        let currentProgram = EPGProgram(
            channelId: "ch1",
            title: "Current",
            startDate: oneHourAgo,
            endDate: oneHourLater
        )
        
        let nextProgram = EPGProgram(
            channelId: "ch1",
            title: "Next",
            startDate: oneHourLater,
            endDate: twoHoursLater
        )
        
        let channel = EPGChannel(
            id: "ch1",
            name: "Test Channel",
            icon: nil,
            programs: [currentProgram, nextProgram]
        )
        
        XCTAssertEqual(channel.currentProgram?.title, "Current")
        XCTAssertEqual(channel.nextProgram?.title, "Next")
    }
    
    func testEPGChannelNoCurrentProgram() {
        let now = Date()
        let oneHourLater = now.addingTimeInterval(3600)
        let twoHoursLater = now.addingTimeInterval(7200)
        
        let futureProgram = EPGProgram(
            channelId: "ch1",
            title: "Future",
            startDate: oneHourLater,
            endDate: twoHoursLater
        )
        
        let channel = EPGChannel(
            id: "ch1",
            name: "Test Channel",
            icon: nil,
            programs: [futureProgram]
        )
        
        XCTAssertNil(channel.currentProgram)
        XCTAssertEqual(channel.nextProgram?.title, "Future")
    }
}
