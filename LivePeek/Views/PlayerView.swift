//
//  PlayerView.swift
//  LivePeek
//
//  视图：播放器
//

import SwiftUI
import AVFoundation

struct PlayerView: View {
    @ObservedObject var viewModel: PlayerViewModel
    @ObservedObject var channelVM: ChannelViewModel
    @ObservedObject var epgVM: EPGViewModel
    
    var body: some View {
        ZStack {
            // 视频播放区域
            VideoPlayerView(player: viewModel.playerService.player)
                .aspectRatio(viewModel.playerService.aspectRatio == .stretch ? nil : 16/9, contentMode: .fit)
                .background(Color.black)
            
            // 控制层
            if viewModel.showControls {
                PlayerControlsOverlay(viewModel: viewModel)
            }
            
            // 频道抽屉
            if viewModel.showChannelDrawer {
                ChannelDrawer(viewModel: viewModel, channelVM: channelVM)
            }
            
            // 加载指示器
            if case .loading = viewModel.playerService.state {
                ProgressView()
                    .scaleEffect(1.5)
                    .progressViewStyle(.circular)
            }
            
            // 错误提示
            if case .error(let message) = viewModel.playerService.state {
                PlayerErrorView(message: message) {
                    if let channel = viewModel.playerService.currentChannel {
                        viewModel.play(channel)
                    }
                }
            }
        }
        .frame(minWidth: 400, minHeight: 300)
        .onTapGesture {
            viewModel.toggleControls()
        }
        .onHover { hovering in
            if hovering {
                viewModel.showControlsTemporarily()
            }
        }
        .focusable()
        .onKeyPress { press in
            handleKeyPress(press)
            return .handled
        }
    }
    
    private func handleKeyPress(_ press: KeyPress) {
        switch press.key {
        case .upArrow:
            viewModel.previousChannel()
        case .downArrow:
            viewModel.nextChannel()
        case .space:
            viewModel.togglePlayPause()
        case .escape:
            if viewModel.isFullscreen {
                viewModel.exitFullscreen()
            } else if viewModel.showChannelDrawer {
                viewModel.showChannelDrawer = false
            }
        case "f":
            viewModel.toggleFullscreen()
        case "m":
            viewModel.playerService.toggleMute()
        case "c":
            viewModel.toggleChannelDrawer()
        default:
            break
        }
    }
}

// MARK: - 视频播放视图

struct VideoPlayerView: NSViewRepresentable {
    let player: AVPlayer
    
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        view.wantsLayer = true
        
        let playerLayer = AVPlayerLayer(player: player)
        playerLayer.videoGravity = .resizeAspect
        playerLayer.frame = view.bounds
        playerLayer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        
        view.layer = CALayer()
        view.layer?.addSublayer(playerLayer)
        
        return view
    }
    
    func updateNSView(_ nsView: NSView, context: Context) {
        if let playerLayer = nsView.layer?.sublayers?.first as? AVPlayerLayer {
            playerLayer.player = player
        }
    }
}

// MARK: - 控制层

struct PlayerControlsOverlay: View {
    @ObservedObject var viewModel: PlayerViewModel
    
