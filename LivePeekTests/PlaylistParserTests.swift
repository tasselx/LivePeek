//
//  PlaylistParserTests.swift
//  LivePeekTests
//
//  M3U 解析器单元测试
//

import XCTest
@testable import LivePeek

final class PlaylistParserTests: XCTestCase {
    
    var parser: PlaylistParserService!
    
    override func setUp() async throws {
        parser = PlaylistParserService.shared
    }
    
    // MARK: - M3U 解析测试
    
    func testParseBasicM3U() async {
        let content = """
        #EXTM3U
        #EXTINF:-1,Test Channel 1
        http://example.com/stream1.m3u8
        #EXTINF:-1,Test Channel 2
        http://example.com/stream2.m3u8
        """
        
        let result = await parser.parse(content: content)
        
        XCTAssertTrue(result.isSuccess)
        XCTAssertEqual(result.channels.count, 2)
        XCTAssertEqual(result.channels[0].name, "Test Channel 1")
        XCTAssertEqual(result.channels[0].streamURL, "http://example.com/stream1.m3u8")
        XCTAssertEqual(result.channels[1].name, "Test Channel 2")
    }
    
    func testParseM3UWithAttributes() async {
        let content = """
        #EXTM3U
        #EXTINF:-1 tvg-id="ch1" tvg-name="Channel One" tvg-logo="http://example.com/logo1.png" group-title="News",News Channel
        http://example.com/news.m3u8
        """
        
        let result = await parser.parse(content: content)
        
        XCTAssertTrue(result.isSuccess)
        XCTAssertEqual(result.channels.count, 1)
        
        let channel = result.channels[0]
        XCTAssertEqual(channel.name, "News Channel")
        XCTAssertEqual(channel.tvgId, "ch1")
        XCTAssertEqual(channel.tvgName, "Channel One")
        XCTAssertEqual(channel.logoURL, "http://example.com/logo1.png")
        XCTAssertEqual(channel.groupTitle, "News")
    }
    
    func testParseM3UWithCatchup() async {
        let content = """
        #EXTM3U
        #EXTINF:-1 catchup="shift" catchup-days="7" catchup-source="http://example.com/catchup",Catchup Channel
        http://example.com/live.m3u8
        """
        
        let result = await parser.parse(content: content)
        
        XCTAssertTrue(result.isSuccess)
        XCTAssertEqual(result.channels.count, 1)
        
        let channel = result.channels[0]
        XCTAssertEqual(channel.catchupType, "shift")
        XCTAssertEqual(channel.catchupDays, 7)
        XCTAssertEqual(channel.catchupSource, "http://example.com/catchup")
    }
    
    func testParseM3UWithEmptyLines() async {
        let content = """
        #EXTM3U
        
        #EXTINF:-1,Channel 1
        
        http://example.com/stream1.m3u8
        
        #EXTINF:-1,Channel 2
        http://example.com/stream2.m3u8
        
        """
        
        let result = await parser.parse(content: content)
        
        XCTAssertTrue(result.isSuccess)
        XCTAssertEqual(result.channels.count, 2)
    }
    
    func testParseM3UWithNoGroupTitle() async {
        let content = """
        #EXTM3U
        #EXTINF:-1,No Group Channel
        http://example.com/stream.m3u8
        """
        
        let result = await parser.parse(content: content)
        
        XCTAssertTrue(result.isSuccess)
        XCTAssertEqual(result.channels[0].groupTitle, "未分组")
    }
    
    func testParseM3UWithInvalidURL() async {
        let content = """
        #EXTM3U
        #EXTINF:-1,Invalid Channel
        not-a-valid-url
        """
        
        let result = await parser.parse(content: content)
        
        XCTAssertEqual(result.channels.count, 0)
        XCTAssertEqual(result.errors.count, 1)
    }
    
