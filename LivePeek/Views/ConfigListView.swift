//
//  ConfigListView.swift
//  LivePeek
//
//  视图：配置中心
//

import SwiftUI
import UniformTypeIdentifiers

struct ConfigListView: View {
    @ObservedObject var viewModel: ConfigViewModel
    
    var body: some View {
        VStack(spacing: 0) {
            // 工具栏
            HStack {
                Text("配置中心")
                    .font(.title2)
                    .fontWeight(.semibold)
                
                Spacer()
                
                Button {
                    viewModel.showAddSheet = true
                } label: {
                    Label("添加配置", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
            }
            .padding()
            
            Divider()
            
            // 配置列表
            if viewModel.configs.isEmpty {
                ContentUnavailableView(
                    "暂无配置",
                    systemImage: "gearshape.2",
                    description: Text("点击上方按钮添加订阅源或本地文件")
                )
            } else {
                List(viewModel.configs, id: \.id, selection: $viewModel.selectedConfig) { config in
                    ConfigRowView(
                        config: config,
                        onToggle: { viewModel.toggleConfig(config) },
                        onRefresh: { Task { await viewModel.refreshConfig(config) } },
                        onDelete: { viewModel.deleteConfig(config) }
                    )
                }
            }
        }
        .navigationTitle("配置")
        .frame(minWidth: 400)
        .sheet(isPresented: $viewModel.showAddSheet) {
            AddConfigSheet(viewModel: viewModel)
        }
        .alert("错误", isPresented: $viewModel.showError) {
            Button("确定", role: .cancel) {}
        } message: {
            Text(viewModel.error?.localizedDescription ?? "未知错误")
        }
    }
}

// MARK: - 配置行视图

struct ConfigRowView: View {
    let config: AppConfig
    let onToggle: () -> Void
    let onRefresh: () -> Void
    let onDelete: () -> Void
    
    @State private var isHovering = false
    @State private var showDeleteConfirm = false
    
    var body: some View {
        HStack(spacing: 12) {
            // 类型图标
            Image(systemName: config.type.icon)
                .font(.title2)
                .foregroundColor(config.isEnabled ? .accentColor : .secondary)
                .frame(width: 32)
            
            // 信息
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(config.name)
                        .font(.headline)
                        .foregroundColor(config.isEnabled ? .primary : .secondary)
                    
                    if !config.isEnabled {
                        Text("已禁用")
                            .font(.caption)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.secondary.opacity(0.2))
                            .cornerRadius(4)
                    }
                }
                
                HStack(spacing: 8) {
                    Text(config.type.displayName)
                        .font(.caption)
                        .foregroundColor(.secondary)
                    
                    Text("·")
                        .foregroundColor(.secondary)
                    
                    Text("\(config.channelCount) 个频道")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    
                    if let lastRefresh = config.lastRefreshDate {
                        Text("·")
                            .foregroundColor(.secondary)
                        
                        Text("更新于 \(lastRefresh.formatted(.relative(presentation: .named)))")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }
            
            Spacer()
            
            // 操作按钮
            if isHovering {
                HStack(spacing: 8) {
                    // 启用/禁用
                    Button {
                        onToggle()
                    } label: {
                        Image(systemName: config.isEnabled ? "eye.slash" : "eye")
                    }
                    .buttonStyle(.plain)
                    .help(config.isEnabled ? "禁用" : "启用")
                    
                    // 刷新（仅订阅和本地）
                    if config.type != .blank {
                        Button {
                            onRefresh()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .buttonStyle(.plain)
                        .help("刷新")
                    }
                    
                    // 删除
                    Button {
                        showDeleteConfirm = true
                    } label: {
                        Image(systemName: "trash")
                            .foregroundColor(.red)
                    }
                    .buttonStyle(.plain)
                    .help("删除")
                }
            }
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovering = hovering
        }
        .confirmationDialog("确定要删除配置 \"\(config.name)\" 吗？", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("删除", role: .destructive) {
                onDelete()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("此操作将删除配置及其所有频道，无法撤销。")
        }
    }
}

// MARK: - 添加配置表单

struct AddConfigSheet: View {
    @ObservedObject var viewModel: ConfigViewModel
    @Environment(\.dismiss) private var dismiss
    
    @State private var showFileImporter = false
    
    var body: some View {
        VStack(spacing: 0) {
            // 标题
            HStack {
                Text("添加配置")
                    .font(.title2)
                    .fontWeight(.semibold)
                
                Spacer()
                
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding()
            
            Divider()
            
            // 表单
            Form {
                // 配置类型
                Section("配置类型") {
                    Picker("类型", selection: $viewModel.newConfigType) {
                        ForEach(ConfigType.allCases, id: \.self) { type in
                            Label(type.displayName, systemImage: type.icon)
                                .tag(type)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                
                // 基本信息
                Section("基本信息") {
                    TextField("配置名称", text: $viewModel.newConfigName)
                        .textFieldStyle(.roundedBorder)
                    
                    switch viewModel.newConfigType {
                    case .subscription:
                        TextField("订阅 URL", text: $viewModel.newConfigURL)
                            .textFieldStyle(.roundedBorder)
                        
                        if !viewModel.newConfigURL.isEmpty && !viewModel.isValidURL(viewModel.newConfigURL) {
                            Text("请输入有效的 HTTP/HTTPS URL")
                                .font(.caption)
                                .foregroundColor(.red)
                        }
                        
                    case .local:
                        HStack {
                            Text(viewModel.newConfigURL.isEmpty ? "选择文件..." : viewModel.newConfigURL)
                                .foregroundColor(viewModel.newConfigURL.isEmpty ? .secondary : .primary)
                            
                            Spacer()
                            
                            Button("浏览") {
                                showFileImporter = true
                            }
                        }
                        
                    case .blank:
                        Text("空白配置允许您手动添加单个频道")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                
                // EPG 设置（可选）
                Section("EPG 设置（可选）") {
                    TextField("EPG URL (XMLTV)", text: $viewModel.newConfigEPG)
                        .textFieldStyle(.roundedBorder)
                }
                
                // 刷新设置（仅订阅）
                if viewModel.newConfigType == .subscription {
                    Section("刷新设置") {
                        Picker("自动刷新间隔", selection: $viewModel.newConfigRefreshInterval) {
                            Text("手动刷新").tag(0)
                            Text("每 6 小时").tag(6)
                            Text("每 12 小时").tag(12)
                            Text("每 24 小时").tag(24)
                            Text("每 48 小时").tag(48)
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .padding()
            
            Divider()
            
            // 按钮
            HStack {
                Button("取消") {
                    viewModel.resetNewConfigForm()
                    dismiss()
                }
                .keyboardShortcut(.escape)
                
                Spacer()
                
                Button("添加") {
                    Task {
                        await viewModel.createConfig()
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(!isFormValid)
                .keyboardShortcut(.return)
            }
            .padding()
        }
        .frame(width: 500, height: 450)
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [
                UTType(filenameExtension: "m3u")!,
                UTType(filenameExtension: "m3u8")!,
                UTType.plainText
            ],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first {
                    Task {
                        await viewModel.createLocalConfig(from: url)
                    }
                }
            case .failure(let error):
                viewModel.error = error
                viewModel.showError = true
            }
        }
        .overlay {
            if viewModel.isLoading {
                Color.black.opacity(0.3)
                ProgressView("正在处理...")
                    .padding()
                    .background(Color(NSColor.windowBackgroundColor))
                    .cornerRadius(8)
            }
        }
    }
    
    private var isFormValid: Bool {
        switch viewModel.newConfigType {
        case .subscription:
            return !viewModel.newConfigURL.isEmpty && viewModel.isValidURL(viewModel.newConfigURL)
        case .local:
            return !viewModel.newConfigURL.isEmpty
        case .blank:
            return true
        }
    }
}

#Preview {
    ConfigListView(viewModel: ConfigViewModel())
}
