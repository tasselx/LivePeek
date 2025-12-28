# LivePeek

> ⚠️ **开发中** - 本项目仍在积极开发中，功能可能不完整或存在 bug。

macOS 原生 IPTV 播放器，强调"实时预览"体验。

## 功能特性

### 配置中心
- **订阅源**：支持在线 M3U/M3U8 订阅 URL，自动/手动刷新
- **本地文件**：导入本地 M3U/TXT 文件（支持 iCloud）
- **自定义**：空白配置，手动添加单个频道

### 频道管理
- 分组显示（按 group-title）
- 收藏功能
- 最近播放记录
- 搜索（频道名/分组名）
- 延迟统计（TTFP）

### 实时预览
- 频道卡片内显示实时预览
- 并发控制（最多 4 路同时预览）
- 可视区域自动启动/停止
- 缩略图缓存

### 播放器
- 全屏/窗口模式
- 快速换台（↑↓ 键）
- 音量控制、静音
- 画面比例（适应/填充/拉伸）
- 错误处理与重试

### EPG 节目单
- 支持 XMLTV 格式
- 当前/下一个节目显示
- 节目进度条
- 自动匹配（tvg-id → tvg-name → 频道名）

## 技术栈

- **平台**：macOS 12+
- **UI**：SwiftUI
- **播放**：AVFoundation (AVPlayer)
- **数据**：SwiftData
- **网络**：URLSession + async/await
- **并发**：Swift Concurrency

## 项目结构

```
LivePeek/
├── Models/
│   ├── AppConfig.swift      # 配置模型
│   ├── Channel.swift        # 频道模型
│   ├── EPGProgram.swift     # EPG 节目模型
│   └── PlaybackHistory.swift # 播放历史
├── Services/
│   ├── PlaylistParserService.swift  # M3U/TXT 解析
│   ├── ConfigService.swift          # 配置管理
│   ├── PlayerService.swift          # 播放器服务
│   ├── EPGService.swift             # EPG 服务
│   ├── PreviewService.swift         # 预览服务
│   ├── CacheService.swift           # 缓存服务
│   └── SyncService.swift            # 云同步（预留）
├── ViewModels/
│   ├── ChannelViewModel.swift
│   ├── ConfigViewModel.swift
│   ├── PlayerViewModel.swift
│   └── EPGViewModel.swift
├── Views/
│   ├── MainView.swift
│   ├── ChannelListView.swift
│   ├── PlayerView.swift
│   ├── ConfigListView.swift
│   ├── EPGView.swift
│   ├── SettingsView.swift
│   └── AddChannelView.swift
└── LivePeekApp.swift
```

## 键盘快捷键

| 功能 | 快捷键 |
|------|--------|
| 播放/暂停 | 空格 |
| 上一台 | ↑ |
| 下一台 | ↓ |
| 全屏 | F |
| 静音 | M |
| 频道列表 | C |
| 搜索 | ⌘F |
| 刷新 | ⌘R |

## 示例文件

`SamplePlaylists/` 目录包含测试用的示例文件：
- `sample.m3u` - M3U 格式示例
- `sample.txt` - TXT 格式示例
- `sample_epg.xml` - XMLTV EPG 示例

**注意**：示例文件中的 URL 为占位符，不是真实的流媒体地址。

## 合规声明

本应用：
- 不提供、推荐、内置任何频道源或内容链接
- 仅提供播放器与本地管理能力
- 用户需自行提供合法的播放列表

## 开发里程碑

- [x] Milestone 1：配置中心 + M3U 解析 + 频道列表 + 播放
- [x] Milestone 2：收藏 + 搜索 + 最近播放 + 延迟统计
- [x] Milestone 3：实时预览（可视区域启动 + 并发限制）
- [x] Milestone 4：EPG XMLTV（当前/下一个节目）
- [ ] Milestone 5：云同步 + 回看/catch-up

## 构建

1. 使用 Xcode 16+ 打开 `LivePeek.xcodeproj`
2. 选择目标设备（macOS）
3. Build & Run (⌘R)

## License

MIT
