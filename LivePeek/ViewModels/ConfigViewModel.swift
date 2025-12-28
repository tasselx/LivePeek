//
//  ConfigViewModel.swift
//  LivePeek
//
//  视图模型：配置中心
//

import Foundation
import SwiftData
import Combine

/// 配置中心视图模型
@MainActor
final class ConfigViewModel: ObservableObject {
    // MARK: - Published Properties
    
    @Published var configs: [AppConfig] = []
    @Published var selectedConfig: AppConfig?
    @Published var isLoading = false
    @Published var error: Error?
    @Published var showError = false
    
    // 新建配置
    @Published var showAddSheet = false
    @Published var newConfigType: ConfigType = .subscription
    @Published var newConfigName = ""
    @Published var newConfigURL = ""
    @Published var newConfigEPG = ""
    @Published var newConfigRefreshInterval = 24
    
    // MARK: - Private Properties
    
    private var modelContext: ModelContext?
    private let configService = ConfigService.shared
    
    // MARK: - Init
    
    init() {}
    
    func setModelContext(_ context: ModelContext) {
        self.modelContext = context
        configService.setModelContext(context)
        loadConfigs()
    }
    
    // MARK: - 加载配置
    
    func loadConfigs() {
        guard let context = modelContext else { return }
        
        let descriptor = FetchDescriptor<AppConfig>(
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )
        
        do {
            configs = try context.fetch(descriptor)
        } catch {
            self.error = error
            showError = true
        }
    }
    
    // MARK: - 创建配置
    
    func createConfig() async {
        isLoading = true
        defer { isLoading = false }
        
        do {
            switch newConfigType {
            case .subscription:
                guard !newConfigURL.isEmpty else {
                    throw ConfigError.invalidURL
                }
                _ = try await configService.createSubscription(
                    name: newConfigName.isEmpty ? "新订阅" : newConfigName,
                    url: newConfigURL,
                    epgURL: newConfigEPG.isEmpty ? nil : newConfigEPG,
                    refreshInterval: newConfigRefreshInterval
                )
                
            case .local:
                // 本地文件通过 FileImporter 处理
                break
                
            case .blank:
                _ = try configService.createBlankConfig(
                    name: newConfigName.isEmpty ? "自定义" : newConfigName
                )
            }
            
            loadConfigs()
            resetNewConfigForm()
            showAddSheet = false
        } catch {
            self.error = error
            showError = true
        }
    }
    
    /// 从本地文件创建配置
    func createLocalConfig(from fileURL: URL) async {
        isLoading = true
        defer { isLoading = false }
        
        do {
            // 获取文件访问权限
            guard fileURL.startAccessingSecurityScopedResource() else {
                throw ConfigError.invalidPath
            }
            defer { fileURL.stopAccessingSecurityScopedResource() }
            
            // 复制文件到应用沙盒
            let documentsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
            let destinationURL = documentsURL.appendingPathComponent(fileURL.lastPathComponent)
            
            if FileManager.default.fileExists(atPath: destinationURL.path) {
                try FileManager.default.removeItem(at: destinationURL)
            }
            try FileManager.default.copyItem(at: fileURL, to: destinationURL)
            
            _ = try await configService.createLocalConfig(
                name: newConfigName.isEmpty ? fileURL.deletingPathExtension().lastPathComponent : newConfigName,
                fileURL: destinationURL,
                epgURL: newConfigEPG.isEmpty ? nil : newConfigEPG
            )
            
            loadConfigs()
            resetNewConfigForm()
            showAddSheet = false
        } catch {
            self.error = error
            showError = true
        }
    }
    
    // MARK: - 更新配置
    
    func updateConfig(_ config: AppConfig) {
        do {
            try configService.updateConfig(config)
            loadConfigs()
        } catch {
            self.error = error
            showError = true
        }
    }
    
    func toggleConfig(_ config: AppConfig) {
        do {
            try configService.toggleConfig(config)
            loadConfigs()
        } catch {
            self.error = error
            showError = true
        }
    }
    
    // MARK: - 刷新配置
    
    func refreshConfig(_ config: AppConfig) async {
        isLoading = true
        defer { isLoading = false }
        
        do {
            try await configService.refreshConfig(config)
            loadConfigs()
        } catch {
            self.error = error
            showError = true
        }
    }
    
    func refreshAllConfigs() async {
        isLoading = true
        defer { isLoading = false }
        
        await configService.refreshAllIfNeeded()
        loadConfigs()
    }
    
    // MARK: - 删除配置
    
    func deleteConfig(_ config: AppConfig) {
        do {
            try configService.deleteConfig(config)
            if selectedConfig?.id == config.id {
                selectedConfig = nil
            }
            loadConfigs()
        } catch {
            self.error = error
            showError = true
        }
    }
    
    // MARK: - 辅助方法
    
    func resetNewConfigForm() {
        newConfigType = .subscription
        newConfigName = ""
        newConfigURL = ""
        newConfigEPG = ""
        newConfigRefreshInterval = 24
    }
    
    /// 验证 URL
    func isValidURL(_ urlString: String) -> Bool {
        guard let url = URL(string: urlString) else { return false }
        return url.scheme == "http" || url.scheme == "https"
    }
}
