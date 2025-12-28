//
//  CacheService.swift
//  LivePeek
//
//  服务：缓存管理（logo/预览图）
//

import Foundation
import AppKit

/// 缓存服务
actor CacheService {
    static let shared = CacheService()
    
    // MARK: - 配置
    
    private let maxMemoryCacheSize = 50 * 1024 * 1024  // 50MB
    private let maxDiskCacheSize = 200 * 1024 * 1024  // 200MB
    private let cacheExpirationDays = 7
    
    // MARK: - 缓存
    
    private var memoryCache: [String: CacheEntry] = [:]
    private var memoryCacheSize = 0
    
    private let diskCacheURL: URL
    private let fileManager = FileManager.default
    
    // MARK: - Init
    
    private init() {
        // 设置磁盘缓存目录
        let cacheDir = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first!
        diskCacheURL = cacheDir.appendingPathComponent("LivePeek", isDirectory: true)
        
        // 创建缓存目录
        try? fileManager.createDirectory(at: diskCacheURL, withIntermediateDirectories: true)
        
        // 启动时清理过期缓存
        Task {
            await cleanExpiredCache()
        }
    }
    
    // MARK: - 图片缓存
    
    /// 获取图片（优先内存，其次磁盘，最后网络）
    func getImage(for urlString: String) async -> NSImage? {
        let key = cacheKey(for: urlString)
        
        // 1. 检查内存缓存
        if let entry = memoryCache[key], !entry.isExpired {
            return entry.image
        }
        
        // 2. 检查磁盘缓存
        if let image = loadFromDisk(key: key) {
            // 加入内存缓存
            await cacheToMemory(image: image, key: key)
            return image
        }
        
        // 3. 从网络下载
        guard let url = URL(string: urlString) else { return nil }
        
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            
            guard let httpResponse = response as? HTTPURLResponse,
                  (200...299).contains(httpResponse.statusCode),
                  let image = NSImage(data: data) else {
                return nil
            }
            
            // 缓存到内存和磁盘
            await cacheToMemory(image: image, key: key)
            await cacheToDisk(data: data, key: key)
            
            return image
        } catch {
            return nil
        }
    }
    
    /// 预加载图片
    func preloadImages(urls: [String]) async {
        await withTaskGroup(of: Void.self) { group in
            for url in urls {
                group.addTask {
                    _ = await self.getImage(for: url)
                }
            }
        }
    }
    
    // MARK: - 数据缓存
    
    /// 缓存数据
    func cacheData(_ data: Data, for key: String) async {
        await cacheToDisk(data: data, key: cacheKey(for: key))
    }
    
    /// 获取缓存数据
    func getData(for key: String) -> Data? {
        let cacheKey = cacheKey(for: key)
        let fileURL = diskCacheURL.appendingPathComponent(cacheKey)
        return try? Data(contentsOf: fileURL)
    }
    
    // MARK: - 缓存管理
    
    /// 清除所有缓存
    func clearAll() async {
        // 清除内存缓存
        memoryCache.removeAll()
        memoryCacheSize = 0
        
        // 清除磁盘缓存
        try? fileManager.removeItem(at: diskCacheURL)
        try? fileManager.createDirectory(at: diskCacheURL, withIntermediateDirectories: true)
    }
    
    /// 获取缓存大小
    func getCacheSize() -> CacheSizeInfo {
        let memorySize = memoryCacheSize
        
        var diskSize = 0
        if let enumerator = fileManager.enumerator(at: diskCacheURL, includingPropertiesForKeys: [.fileSizeKey]) {
            while let fileURL = enumerator.nextObject() as? URL {
                if let size = try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                    diskSize += size
                }
            }
        }
        
        return CacheSizeInfo(
            memorySize: memorySize,
            diskSize: diskSize,
            maxMemorySize: maxMemoryCacheSize,
            maxDiskSize: maxDiskCacheSize
        )
    }
    
    // MARK: - 私有方法
    
    private func cacheKey(for urlString: String) -> String {
        // 使用 URL 的 hash 作为缓存键
        let hash = urlString.data(using: .utf8)?.base64EncodedString() ?? urlString
        return hash.replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "+", with: "-")
            .prefix(64).description
    }
    
    private func cacheToMemory(image: NSImage, key: String) async {
        let size = estimateImageSize(image)
        
        // 如果超出内存限制，清理旧缓存
        while memoryCacheSize + size > maxMemoryCacheSize && !memoryCache.isEmpty {
            // 移除最旧的条目
            if let oldest = memoryCache.min(by: { $0.value.createdAt < $1.value.createdAt }) {
                memoryCacheSize -= oldest.value.size
                memoryCache.removeValue(forKey: oldest.key)
            }
        }
        
        let entry = CacheEntry(image: image, size: size)
        memoryCache[key] = entry
        memoryCacheSize += size
    }
    
    private func cacheToDisk(data: Data, key: String) async {
        let fileURL = diskCacheURL.appendingPathComponent(key)
        try? data.write(to: fileURL)
        
        // 检查磁盘缓存大小
        await trimDiskCacheIfNeeded()
    }
    
    private func loadFromDisk(key: String) -> NSImage? {
        let fileURL = diskCacheURL.appendingPathComponent(key)
        
        guard fileManager.fileExists(atPath: fileURL.path),
              let data = try? Data(contentsOf: fileURL),
              let image = NSImage(data: data) else {
            return nil
        }
        
        // 检查是否过期
        if let attributes = try? fileManager.attributesOfItem(atPath: fileURL.path),
           let modificationDate = attributes[.modificationDate] as? Date {
            let expirationDate = modificationDate.addingTimeInterval(TimeInterval(cacheExpirationDays * 24 * 3600))
            if Date() > expirationDate {
                try? fileManager.removeItem(at: fileURL)
                return nil
            }
        }
        
        return image
    }
    
    private func trimDiskCacheIfNeeded() async {
        var totalSize = 0
        var files: [(url: URL, date: Date, size: Int)] = []
        
        if let enumerator = fileManager.enumerator(at: diskCacheURL, includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey]) {
            while let fileURL = enumerator.nextObject() as? URL {
                if let values = try? fileURL.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]),
                   let size = values.fileSize,
                   let date = values.contentModificationDate {
                    totalSize += size
                    files.append((fileURL, date, size))
                }
            }
        }
        
        // 如果超出限制，删除最旧的文件
        if totalSize > maxDiskCacheSize {
            files.sort { $0.date < $1.date }
            
            var currentSize = totalSize
            for file in files {
                if currentSize <= maxDiskCacheSize * 8 / 10 {  // 清理到 80%
                    break
                }
                try? fileManager.removeItem(at: file.url)
                currentSize -= file.size
            }
        }
    }
    
    private func cleanExpiredCache() async {
        guard let enumerator = fileManager.enumerator(at: diskCacheURL, includingPropertiesForKeys: [.contentModificationDateKey]) else {
            return
        }
        
        let expirationInterval = TimeInterval(cacheExpirationDays * 24 * 3600)
        let now = Date()
        
        while let fileURL = enumerator.nextObject() as? URL {
            if let values = try? fileURL.resourceValues(forKeys: [.contentModificationDateKey]),
               let modificationDate = values.contentModificationDate,
               now.timeIntervalSince(modificationDate) > expirationInterval {
                try? fileManager.removeItem(at: fileURL)
            }
        }
    }
    
    private func estimateImageSize(_ image: NSImage) -> Int {
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return 0
        }
        return cgImage.bytesPerRow * cgImage.height
    }
}

// MARK: - 缓存条目

private struct CacheEntry {
    let image: NSImage
    let size: Int
    let createdAt: Date
    
    var isExpired: Bool {
        Date().timeIntervalSince(createdAt) > 3600  // 1 小时内存缓存
    }
    
    init(image: NSImage, size: Int) {
        self.image = image
        self.size = size
        self.createdAt = Date()
    }
}

// MARK: - 缓存大小信息

struct CacheSizeInfo {
    let memorySize: Int
    let diskSize: Int
    let maxMemorySize: Int
    let maxDiskSize: Int
    
    var formattedMemorySize: String {
        ByteCountFormatter.string(fromByteCount: Int64(memorySize), countStyle: .file)
    }
    
    var formattedDiskSize: String {
        ByteCountFormatter.string(fromByteCount: Int64(diskSize), countStyle: .file)
    }
    
    var memoryUsagePercentage: Double {
        Double(memorySize) / Double(maxMemorySize) * 100
    }
    
    var diskUsagePercentage: Double {
        Double(diskSize) / Double(maxDiskSize) * 100
    }
}
