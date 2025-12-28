//
//  EPGView.swift
//  LivePeek
//
//  视图：EPG 节目单
//

import SwiftUI

struct EPGView: View {
    @ObservedObject var viewModel: EPGViewModel
    let channel: Channel?
    
    var body: some View {
        VStack(spacing: 0) {
            // 日期选择器
            HStack {
                Button {
                    Task { await viewModel.goToPreviousDay() }
                } label: {
                    Image(systemName: "chevron.left")
                }
                .buttonStyle(.plain)
                
                Spacer()
                
                Button {
                    Task { await viewModel.goToToday() }
                } label: {
                    Text(viewModel.selectedDate.formatted(.dateTime.month().day().weekday()))
                        .font(.headline)
                }
                .buttonStyle(.plain)
                
                Spacer()
                
                Button {
                    Task { await viewModel.goToNextDay() }
                } label: {
                    Image(systemName: "chevron.right")
                }
                .buttonStyle(.plain)
            }
            .padding()
            
            Divider()
            
            // 节目列表
            if viewModel.isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if viewModel.programs.isEmpty {
                ContentUnavailableView(
                    "暂无节目信息",
                    systemImage: "calendar",
                    description: Text("该频道没有 EPG 数据")
                )
            } else {
                ScrollViewReader { proxy in
                    List(viewModel.programs, id: \.id) { program in
                        EPGProgramRow(program: program)
                            .id(program.id)
                    }
                    .onAppear {
                        // 滚动到当前节目
                        if let currentProgram = viewModel.programs.first(where: { $0.isNowPlaying }) {
                            proxy.scrollTo(currentProgram.id, anchor: .center)
                        }
                    }
                }
            }
        }
        .frame(minWidth: 300)
        .onChange(of: channel) { _, newChannel in
            if let channel = newChannel {
                Task {
                    await viewModel.loadPrograms(for: channel)
                }
            }
        }
    }
}

// MARK: - 节目行视图

struct EPGProgramRow: View {
    let program: EPGProgram
    
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            // 时间
            VStack(alignment: .trailing, spacing: 2) {
                Text(program.startDate.formatted(.dateTime.hour().minute()))
                    .font(.subheadline)
                    .fontWeight(program.isNowPlaying ? .semibold : .regular)
                
                Text(program.endDate.formatted(.dateTime.hour().minute()))
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .frame(width: 50)
            
            // 进度指示器
            if program.isNowPlaying {
                Circle()
                    .fill(Color.green)
                    .frame(width: 8, height: 8)
                    .padding(.top, 6)
            } else {
                Circle()
                    .stroke(Color.secondary.opacity(0.3), lineWidth: 1)
                    .frame(width: 8, height: 8)
                    .padding(.top, 6)
            }
            
            // 节目信息
            VStack(alignment: .leading, spacing: 4) {
                Text(program.title)
                    .font(.body)
                    .fontWeight(program.isNowPlaying ? .semibold : .regular)
                    .foregroundColor(program.isNowPlaying ? .primary : .secondary)
                
                if let desc = program.desc, !desc.isEmpty {
                    Text(desc)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                }
                
                HStack(spacing: 8) {
                    if let category = program.category {
                        Text(category)
                            .font(.caption2)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.accentColor.opacity(0.1))
                            .cornerRadius(4)
                    }
                    
                    Text("\(program.durationMinutes) 分钟")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
            
            Spacer()
            
            // 进度（正在播出）
            if program.isNowPlaying {
                VStack(alignment: .trailing, spacing: 4) {
                    Text("正在播出")
                        .font(.caption)
                        .foregroundColor(.green)
                    
                    Text("\(Int(program.progress * 100))%")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
        .background(program.isNowPlaying ? Color.accentColor.opacity(0.05) : Color.clear)
    }
}

// MARK: - 迷你 EPG 视图（用于频道列表）

struct MiniEPGView: View {
    let currentProgram: EPGProgram?
    let nextProgram: EPGProgram?
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let current = currentProgram {
                HStack(spacing: 4) {
                    Circle()
                        .fill(Color.green)
                        .frame(width: 6, height: 6)
                    
                    Text(current.title)
                        .font(.caption)
                        .lineLimit(1)
                    
                    Spacer()
                    
                    Text(current.timeRange)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                
                // 进度条
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Rectangle()
                            .fill(Color.secondary.opacity(0.2))
                        
                        Rectangle()
                            .fill(Color.green)
                            .frame(width: geometry.size.width * current.progress)
                    }
                }
                .frame(height: 2)
                .cornerRadius(1)
            }
            
            if let next = nextProgram {
                HStack(spacing: 4) {
                    Text("接下来")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    
                    Text(next.title)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
        }
    }
}

#Preview {
    EPGView(viewModel: EPGViewModel(), channel: nil)
}
