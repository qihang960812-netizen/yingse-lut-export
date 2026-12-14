import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// Run from the application folder, with nothing from a camera card or the user's library.
let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let samples = root.appendingPathComponent("Samples")
let folder = samples.appendingPathComponent("LUTs")
let fm = FileManager.default
let files = try fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
    .filter { $0.pathExtension == "cube" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
precondition(files.count == 6)
let tables = try files.map { try LUT.file($0) }
precondition(Set(tables.map { $0.bytes }).count == 6)
for table in tables {
    precondition(table.n == 33 && table.rgba.count == 33 * 33 * 33 * 16)
    precondition(table.low == .zero && table.high == SIMD3<Float>(repeating: 1))
}
let broken = [Data(tables[0].bytes.dropLast(80)), Data("LUT_3D_SIZE 3\nNaN 0 0\n".utf8)]
for item in broken {
    precondition(LUT(data: item, name: "bad.cube", origin: .manual) == nil)
}
let movie = samples.appendingPathComponent("Studio-SLog3.mp4")
let result = try Inspector(movie).run(local: false)
guard let first = result.lut else { throw InfoError("未找到样片内嵌的色表。") }
precondition(first.source == .embedded && first.name == tables[0].name)
precondition(first.bytes == tables[0].bytes && first.rgba == tables[0].rgba)
precondition(result.gamma == "S-Log3" && result.gamut == "S-Gamut3.Cine")
let scanned = try Inspector(movie).deep(reference: nil, job: ExportJob()) { _ in }
precondition(scanned?.bytes == first.bytes)
print("通过 6 张 33 点色表、无效数据、内嵌提取、逐字节比对与深度扫描")

func save(_ image: CGImage, _ name: String, _ directory: URL) throws {
    let url = directory.appendingPathComponent(name + ".jpg")
    guard let out = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)
    else { throw InfoError("无法创建对照图。") }
    CGImageDestinationAddImage(out, image, [kCGImageDestinationLossyCompressionQuality: 0.91] as CFDictionary)
    guard CGImageDestinationFinalize(out) else { throw InfoError("无法写入对照图。") }
}

if CommandLine.arguments.contains("--export") {
    let clip = try Clip(url: movie)
    precondition(clip.width == 1920 && clip.height == 1080 && abs(clip.fps - 24) < 0.01)
    let out = root.appendingPathComponent(".build/verification")
    try fm.createDirectory(at: out, withIntermediateDirectories: true)
    for (i, lut) in tables.enumerated() {
        let (raw, graded) = try Render.frame(clip, at: clip.defaultTime, lut: lut)
        guard let graded else { throw InfoError("缺少预览图。") }
        if i == 0 { try save(raw, "log", out) }
        try save(graded, String(format: "%02d", i + 1), out)
    }
    let file = out.appendingPathComponent(UUID().uuidString + ".mp4")
    try ExportJob.runOne(parent: ExportJob(), clip: clip, lut: first, preset: .h264, to: file) { _ in }
    let exported = try Clip(url: file)
    precondition(exported.width == clip.width && exported.height == clip.height)
    precondition(abs(clip.duration - exported.duration) < 0.1 && clip.sound == exported.sound)
    print("已生成 6 组对照图，导出 H.264 通过", file.path)
}
