//
//  LivePeekApp.swift
//  LivePeek
//
//  macOS IPTV 播放器
//

import SwiftUI
import SwiftData

@main
struct LivePeekApp: App {
    // SwiftData 容器
    let modelContainer: ModelContainer
    
    // 服务
    @StateObject private var playerService = PlayerService.shared
    
    init() {
        do {
            let schema = Schema([
                AppConfig.self,
                Channel.self,
                EPGProgram.self,
                PlaybackHistory.self
            ])
            
            let modelConfiguration = ModelConfiguration(
                schema: schema,
                isStoredInMemoryOnly: false,
                allowsSave: true
            )
            
            modelContainer = try ModelContainer(
                for: schema,
                configurations: [modelConfiguration]
            )
        } catch {
            fatalError("无法初始化数据库: \(error)")
        }
    }
    
    var body: some Scene {
        WindowGroup {
            MainView()
                .frame(minWidth: 900, minHeight: 600)
        }
        .modelContainer(modelContainer)
        .commands {
            // 自定义菜单
            CommandGroup(replacing: .newItem) {}
            
            CommandMenu("播放") {
                Button("播放/暂停") {
                    playerService.togglePlayPause()
                }
                .keyboardShortcut(.space, modifiers: [])
                
                Divider()
                
                Button("上一台") {
                    playerService.previousChannel()
                }
                .keyboardShortcut(.upArrow, modifiers: [])
                
                Button("下一台") {
                    playerService.nextChannel()
                }
                .keyboardShortcut(.downArrow, modifiers: [])
                
                Divider()
                
                Button("静音") {
                    playerService.toggleMute()
                }
                .keyboardShortcut("m", modifiers: [])
                
                Button("增加音量") {
                    playerService.increaseVolume()
                }
                .keyboardShortcut(.upArrow, modifiers: .command)
                
                Button("减小音量") {
                    playerService.decreaseVolume()
                }
                .keyboardShortcut(.downArrow, modifiers: .command)
            }
            
            CommandMenu("视图") {
                Button("搜索") {
                    // 触发搜索
                }
                .keyboardShortcut("f", modifiers: .command)
                
                Button("刷新") {
                    // 触发刷新
                }
                .keyboardShortcut("r", modifiers: .command)
            }
        }
        
        // 设置窗口
        Settings {
            SettingsView()
                .frame(width: 450, height: 500)
        }
    }
}
