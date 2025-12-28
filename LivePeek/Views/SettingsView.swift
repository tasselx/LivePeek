//
//  SettingsView.swift
//  LivePeek
//
//  视图：设置
//

import SwiftUI

struct SettingsView: View {
    @AppStorage("previewEnabled") private var previewEnabled = true
    @AppStorage("maxConcurrentPreviews") private var maxConcurrentPreviews = 4
    @AppStorage("autoRefreshEnabled") private var autoRefreshEnabled = true
    @AppStorage("defaultAspectRatio") private var defaultAspectRatio = "fit"
    
    @State private var cacheSize: CacheSizeInfo?
    @State private var previewStats: PreviewPerformanceStats?
    @State private var showClearCacheConfirm = false
    
    var body: some View {
        Form {
            // 播放设置
            Section("播放设置") {
                Picker("默认画面比例", selection: $defaultAspectRatio) {
                    ForEach(VideoAspectRatio.allCases, id: \.rawValue) { ratio in
                        Text(ratio.displayName).tag(ratio.rawValue)
                    }
                }
                
                Toggle("启用自动刷新", isOn: $autoRefreshEnabled)
            }
            
            // 预览设置
            Section("实时预览") {
                Toggle("启用实时预览", isOn: $previewEnabled)
                
                if previewEnabled {
                    Stepper("最大同时预览数: \(maxConcurrentPreviews)", value: $maxConcurrentPreviews, in: 1...8)
                    
                    if let stats = previewStats {
                        HStack {
                            Text("当前活跃预览")
                            Spacer()
                            Text("\(stats.activePreviewCount) / \(stats.maxConcurrentPreviews)")
                                .foregroundColor(.secondary)
                        }
                        
                        HStack {
                            Text("缓存缩略图")
                            Spacer()
                            Text("\(stats.cachedThumbnailCount)")
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }
            
            // 缓存设置
            Section("缓存") {
                if let cache = cacheSize {
                    HStack {
                        Text("内存缓存")
                        Spacer()
                        Text(cache.formattedMemorySize)
                            .foregroundColor(.secondary)
                    }
                    
                    HStack {
                        Text("磁盘缓存")
                        Spacer()
                        Text(cache.formattedDiskSize)
                            .foregroundColor(.secondary)
                    }
                }
                
                Button("清除缓存") {
                    showClearCacheConfirm = true
                }
                .foregroundColor(.red)
            }
            
            // 云同步（预留）
            Section("云同步") {
                HStack {
                    Image(systemName: "icloud")
                        .foregroundColor(.secondary)
                    Text("iCloud 同步")
                    Spacer()
                    Text("即将推出")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.secondary.opacity(0.2))
                        .cornerRadius(4)
                }
            }
            
            // 关于
            Section("关于") {
                HStack {
                    Text("版本")
                    Spacer()
                    Text("1.0.0")
                        .foregroundColor(.secondary)
                }
                
                HStack {
                    Text("构建")
                    Spacer()
                    Text("1")
                        .foregroundColor(.secondary)
                }
                
                Link("GitHub", destination: URL(string: "https://github.com")!)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("设置")
        .frame(minWidth: 400)
        .onAppear {
            loadStats()
        }
        .confirmationDialog("确定要清除所有缓存吗？", isPresented: $showClearCacheConfirm, titleVisibility: .visible) {
            Button("清除", role: .destructive) {
                Task {
                    await CacheService.shared.clearAll()
                    loadStats()
                }
            }
            Button("取消", role: .cancel) {}
        }
    }
    
    private func loadStats() {
        Task {
            cacheSize = await CacheService.shared.getCacheSize()
            previewStats = await PreviewService.shared.getPerformanceStats()
        }
    }
}

// MARK: - 快捷键设置视图

struct KeyboardShortcutsView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("键盘快捷键")
                .font(.headline)
            
            Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: 8) {
                GridRow {
                    Text("播放/暂停")
                    Text("空格")
                        .foregroundColor(.secondary)
                }
                
                GridRow {
                    Text("上一台")
                    Text("↑")
                        .foregroundColor(.secondary)
                }
                
                GridRow {
                    Text("下一台")
                    Text("↓")
                        .foregroundColor(.secondary)
                }
                
                GridRow {
                    Text("全屏")
                    Text("F")
                        .foregroundColor(.secondary)
                }
                
                GridRow {
                    Text("静音")
                    Text("M")
                        .foregroundColor(.secondary)
                }
                
                GridRow {
                    Text("频道列表")
                    Text("C")
                        .foregroundColor(.secondary)
                }
                
                GridRow {
                    Text("搜索")
                    Text("⌘F")
                        .foregroundColor(.secondary)
                }
                
                GridRow {
                    Text("刷新")
                    Text("⌘R")
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding()
    }
}

#Preview {
    SettingsView()
}
