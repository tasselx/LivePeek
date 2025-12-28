//
//  PlayerViewModel.swift
//  LivePeek
//
//  视图模型：播放器
//

import Foundation
import AVFoundation
import Combine
import AppKit
import SwiftUI

/// 播放器视图模型
@MainActor
final class PlayerViewModel: ObservableObject {
    // MARK: - Published Properties
    
    @Published var isFullscreen = false
    @Published var showControls = true
    @Published var showChannelDrawer = false
    
    // EPG 信息
    @Published var currentProgram: EPGProgram?
    @Published var nextProgram: EPGProgram?
    
    // 错误处理
    @Published var showError = false
    @Published var errorMessage = ""
    
    // MARK: - Services
    
    let playerService = PlayerService.shared
    private let epgService = EPGService.shared
    
    // MARK: - Private Properties
    
    private var cancellables = Set<AnyCancellable>()
    private var controlsHideTimer: Timer?
    private var fullscreenWindow: NSWindow?
    private var fullscreenMonitor: Any?
    
    // MARK: - Init
    
    init() {
        setupObservers()
    }
    
    // MARK: - 播放控制
    
    func play(_ channel: Channel) {
        playerService.play(channel)
        loadEPG(for: channel)
        showControls = true
        scheduleHideControls()
    }
    
    func togglePlayPause() {
        playerService.togglePlayPause()
    }
    
    func stop() {
        playerService.stop()
        currentProgram = nil
        nextProgram = nil
    }
    
    // MARK: - 换台
    
    func previousChannel() {
        playerService.previousChannel()
        if let channel = playerService.currentChannel {
            loadEPG(for: channel)
        }
    }
    
    func nextChannel() {
        playerService.nextChannel()
        if let channel = playerService.currentChannel {
            loadEPG(for: channel)
        }
    }
    
    // MARK: - 全屏
    
    func toggleFullscreen() {
        if isFullscreen {
            exitFullscreen()
        } else {
            enterFullscreen()
        }
    }
    
    private func enterFullscreen() {
        guard let screen = NSScreen.main else { return }
        
        isFullscreen = true
        
        // 创建全屏窗口
        let window = NSWindow(
            contentRect: screen.frame,
            styleMask: [.borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        
        window.level = .screenSaver
        window.isOpaque = true
        window.backgroundColor = .black
        window.hasShadow = false
        window.isReleasedWhenClosed = false
        window.acceptsMouseMovedEvents = true
        
        fullscreenWindow = window
        
        // 创建全屏视频视图
        let fullscreenView = FullscreenPlayerView(
            viewModel: self,
            onExit: { [weak self] in
                DispatchQueue.main.async {
                    self?.exitFullscreen()
                }
            }
        )
        window.contentView = NSHostingView(rootView: fullscreenView)
        
        // 直接全屏显示，不使用动画
        window.setFrame(screen.frame, display: true)
        window.makeKeyAndOrderFront(nil)
        NSCursor.hide()
        
        // 监听 ESC 键退出全屏
        fullscreenMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 { // ESC
                DispatchQueue.main.async {
                    self?.exitFullscreen()
                }
                return nil
            }
            return event
        }
    }
    
    func exitFullscreen() {
        guard isFullscreen else { return }
        
        isFullscreen = false
        
        // 移除键盘监听
        if let monitor = fullscreenMonitor {
            NSEvent.removeMonitor(monitor)
            fullscreenMonitor = nil
        }
        
        NSCursor.unhide()
        
        // 直接关闭窗口
        fullscreenWindow?.orderOut(nil)
        fullscreenWindow = nil
    }
    
    // MARK: - 控制栏
    
    func showControlsTemporarily() {
        showControls = true
        scheduleHideControls()
    }
    
    func toggleControls() {
        showControls.toggle()
        if showControls {
            scheduleHideControls()
        }
    }
    
    private func scheduleHideControls() {
        controlsHideTimer?.invalidate()
        controlsHideTimer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: false) { [weak self] _ in
            Task { @MainActor in
                if self?.playerService.state.isPlaying == true {
                    self?.showControls = false
                }
            }
        }
    }
    
    // MARK: - 频道抽屉
    
    func toggleChannelDrawer() {
        showChannelDrawer.toggle()
    }
    
    // MARK: - EPG
    
    private func loadEPG(for channel: Channel) {
        Task {
            currentProgram = await epgService.getCurrentProgram(for: channel)
            nextProgram = await epgService.getNextProgram(for: channel)
        }
    }
    
    // MARK: - 观察者
    
    private func setupObservers() {
        // 监听播放状态变化
        playerService.$state
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state in
                if case .error(let message) = state {
                    self?.errorMessage = message
                    self?.showError = true
                }
            }
            .store(in: &cancellables)
        
