//
//  AddChannelView.swift
//  LivePeek
//
//  视图：添加单个频道（用于空白配置）
//

import SwiftUI

struct AddChannelView: View {
    @Environment(\.dismiss) private var dismiss
    
    let config: AppConfig
    let onAdd: (String, String, String, String?) -> Void
    
    @State private var name = ""
    @State private var streamURL = ""
    @State private var groupTitle = "未分组"
    @State private var logoURL = ""
    @State private var showError = false
    @State private var errorMessage = ""
    
    var body: some View {
        VStack(spacing: 0) {
            // 标题
            HStack {
                Text("添加频道")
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
                Section("基本信息") {
                    TextField("频道名称", text: $name)
                        .textFieldStyle(.roundedBorder)
                    
                    TextField("播放地址 (URL)", text: $streamURL)
                        .textFieldStyle(.roundedBorder)
                    
                    if !streamURL.isEmpty && !isValidURL(streamURL) {
                        Text("请输入有效的播放地址")
                            .font(.caption)
                            .foregroundColor(.red)
                    }
                }
                
                Section("可选信息") {
                    TextField("分组", text: $groupTitle)
                        .textFieldStyle(.roundedBorder)
                    
                    TextField("Logo URL（可选）", text: $logoURL)
                        .textFieldStyle(.roundedBorder)
                }
                
                Section {
                    Text("支持的协议：HTTP, HTTPS, RTMP, RTSP")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .formStyle(.grouped)
            .padding()
            
            Divider()
            
            // 按钮
            HStack {
                Button("取消") {
                    dismiss()
                }
                .keyboardShortcut(.escape)
                
                Spacer()
                
                Button("添加") {
                    addChannel()
                }
                .buttonStyle(.borderedProminent)
                .disabled(!isFormValid)
                .keyboardShortcut(.return)
            }
            .padding()
        }
        .frame(width: 400, height: 380)
        .alert("错误", isPresented: $showError) {
            Button("确定", role: .cancel) {}
        } message: {
            Text(errorMessage)
        }
    }
    
    private var isFormValid: Bool {
        !name.isEmpty && !streamURL.isEmpty && isValidURL(streamURL)
    }
    
    private func isValidURL(_ urlString: String) -> Bool {
        guard let url = URL(string: urlString) else { return false }
        let validSchemes = ["http", "https", "rtmp", "rtsp", "mms", "udp", "rtp"]
        return url.scheme.map { validSchemes.contains($0.lowercased()) } ?? false
    }
    
    private func addChannel() {
        guard isFormValid else { return }
        
        let group = groupTitle.isEmpty ? "未分组" : groupTitle
        let logo = logoURL.isEmpty ? nil : logoURL
        
        onAdd(name, streamURL, group, logo)
        dismiss()
    }
}

// MARK: - 批量添加视图（预留）

struct BatchAddChannelsView: View {
    @Environment(\.dismiss) private var dismiss
    
    let config: AppConfig
    let onAdd: ([ParsedChannel]) -> Void
    
    @State private var content = ""
    @State private var parseResult: ParseResult?
    @State private var isLoading = false
    
    var body: some View {
        VStack(spacing: 0) {
            // 标题
            HStack {
                Text("批量添加频道")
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
            
            // 输入区域
            VStack(alignment: .leading, spacing: 8) {
                Text("粘贴频道列表（支持 M3U 或 TXT 格式）")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                
                TextEditor(text: $content)
                    .font(.system(.body, design: .monospaced))
                    .frame(minHeight: 200)
                    .border(Color.secondary.opacity(0.3))
                
                // 格式说明
                DisclosureGroup("格式说明") {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("M3U 格式：")
                            .font(.caption)
                            .fontWeight(.semibold)
                        Text("#EXTINF:-1,频道名\nhttp://example.com/stream.m3u8")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        
                        Text("TXT 格式：")
                            .font(.caption)
                            .fontWeight(.semibold)
                            .padding(.top, 4)
                        Text("频道名,http://example.com/stream.m3u8")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .padding(.vertical, 4)
                }
                .font(.caption)
                
                // 解析结果
                if let result = parseResult {
                    HStack {
                        if result.isSuccess {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(.green)
                            Text("解析成功：\(result.channels.count) 个频道")
                        } else {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(.yellow)
                            Text("解析完成，\(result.errors.count) 个错误")
                        }
                    }
                    .font(.caption)
                }
            }
            .padding()
            
            Divider()
            
            // 按钮
            HStack {
                Button("取消") {
                    dismiss()
                }
                .keyboardShortcut(.escape)
                
                Spacer()
                
                Button("解析") {
                    parseContent()
                }
                .disabled(content.isEmpty)
                
                Button("添加") {
                    if let result = parseResult, result.isSuccess {
                        onAdd(result.channels)
                        dismiss()
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(parseResult?.isSuccess != true)
                .keyboardShortcut(.return)
            }
            .padding()
        }
        .frame(width: 500, height: 500)
    }
    
    private func parseContent() {
        Task {
            isLoading = true
            parseResult = await PlaylistParserService.shared.parse(content: content)
            isLoading = false
        }
    }
}

#Preview {
    AddChannelView(config: AppConfig(name: "Test", type: .blank)) { _, _, _, _ in }
}
