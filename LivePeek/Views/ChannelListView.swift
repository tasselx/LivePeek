//
//  ChannelListView.swift
//  LivePeek
//
//  视图：频道列表
//

import SwiftUI

struct ChannelListView: View {
    @ObservedObject var viewModel: ChannelViewModel
    @ObservedObject var playerVM: PlayerViewModel
    
    var body: some View {
        VStack(spacing: 0) {
            // 工具栏
            HStack {
                // 搜索框
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.secondary)
                    TextField("搜索频道...", text: $viewModel.searchText)
                        .textFieldStyle(.plain)
                    if !viewModel.searchText.isEmpty {
                        Button {
                            viewModel.searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(8)
                .background(Color(NSColor.controlBackgroundColor))
                .cornerRadius(8)
                
                Spacer()
                
                // 显示模式切换
                Picker("", selection: $viewModel.displayMode) {
                    ForEach(ChannelViewModel.DisplayMode.allCases, id: \.self) { mode in
                        Image(systemName: mode == .list ? "list.bullet" : "square.grid.2x2")
                            .tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 80)
            }
            .padding()
            
            Divider()
            
            // 频道列表
            if viewModel.filteredChannels.isEmpty {
                ContentUnavailableView(
                    viewModel.searchText.isEmpty ? "暂无频道" : "未找到匹配的频道",
                    systemImage: viewModel.searchText.isEmpty ? "tv" : "magnifyingglass",
                    description: Text(viewModel.searchText.isEmpty ? "请先添加配置源" : "尝试其他搜索词")
                )
            } else {
                switch viewModel.displayMode {
                case .list:
                    ChannelListContent(viewModel: viewModel, playerVM: playerVM)
                case .grid:
                    ChannelGridContent(viewModel: viewModel, playerVM: playerVM)
                }
            }
        }
        .navigationTitle(viewModel.selectedGroup?.name ?? "频道")
        .frame(minWidth: 300)
    }
}

// MARK: - 列表模式

struct ChannelListContent: View {
    @ObservedObject var viewModel: ChannelViewModel
    @ObservedObject var playerVM: PlayerViewModel
    
    var body: some View {
        List(viewModel.filteredChannels, id: \.id, selection: $viewModel.selectedChannel) { channel in
            ChannelRowView(
                channel: channel,
                onPlay: {
                    viewModel.selectedChannel = channel
                    playerVM.playerService.channelList = viewModel.filteredChannels
                    playerVM.play(channel)
                },
                onToggleFavorite: { viewModel.toggleFavorite(channel) }
            )
        }
    }
}

// MARK: - 卡片模式

struct ChannelGridContent: View {
    @ObservedObject var viewModel: ChannelViewModel
    @ObservedObject var playerVM: PlayerViewModel
    
    let columns = [
        GridItem(.adaptive(minimum: 200, maximum: 300), spacing: 16)
    ]
    
    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 16) {
                ForEach(viewModel.filteredChannels, id: \.id) { channel in
                    ChannelCardView(
                        channel: channel,
                        isSelected: viewModel.selectedChannel?.id == channel.id,
                        onPlay: {
                            viewModel.selectedChannel = channel
                            playerVM.playerService.channelList = viewModel.filteredChannels
                            playerVM.play(channel)
                        },
                        onToggleFavorite: { viewModel.toggleFavorite(channel) }
                    )
                }
            }
            .padding()
        }
    }
}

// MARK: - 频道行视图

struct ChannelRowView: View {
    let channel: Channel
    let onPlay: () -> Void
    let onToggleFavorite: () -> Void
    
    @State private var isHovering = false
    
