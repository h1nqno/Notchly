import AVFoundation
import ImageIO
import UniformTypeIdentifiers

/// 트레이 파일 변환. 결과는 원본과 같은 폴더에 새 파일로 저장한다(원본은 그대로).
enum FileConverter {
    enum Target: String, CaseIterable, Identifiable {
        case png, jpeg, heic, tiff, halfSize
        case mp4, mov, audioOnly

        var id: String { rawValue }

        var title: String {
            switch self {
            case .png: "PNG"
            case .jpeg: "JPEG"
            case .heic: "HEIC"
            case .tiff: "TIFF"
            case .halfSize: "크기 50%로 줄이기"
            case .mp4: "MP4 (H.264)"
            case .mov: "MOV"
            case .audioOnly: "오디오만 (M4A)"
            }
        }

        var imageType: UTType? {
            switch self {
            case .png: .png
            case .jpeg: .jpeg
            case .heic: .heic
            case .tiff: .tiff
            default: nil
            }
        }
    }

    enum ConversionError: LocalizedError {
        case unreadable
        case writeFailed
        case exportFailed(String)

        var errorDescription: String? {
            switch self {
            case .unreadable: "파일을 읽을 수 없어요"
            case .writeFailed: "변환한 파일을 저장하지 못했어요"
            case let .exportFailed(message): message
            }
        }
    }

    /// 이 파일에 쓸 수 있는 변환.
    static func targets(for url: URL) -> [Target] {
        guard let type = UTType(filenameExtension: url.pathExtension.lowercased()) else { return [] }
        if type.conforms(to: .image) {
            return [.png, .jpeg, .heic, .tiff].filter { $0.imageType != type } + [.halfSize]
        }
        if type.conforms(to: .movie) || type.conforms(to: .audiovisualContent) && !type.conforms(to: .audio) {
            return [.mp4, .mov, .audioOnly].filter { target in
                !(target == .mp4 && type.conforms(to: .mpeg4Movie)) && !(target == .mov && type.conforms(to: .quickTimeMovie))
            }
        }
        if type.conforms(to: .audio) && !type.conforms(to: .mpeg4Audio) {
            return [.audioOnly]
        }
        return []
    }

    static func convert(_ url: URL, to target: Target) async throws -> URL {
        switch target {
        case .png, .jpeg, .heic, .tiff:
            let type = target.imageType!
            let output = uniqueURL(next: url, name: url.deletingPathExtension().lastPathComponent, ext: type.preferredFilenameExtension ?? target.rawValue)
            try convertImage(url, to: output, type: type, halve: false)
            return output
        case .halfSize:
            let type = UTType(filenameExtension: url.pathExtension.lowercased()) ?? .png
            let output = uniqueURL(next: url, name: url.deletingPathExtension().lastPathComponent + "-50%", ext: url.pathExtension)
            try convertImage(url, to: output, type: type, halve: true)
            return output
        case .mp4:
            return try await export(url, preset: AVAssetExportPresetHighestQuality, type: .mp4, ext: "mp4")
        case .mov:
            return try await export(url, preset: AVAssetExportPresetHighestQuality, type: .mov, ext: "mov")
        case .audioOnly:
            return try await export(url, preset: AVAssetExportPresetAppleM4A, type: .m4a, ext: "m4a")
        }
    }

    // MARK: 이미지

    private static func convertImage(_ url: URL, to output: URL, type: UTType, halve: Bool) throws {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { throw ConversionError.unreadable }
        guard let destination = CGImageDestinationCreateWithURL(output as CFURL, type.identifier as CFString, 1, nil) else {
            throw ConversionError.writeFailed
        }
        let options: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 0.85]
        if halve {
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
            let width = properties?[kCGImagePropertyPixelWidth] as? Int ?? 0
            let height = properties?[kCGImagePropertyPixelHeight] as? Int ?? 0
            let thumbnailOptions: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: max(max(width, height) / 2, 1),
            ]
            guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions as CFDictionary) else {
                throw ConversionError.unreadable
            }
            CGImageDestinationAddImage(destination, image, options as CFDictionary)
        } else {
            // 원본의 방향·색 정보 등 메타데이터를 그대로 옮긴다.
            CGImageDestinationAddImageFromSource(destination, source, 0, options as CFDictionary)
        }
        guard CGImageDestinationFinalize(destination) else {
            try? FileManager.default.removeItem(at: output)
            throw ConversionError.writeFailed
        }
    }

    // MARK: 영상·오디오

    private static func export(_ url: URL, preset: String, type: AVFileType, ext: String) async throws -> URL {
        let asset = AVURLAsset(url: url)
        guard let session = AVAssetExportSession(asset: asset, presetName: preset) else {
            throw ConversionError.exportFailed("이 형식으로는 변환할 수 없어요")
        }
        let output = uniqueURL(next: url, name: url.deletingPathExtension().lastPathComponent, ext: ext)
        session.outputURL = output
        session.outputFileType = type
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            session.exportAsynchronously { continuation.resume() }
        }
        guard session.status == .completed else {
            try? FileManager.default.removeItem(at: output)
            throw ConversionError.exportFailed(session.error?.localizedDescription ?? "변환하지 못했어요")
        }
        return output
    }

    /// 같은 이름이 있으면 "이름 2.확장자"처럼 번호를 붙인다.
    private static func uniqueURL(next original: URL, name: String, ext: String) -> URL {
        let folder = original.deletingLastPathComponent()
        var candidate = folder.appendingPathComponent(name).appendingPathExtension(ext)
        var number = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = folder.appendingPathComponent("\(name) \(number)").appendingPathExtension(ext)
            number += 1
        }
        return candidate
    }
}