    var body: some View {
        VStack {
            // 顶部信息栏
            HStack {
                // 频道信息
                if let channel = viewModel.playerService.currentChannel {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(channel.name)
                            .font(.title2)
                            .fontWeight(.semibold)
                        
                        if let program = viewModel.currentProgram {
                            Text(program.title)
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                        }
                    }
                }
                
                Spacer()
                
                // 延迟显示
                if let latency = viewModel.playerService.latencyMs {
                    LatencyBadge(latencyMs: latency)
                }
            }
            .padding()
            .background(
                LinearGradient(
                    colors: [.black.opacity(0.7), .clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            
            Spacer()
            
            // 底部控制栏
            VStack(spacing: 12) {
                // EPG 进度条
                if let program = viewModel.currentProgram {
                    EPGProgressBar(program: program)
                }
                
                // 控制按钮
                HStack(spacing: 20) {
                    // 上一台
                    Button {
                        viewModel.previousChannel()
                    } label: {
                        Image(systemName: "backward.fill")
                            .font(.title2)
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.upArrow, modifiers: [])
                    
                    // 播放/暂停
                    Button {
                        viewModel.togglePlayPause()
                    } label: {
                        Image(systemName: viewModel.playerService.state.isPlaying ? "pause.fill" : "play.fill")
                            .font(.title)
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.space, modifiers: [])
                    
                    // 下一台
                    Button {
                        viewModel.nextChannel()
                    } label: {
                        Image(systemName: "forward.fill")
                            .font(.title2)
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.downArrow, modifiers: [])
                    
                    Spacer()
                    
                    // 音量
                    HStack(spacing: 8) {
                        Button {
                            viewModel.playerService.toggleMute()
                        } label: {
                            Image(systemName: viewModel.playerService.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        }
                        .buttonStyle(.plain)
                        .keyboardShortcut("m", modifiers: [])
                        
                        Slider(value: Binding(
                            get: { Double(viewModel.playerService.volume) },
                            set: { viewModel.playerService.volume = Float($0) }
                        ), in: 0...1)
                        .frame(width: 80)
                    }
                    
                    // 画面比例
                    Menu {
                        ForEach(VideoAspectRatio.allCases, id: \.self) { ratio in
                            Button(ratio.displayName) {
                                viewModel.playerService.aspectRatio = ratio
                            }
                        }
                    } label: {
                        Image(systemName: "aspectratio")
                    }
                    
                    // 频道列表
                    Button {
                        viewModel.toggleChannelDrawer()
                    } label: {
                        Image(systemName: "list.bullet")
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut("c", modifiers: [])
                    
                    // 全屏
                    Button {
                        viewModel.toggleFullscreen()
                    } label: {
                        Image(systemName: viewModel.isFullscreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut("f", modifiers: [])
                }
                .foregroundColor(.white)
            }
            .padding()
            .background(
                LinearGradient(
                    colors: [.clear, .black.opacity(0.7)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        }
        .foregroundColor(.white)
    }
}

// MARK: - EPG 进度条

struct EPGProgressBar: View {
    let program: EPGProgram
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(program.title)
                    .font(.caption)
                    .lineLimit(1)
                
                Spacer()
                
                Text(program.timeRange)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Rectangle()
                        .fill(Color.white.opacity(0.3))
                    
                    Rectangle()
                        .fill(Color.accentColor)
                        .frame(width: geometry.size.width * program.progress)
                }
            }
            .frame(height: 4)
            .cornerRadius(2)
        }
    }
}

// MARK: - 频道抽屉

struct ChannelDrawer: View {
    @ObservedObject var viewModel: PlayerViewModel
    @ObservedObject var channelVM: ChannelViewModel
    
    var body: some View {
        HStack {
            Spacer()
            
            VStack(spacing: 0) {
                // 标题
                HStack {
                    Text("频道列表")
                        .font(.headline)
                    
                    Spacer()
                    
                    Button {
                        viewModel.showChannelDrawer = false
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .buttonStyle(.plain)
                }
                .padding()
                
                Divider()
                
                // 频道列表
                ScrollViewReader { proxy in
                    List(viewModel.playerService.channelList, id: \.id) { channel in
                        HStack {
                            Text(channel.name)
                                .lineLimit(1)
                            
                            Spacer()
                            
                            if channel.id == viewModel.playerService.currentChannel?.id {
                                Image(systemName: "play.fill")
                                    .foregroundColor(.accentColor)
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            viewModel.play(channel)
                        }
                        .id(channel.id)
                    }
                    .onAppear {
                        if let currentId = viewModel.playerService.currentChannel?.id {
                            proxy.scrollTo(currentId, anchor: .center)
                        }
                    }
                }
            }
            .frame(width: 250)
            .background(Color(NSColor.windowBackgroundColor).opacity(0.95))
        }
        .transition(.move(edge: .trailing))
    }
}

// MARK: - 错误视图

struct PlayerErrorView: View {
    let message: String
    let onRetry: () -> Void
    
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 50))
                .foregroundColor(.yellow)
            
            Text("播放失败")
                .font(.title2)
                .fontWeight(.semibold)
            
            Text(message)
                .font(.body)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
            
            Button("重试") {
                onRetry()
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(32)
        .background(Color(NSColor.windowBackgroundColor).opacity(0.9))
        .cornerRadius(16)
    }
}

#Preview {
    PlayerView(viewModel: PlayerViewModel(), channelVM: ChannelViewModel(), epgVM: EPGViewModel())
}