    var body: some View {
        HStack(spacing: 12) {
            // Logo
            ChannelLogoView(url: channel.logoURL, size: 40)
            
            // 信息
            VStack(alignment: .leading, spacing: 2) {
                Text(channel.name)
                    .font(.headline)
                    .lineLimit(1)
                
                HStack(spacing: 8) {
                    Text(channel.groupTitle)
                        .font(.caption)
                        .foregroundColor(.secondary)
                    
                    if let latency = channel.lastLatencyMs {
                        LatencyBadge(latencyMs: latency)
                    }
                }
            }
            
            Spacer()
            
            // 操作按钮
            HStack(spacing: 8) {
                if isHovering {
                    Button {
                        onToggleFavorite()
                    } label: {
                        Image(systemName: channel.isFavorite ? "star.fill" : "star")
                            .foregroundColor(channel.isFavorite ? .yellow : .secondary)
                    }
                    .buttonStyle(.plain)
                    
                    Button {
                        onPlay()
                    } label: {
                        Image(systemName: "play.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                } else if channel.isFavorite {
                    Image(systemName: "star.fill")
                        .foregroundColor(.yellow)
                        .font(.caption)
                }
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovering = hovering
        }
        .onTapGesture(count: 2) {
            onPlay()
        }
    }
}

// MARK: - 频道卡片视图（带预览）

struct ChannelCardView: View {
    let channel: Channel
    let isSelected: Bool
    let onPlay: () -> Void
    let onToggleFavorite: () -> Void
    
    @StateObject private var previewVM: ChannelPreviewViewModel
    @State private var isHovering = false
    
    init(channel: Channel, isSelected: Bool, onPlay: @escaping () -> Void, onToggleFavorite: @escaping () -> Void) {
        self.channel = channel
        self.isSelected = isSelected
        self.onPlay = onPlay
        self.onToggleFavorite = onToggleFavorite
        self._previewVM = StateObject(wrappedValue: ChannelPreviewViewModel(channel: channel))
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 预览区域
            ZStack {
                // 背景
                Rectangle()
                    .fill(Color(NSColor.controlBackgroundColor))
                
                // 预览内容
                if let player = previewVM.player {
                    VideoPreviewView(player: player)
                } else if let thumbnail = previewVM.thumbnail {
                    Image(nsImage: thumbnail)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } else {
                    // 占位图
                    VStack {
                        if previewVM.isLoading {
                            ProgressView()
                        } else {
                            Image(systemName: "tv")
                                .font(.largeTitle)
                                .foregroundColor(.secondary)
                        }
                    }
                }
                
                // 播放按钮覆盖
                if isHovering {
                    Color.black.opacity(0.3)
                    
                    Button {
                        onPlay()
                    } label: {
                        Image(systemName: "play.circle.fill")
                            .font(.system(size: 50))
                            .foregroundColor(.white)
                    }
                    .buttonStyle(.plain)
                }
            }
            .aspectRatio(16/9, contentMode: .fit)
            .clipped()
            
            // 信息区域
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(channel.name)
                        .font(.headline)
                        .lineLimit(1)
                    
                    Spacer()
                    
                    Button {
                        onToggleFavorite()
                    } label: {
                        Image(systemName: channel.isFavorite ? "star.fill" : "star")
                            .foregroundColor(channel.isFavorite ? .yellow : .secondary)
                    }
                    .buttonStyle(.plain)
                }
                
                HStack {
                    Text(channel.groupTitle)
                        .font(.caption)
                        .foregroundColor(.secondary)
                    
                    Spacer()
                    
                    if let latency = channel.lastLatencyMs {
                        LatencyBadge(latencyMs: latency)
                    }
                }
            }
            .padding(8)
        }
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 2)
        )
        .shadow(color: .black.opacity(0.1), radius: 2, x: 0, y: 1)
        .onHover { hovering in
            isHovering = hovering
        }
        .onAppear {
            previewVM.onAppear()
        }
        .onDisappear {
            previewVM.onDisappear()
        }
        .onTapGesture(count: 2) {
            onPlay()
        }
    }
}

// MARK: - 频道 Logo 视图

struct ChannelLogoView: View {
    let url: String?
    let size: CGFloat
    
    @State private var image: NSImage?
    
    var body: some View {
        Group {
            if let image = image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            } else {
                Image(systemName: "tv")
                    .font(.title2)
                    .foregroundColor(.secondary)
            }
        }
        .frame(width: size, height: size)
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(8)
        .task {
            if let urlString = url {
                image = await CacheService.shared.getImage(for: urlString)
            }
        }
    }
}

// MARK: - 延迟徽章

struct LatencyBadge: View {
    let latencyMs: Int
    
    var color: Color {
        if latencyMs < 1000 {
            return .green
        } else if latencyMs < 3000 {
            return .yellow
        } else {
            return .red
        }
    }
    
    var body: some View {
        Text("\(latencyMs)ms")
            .font(.caption2)
            .padding(.horizontal, 4)
            .padding(.vertical, 2)
            .background(color.opacity(0.2))
            .foregroundColor(color)
            .cornerRadius(4)
    }
}

// MARK: - 视频预览视图

struct VideoPreviewView: NSViewRepresentable {
    let player: AVPlayer
    
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        let playerLayer = AVPlayerLayer(player: player)
        playerLayer.videoGravity = .resizeAspectFill
        playerLayer.frame = view.bounds
        playerLayer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        view.layer = CALayer()
        view.layer?.addSublayer(playerLayer)
        view.wantsLayer = true
        return view
    }
    
    func updateNSView(_ nsView: NSView, context: Context) {
        if let playerLayer = nsView.layer?.sublayers?.first as? AVPlayerLayer {
            playerLayer.player = player
        }
    }
}

import AVFoundation

#Preview {
    ChannelListView(viewModel: ChannelViewModel(), playerVM: PlayerViewModel())
}