    func testParseM3UWithMultipleProtocols() async {
        let content = """
        #EXTM3U
        #EXTINF:-1,HTTP Channel
        http://example.com/stream.m3u8
        #EXTINF:-1,HTTPS Channel
        https://example.com/stream.m3u8
        #EXTINF:-1,RTMP Channel
        rtmp://example.com/live/stream
        #EXTINF:-1,RTSP Channel
        rtsp://example.com/stream
        """
        
        let result = await parser.parse(content: content)
        
        XCTAssertTrue(result.isSuccess)
        XCTAssertEqual(result.channels.count, 4)
    }
    
    // MARK: - TXT 解析测试
    
    func testParseTXTWithComma() async {
        let content = """
        Channel 1,http://example.com/stream1.m3u8
        Channel 2,http://example.com/stream2.m3u8
        """
        
        let result = await parser.parse(content: content)
        
        XCTAssertTrue(result.isSuccess)
        XCTAssertEqual(result.channels.count, 2)
        XCTAssertEqual(result.channels[0].name, "Channel 1")
        XCTAssertEqual(result.channels[0].streamURL, "http://example.com/stream1.m3u8")
    }
    
    func testParseTXTWithPipe() async {
        let content = """
        Channel 1|http://example.com/stream1.m3u8
        Channel 2|http://example.com/stream2.m3u8
        """
        
        let result = await parser.parse(content: content)
        
        XCTAssertTrue(result.isSuccess)
        XCTAssertEqual(result.channels.count, 2)
    }
    
    func testParseTXTWithGroups() async {
        let content = """
        #News
        News Channel 1,http://example.com/news1.m3u8
        News Channel 2,http://example.com/news2.m3u8
        #Sports
        Sports Channel,http://example.com/sports.m3u8
        """
        
        let result = await parser.parse(content: content)
        
        XCTAssertTrue(result.isSuccess)
        XCTAssertEqual(result.channels.count, 3)
        XCTAssertEqual(result.channels[0].groupTitle, "News")
        XCTAssertEqual(result.channels[1].groupTitle, "News")
        XCTAssertEqual(result.channels[2].groupTitle, "Sports")
    }
    
    func testParseTXTWithInvalidLines() async {
        let content = """
        Valid Channel,http://example.com/stream.m3u8
        Invalid Line Without Separator
        Another Valid,http://example.com/stream2.m3u8
        """
        
        let result = await parser.parse(content: content)
        
        XCTAssertEqual(result.channels.count, 2)
        XCTAssertEqual(result.errors.count, 1)
    }
    
    // MARK: - 边界情况测试
    
    func testParseEmptyContent() async {
        let result = await parser.parse(content: "")
        
        XCTAssertEqual(result.channels.count, 0)
    }
    
    func testParseOnlyComments() async {
        let content = """
        #EXTM3U
        # This is a comment
        # Another comment
        """
        
        let result = await parser.parse(content: content)
        
        XCTAssertEqual(result.channels.count, 0)
    }
    
    func testParseURLWithQueryParams() async {
        let content = """
        #EXTM3U
        #EXTINF:-1,Channel with Params
        http://example.com/stream.m3u8?token=abc123&quality=high
        """
        
        let result = await parser.parse(content: content)
        
        XCTAssertTrue(result.isSuccess)
        XCTAssertEqual(result.channels[0].streamURL, "http://example.com/stream.m3u8?token=abc123&quality=high")
    }
    
    func testParseAttributesWithSingleQuotes() async {
        let content = """
        #EXTM3U
        #EXTINF:-1 tvg-id='ch1' tvg-name='Channel One' group-title='News',News Channel
        http://example.com/news.m3u8
        """
        
        let result = await parser.parse(content: content)
        
        XCTAssertTrue(result.isSuccess)
        XCTAssertEqual(result.channels[0].tvgId, "ch1")
        XCTAssertEqual(result.channels[0].tvgName, "Channel One")
        XCTAssertEqual(result.channels[0].groupTitle, "News")
    }
}