        // 监听频道变化
        playerService.$currentChannel
            .compactMap { $0 }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] channel in
                self?.loadEPG(for: channel)
            }
            .store(in: &cancellables)
    }
    
    // MARK: - 键盘快捷键处理
    
    func handleKeyPress(_ key: KeyEquivalent) {
        switch key {
        case .upArrow:
            previousChannel()
        case .downArrow:
            nextChannel()
        case .space:
            togglePlayPause()
        case .escape:
            if isFullscreen {
                exitFullscreen()
            } else if showChannelDrawer {
                showChannelDrawer = false
            }
        case "f":
            toggleFullscreen()
        case "m":
            playerService.toggleMute()
        case "c":
            toggleChannelDrawer()
        default:
            break
        }
    }
}

// MARK: - 全屏播放视图

struct FullscreenPlayerView: View {
    @ObservedObject var viewModel: PlayerViewModel
    let onExit: () -> Void
    
    var body: some View {
        ZStack {
            Color.black.edgesIgnoringSafeArea(.all)
            
            // 视频
            FullscreenVideoView(player: viewModel.playerService.player)
                .edgesIgnoringSafeArea(.all)
            
            // 控制层
            if viewModel.showControls {
                FullscreenControlsOverlay(viewModel: viewModel, onExit: onExit)
            }
            
            // 加载指示器
            if case .loading = viewModel.playerService.state {
                ProgressView()
                    .scaleEffect(2)
                    .progressViewStyle(.circular)
            }
        }
        .onTapGesture {
            viewModel.toggleControls()
        }
        .onHover { hovering in
            if hovering {
                viewModel.showControlsTemporarily()
            }
        }
    }
}

// MARK: - 全屏视频视图

struct FullscreenVideoView: NSViewRepresentable {
    let player: AVPlayer
    
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        view.wantsLayer = true
        
        let playerLayer = AVPlayerLayer(player: player)
        playerLayer.videoGravity = .resizeAspect
        playerLayer.frame = view.bounds
        playerLayer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        
        view.layer = CALayer()
        view.layer?.backgroundColor = NSColor.black.cgColor
        view.layer?.addSublayer(playerLayer)
        
        return view
    }
    
    func updateNSView(_ nsView: NSView, context: Context) {
        if let playerLayer = nsView.layer?.sublayers?.first as? AVPlayerLayer {
            playerLayer.player = player
        }
    }
}

// MARK: - 全屏控制层

struct FullscreenControlsOverlay: View {
    @ObservedObject var viewModel: PlayerViewModel
    let onExit: () -> Void
    
    var body: some View {
        VStack {
            // 顶部信息
            HStack {
                if let channel = viewModel.playerService.currentChannel {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(channel.name)
                            .font(.title)
                            .fontWeight(.semibold)
                        
                        if let program = viewModel.currentProgram {
                            Text(program.title)
                                .font(.headline)
                                .foregroundColor(.secondary)
                        }
                    }
                }
                Spacer()
            }
            .padding(32)
            .background(
                LinearGradient(
                    colors: [.black.opacity(0.8), .clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            
            Spacer()
            
            // 底部控制
            VStack(spacing: 16) {
                // EPG 进度
                if let program = viewModel.currentProgram {
                    EPGProgressBar(program: program)
                        .padding(.horizontal, 32)
                }
                
                // 控制按钮
                HStack(spacing: 40) {
                    Button { viewModel.previousChannel() } label: {
                        Image(systemName: "backward.fill")
                            .font(.title)
                    }
                    .buttonStyle(.plain)
                    
                    Button { viewModel.togglePlayPause() } label: {
                        Image(systemName: viewModel.playerService.state.isPlaying ? "pause.fill" : "play.fill")
                            .font(.largeTitle)
                    }
                    .buttonStyle(.plain)
                    
                    Button { viewModel.nextChannel() } label: {
                        Image(systemName: "forward.fill")
                            .font(.title)
                    }
                    .buttonStyle(.plain)
                    
                    Spacer()
                    
                    // 音量
                    HStack(spacing: 12) {
                        Button { viewModel.playerService.toggleMute() } label: {
                            Image(systemName: viewModel.playerService.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                                .font(.title2)
                        }
                        .buttonStyle(.plain)
                        
                        Slider(value: Binding(
                            get: { Double(viewModel.playerService.volume) },
                            set: { viewModel.playerService.volume = Float($0) }
                        ), in: 0...1)
                        .frame(width: 120)
                    }
                    
                    // 退出全屏
                    Button {
                        onExit()
                    } label: {
                        Image(systemName: "arrow.down.right.and.arrow.up.left")
                            .font(.title2)
                    }
                    .buttonStyle(.plain)
                }
                .foregroundColor(.white)
                .padding(.horizontal, 32)
            }
            .padding(.vertical, 24)
            .background(
                LinearGradient(
                    colors: [.clear, .black.opacity(0.8)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        }
        .foregroundColor(.white)
    }
}

// MARK: - 键盘快捷键

extension KeyEquivalent {
    static let upArrow = KeyEquivalent(Character(UnicodeScalar(NSUpArrowFunctionKey)!))
    static let downArrow = KeyEquivalent(Character(UnicodeScalar(NSDownArrowFunctionKey)!))
    static let escape = KeyEquivalent(Character(UnicodeScalar(27)))
}
