//
//  MainView.swift
//  LivePeek
//
//  主视图：侧边栏导航
//

import SwiftUI
import SwiftData

/// 导航项
enum NavigationItem: String, CaseIterable, Identifiable {
    case channels = "频道"
    case favorites = "收藏"
    case configs = "配置"
    case settings = "设置"
    
    var id: String { rawValue }
    
    var icon: String {
        switch self {
        case .channels: return "tv"
        case .favorites: return "star.fill"
        case .configs: return "gearshape.2"
        case .settings: return "gear"
        }
    }
}

/// 主视图
struct MainView: View {
    @Environment(\.modelContext) private var modelContext
    
    @StateObject private var channelVM = ChannelViewModel()
    @StateObject private var configVM = ConfigViewModel()
    @StateObject private var playerVM = PlayerViewModel()
    @StateObject private var epgVM = EPGViewModel()
    
    @State private var selectedNavItem: NavigationItem = .channels
    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    
    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            // 侧边栏
            List(selection: $selectedNavItem) {
                Section("导航") {
                    ForEach(NavigationItem.allCases) { item in
                        NavigationLink(value: item) {
                            Label(item.rawValue, systemImage: item.icon)
                        }
                    }
                }
                
                // 频道分组
                if selectedNavItem == .channels {
                    Section("分组") {
                        ForEach(channelVM.groups) { group in
                            Button {
                                channelVM.selectGroup(group)
                            } label: {
                                Label {
                                    HStack {
                                        Text(group.name)
                                        Spacer()
                                        Text("\(group.channels.count)")
                                            .foregroundColor(.secondary)
                                            .font(.caption)
                                    }
                                } icon: {
                                    Image(systemName: group.icon)
                                }
                            }
                            .buttonStyle(.plain)
                            .padding(.vertical, 2)
                            .background(
                                channelVM.selectedGroup?.id == group.id ?
                                Color.accentColor.opacity(0.2) : Color.clear
                            )
                            .cornerRadius(4)
                        }
                    }
                }
            }
            .listStyle(.sidebar)
            .frame(minWidth: 180)
            .toolbar {
                ToolbarItem {
                    Button {
                        Task {
                            await configVM.refreshAllConfigs()
                            channelVM.loadChannels()
                        }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .help("刷新所有配置")
                }
            }
        } content: {
            // 内容区域
            switch selectedNavItem {
            case .channels:
                ChannelListView(viewModel: channelVM, playerVM: playerVM)
            case .favorites:
                FavoritesView(viewModel: channelVM, playerVM: playerVM)
            case .configs:
                ConfigListView(viewModel: configVM)
            case .settings:
                SettingsView()
            }
        } detail: {
            // 详情/播放区域
            if playerVM.playerService.currentChannel != nil {
                PlayerView(viewModel: playerVM, channelVM: channelVM, epgVM: epgVM)
            } else {
                ContentUnavailableView(
                    "选择频道开始播放",
                    systemImage: "tv",
                    description: Text("从左侧列表选择一个频道")
                )
            }
        }
        .onAppear {
            channelVM.setModelContext(modelContext)
            configVM.setModelContext(modelContext)
        }
        .onChange(of: configVM.configs) { _, _ in
            channelVM.loadChannels()
        }
    }
}

// MARK: - 收藏视图

struct FavoritesView: View {
    @ObservedObject var viewModel: ChannelViewModel
    @ObservedObject var playerVM: PlayerViewModel
    
    var favoriteChannels: [Channel] {
        viewModel.channels.filter { $0.isFavorite }
    }
    
    var body: some View {
        Group {
            if favoriteChannels.isEmpty {
                ContentUnavailableView(
                    "暂无收藏",
                    systemImage: "star",
                    description: Text("点击频道旁的星标添加收藏")
                )
            } else {
                List(favoriteChannels, id: \.id) { channel in
                    ChannelRowView(
                        channel: channel,
                        onPlay: {
                            viewModel.selectedChannel = channel
                            playerVM.playerService.channelList = favoriteChannels
                            playerVM.play(channel)
                        },
                        onToggleFavorite: { viewModel.toggleFavorite(channel) }
                    )
                }
            }
        }
        .navigationTitle("收藏")
        .frame(minWidth: 300)
    }
}

#Preview {
    MainView()
        .modelContainer(for: [AppConfig.self, Channel.self, EPGProgram.self, PlaybackHistory.self])
}
