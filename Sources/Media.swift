import Foundation
import AVFoundation
import CoreImage
import VideoToolbox

struct Clip {
    let url:URL, findings:Findings
    let width:Int, height:Int, fps:Double, duration:Double, sound:Bool
    var id:URL {url}
    var defaultTime:Double { min(1.0, duration*0.12) }
    var title:String {url.lastPathComponent}
    var displayFPS:String {
        abs(fps.rounded()-fps)<0.007 ? "\(Int(fps.rounded()))" : String(format:"%.2f",fps)
    }
    init(url:URL,library:URL?=nil) throws {
        self.url=url
        findings=try Inspector(url).run(library:library)
        let a=AVURLAsset(url:url)
        guard let video=a.tracks(withMediaType:.video).first, a.duration.seconds.isFinite,a.duration.seconds>0 else {
            throw InfoError("无法读取 \(url.lastPathComponent) 的视频轨。请使用完整的相机原片。")
        }
        let size=video.naturalSize.applying(video.preferredTransform)
        width=Int(abs(size.width).rounded()); height=Int(abs(size.height).rounded())
        duration=a.duration.seconds
        fps=video.nominalFrameRate>0 ? Double(video.nominalFrameRate) : 25
        sound = !a.tracks(withMediaType:.audio).isEmpty
    }
}

enum Preset: String,CaseIterable,Identifiable {
    case h264="H.264 · MP4",hevc="HEVC 10 位 · MP4",prores="ProRes 422 · MOV"
    var id:Self {self}
    var ext:String { self == .prores ? "mov":"mp4" }
    var codec:AVVideoCodecType {
        switch self {case .h264:return .h264;case .hevc:return .hevc;case .prores:return .proRes422}
    }
    func bitrate(_ clip:Clip) -> Int {
        let p=Double(clip.width)*Double(clip.height)*clip.fps
        if self == .prores {return Int(147_000_000*p/(1920*1080*29.97))}
        return Int(min(self == .h264 ? 216_000_000 : 176_000_000,max(4_000_000,p*(self == .h264 ? 0.45:0.34))))
    }
    func estimate(_ clip:Clip)->String {
        let audio=clip.sound ? (self == .prores ? 1536000 : 288000) : 0
        let bytes=Double(bitrate(clip)+audio)*clip.duration/8
        return ByteCountFormatter.string(fromByteCount:Int64(min(bytes,1e18)),countStyle:.file)
    }
}
enum Render {
    // Preserve numerical Log signal values through lookup. Disable implicit linearization.
    static let context = CIContext(options:[.workingColorSpace:NSNull(),.outputColorSpace:NSNull(),.cacheIntermediates:false,.workingFormat:CIFormat.RGBAh])
    static let space=CGColorSpace(name:CGColorSpace.itur_709)!
    static func stream(_ track:AVAssetTrack)-> AVAssetReaderTrackOutput {
        var full=false
        if let desc=track.formatDescriptions.first {
            full=(CMFormatDescriptionGetExtension(desc as! CMFormatDescription,extensionKey:kCMFormatDescriptionExtension_FullRangeVideo) as? Bool) ?? false
        }
        let format=full ? kCVPixelFormatType_422YpCbCr10BiPlanarFullRange : kCVPixelFormatType_422YpCbCr10BiPlanarVideoRange
        let reader=AVAssetReaderTrackOutput(track:track,outputSettings:[kCVPixelBufferPixelFormatTypeKey as String:format,kCVPixelBufferIOSurfacePropertiesKey as String:[:] as [String:Int]])
        reader.alwaysCopiesSampleData=false
        return reader
    }
    static func frame(_ clip:Clip, at:Double, lut:LUT?) throws ->(CGImage,CGImage?) {
        let a=AVURLAsset(url:clip.url)
        guard let track=a.tracks(withMediaType:.video).first else {throw InfoError("找不到视频轨。")}
        let reader=try AVAssetReader(asset:a)
        let output=stream(track)
        guard reader.canAdd(output) else {throw InfoError("当前编码不支持预览。")}
        reader.add(output)
        let ts=CMTime(seconds:min(max(0,at),max(0,clip.duration-1.5/clip.fps)),preferredTimescale:60000)
        reader.timeRange=CMTimeRange(start:ts,end:a.duration)
        defer{reader.cancelReading()}
        guard reader.startReading(),let frame=output.copyNextSampleBuffer(),let pixel=CMSampleBufferGetImageBuffer(frame) else {
            throw reader.error ?? InfoError("当前时间点无法解码，请拖动到其他位置。")
        }
        let t=track.preferredTransform
        let scale=min(1, min(1600/CGFloat(max(clip.width,1)),1100/CGFloat(max(clip.height,1))))
        let im=CIImage(cvPixelBuffer:pixel,options:[.colorSpace:NSNull()])
            .transformed(by:CGAffineTransform(a:t.a,b:-t.b,c:-t.c,d:t.d,tx:0,ty:0))
        let small=im.transformed(by:CGAffineTransform(translationX:-im.extent.minX,y:-im.extent.minY))
            .applyingFilter("CILanczosScaleTransform",parameters:["inputScale":scale,"inputAspectRatio":1])
        let rect=CGRect(x:0,y:0,width:floor(small.extent.width),height:floor(small.extent.height))
        func snap(_ img:CIImage)throws->CGImage{
            guard let cg=context.createCGImage(img,from:rect,format:.RGBA8,colorSpace:space) else {throw InfoError("无法生成预览。")}
            return cg
        }
        return try (snap(small),lut.map{try snap($0.apply(small))})
    }
}

final class ExportJob {
    private weak var parentJob: ExportJob?
    static func runOne(parent:ExportJob,clip:Clip,lut:LUT,preset:Preset,to url:URL,progress:@escaping (Double)->Void) throws {
        let instance=ExportJob()
        instance.parentJob=parent
        try instance.run(clip:clip,lut:lut,preset:preset,to:url,progress:progress)
    }
    private let lock=NSLock()
    private var stop=false, failure:Error?
    var cancelled:Bool {lock.withLock{stop} || parentJob?.cancelled == true}
    private var halted:Bool {lock.withLock{stop || failure != nil} || parentJob?.cancelled == true}
    func cancel(){lock.withLock{stop=true}}
    private func fail(_ error:Error) {lock.withLock{if failure==nil{failure=error}}}
    private func check() throws {
        if cancelled {throw CancellationError()}
        if let failed=lock.withLock({failure}) {throw failed}
    }
    func run(clip:Clip,lut:LUT,preset:Preset,to destination:URL,limit:Double?=nil,progress:@escaping (Double)->Void) throws {
        try check()
        let fm=FileManager.default
        let dir=destination.deletingLastPathComponent()
        let temp=dir.appendingPathComponent(".\(UUID().uuidString).\(preset.ext)")
        defer{try? fm.removeItem(at:temp)}
        guard !fm.fileExists(atPath:destination.path) else{throw InfoError("目标文件已存在，请换一个文件名。")}
        let asset=AVURLAsset(url:clip.url,options:[AVURLAssetPreferPreciseDurationAndTimingKey:true])
        guard let track=asset.tracks(withMediaType:.video).first else{throw InfoError("找不到原片的视频轨。")}
        let width=Int(track.naturalSize.width), height=Int(track.naturalSize.height)
        guard width>=2,height>=2,width%2==0,height%2==0 else{throw InfoError("当前视频尺寸不支持编码。")}
        let reader=try AVAssetReader(asset:asset)
        let movie=preset == .prores
        let writer=try AVAssetWriter(outputURL:temp,fileType:movie ? .mov:.mp4)
        let end=limit.map{CMTimeMinimum(CMTime(seconds:$0,preferredTimescale:60000),asset.duration)} ?? asset.duration
        if limit != nil {reader.timeRange=CMTimeRange(start:.zero,end:end)}
        let output=Render.stream(track)
        guard reader.canAdd(output) else{throw InfoError("无法读取原片编码。")}
        reader.add(output)
        var settings:[String:Any]=[
            AVVideoCodecKey:preset.codec,AVVideoWidthKey:width, AVVideoHeightKey:height,
            AVVideoColorPropertiesKey:[AVVideoColorPrimariesKey:AVVideoColorPrimaries_ITU_R_709_2,
                                       AVVideoTransferFunctionKey:AVVideoTransferFunction_ITU_R_709_2,
                                       AVVideoYCbCrMatrixKey:AVVideoYCbCrMatrix_ITU_R_709_2]]
        if !movie {
            let profile=preset == .hevc ? kVTProfileLevel_HEVC_Main10_AutoLevel as String : AVVideoProfileLevelH264HighAutoLevel
            settings[AVVideoCompressionPropertiesKey]=[AVVideoAverageBitRateKey:preset.bitrate(clip),
                AVVideoProfileLevelKey:profile,AVVideoExpectedSourceFrameRateKey:clip.fps,
                AVVideoMaxKeyFrameIntervalDurationKey:2] as [String:Any]
        }
        guard writer.canApply(outputSettings:settings,forMediaType:.video) else {throw InfoError("此 Mac 不支持该编码，请切换导出格式。")}
        let input=AVAssetWriterInput(mediaType:.video,outputSettings:settings)
        input.transform=track.preferredTransform
        input.mediaTimeScale=track.naturalTimeScale
        input.expectsMediaDataInRealTime=false
        let pixelFormat:OSType=preset == .h264 ? kCVPixelFormatType_32BGRA :
            (movie ? kCVPixelFormatType_422YpCbCr10BiPlanarVideoRange : kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange)
        let attributes:[String:Any]=[kCVPixelBufferPixelFormatTypeKey as String:pixelFormat,
            kCVPixelBufferWidthKey as String:width,kCVPixelBufferHeightKey as String:height,
            kCVPixelBufferIOSurfacePropertiesKey as String:[:] as [String:Any],
            kCVPixelBufferMetalCompatibilityKey as String:true]
        let adaptor=AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:input,sourcePixelBufferAttributes:attributes)
        guard writer.canAdd(input) else{throw InfoError("无法创建视频轨。")}
        writer.add(input)
        var soundStreams=[(AVAssetReaderTrackOutput,AVAssetWriterInput)]()
        for audio in asset.tracks(withMediaType:.audio) {
            guard let raw=audio.formatDescriptions.first else{throw InfoError("无法判断音轨编码。")}
            let desc=raw as! CMAudioFormatDescription
            let format=CMAudioFormatDescriptionGetStreamBasicDescription(desc)?.pointee
            let channels=Int(format?.mChannelsPerFrame ?? 2)
            let sampleRate=Int(format?.mSampleRate ?? 48000)
            let pass=movie || format?.mFormatID==kAudioFormatMPEG4AAC
            let outSettings:[String:Any]?=pass ? nil : [AVFormatIDKey:kAudioFormatLinearPCM,AVLinearPCMBitDepthKey:16,AVLinearPCMIsFloatKey:false,AVLinearPCMIsNonInterleaved:false,AVLinearPCMIsBigEndianKey:false]
            let audioOut=AVAssetReaderTrackOutput(track:audio,outputSettings:outSettings)
            let rate=[44100,48000].contains(sampleRate) ? sampleRate:48000
            var enc:[String:Any]=[AVFormatIDKey:kAudioFormatMPEG4AAC,AVNumberOfChannelsKey:channels,AVSampleRateKey:rate,AVEncoderBitRateKey:min(512000,channels*144000)]
            if !pass && channels>2 {
                var length=0
                if let layout=CMAudioFormatDescriptionGetChannelLayout(desc,sizeOut:&length),length>0 {
                    enc[AVChannelLayoutKey]=Data(bytes:layout,count:length)
                } else {throw InfoError("这段音频含多声道。请使用 ProRes 422 格式保留原音轨。")}
            }
            let audioIn=AVAssetWriterInput(mediaType:.audio,outputSettings:pass ? nil:enc,sourceFormatHint:pass ? desc:nil)
            guard reader.canAdd(audioOut),writer.canAdd(audioIn) else {throw InfoError("音频格式不兼容，请试用 MOV。")}
            reader.add(audioOut); writer.add(audioIn)
            soundStreams.append((audioOut,audioIn))
        }
        guard writer.startWriting() else{throw writer.error ?? InfoError("编码器无法启动。")}
        defer{ if reader.status == .reading {reader.cancelReading()}
               if writer.status == .writing {writer.cancelWriting()} }
        writer.startSession(atSourceTime:.zero)
        guard reader.startReading() else{throw reader.error ?? InfoError("原片解码失败。")}
        let group=DispatchGroup()
        func waitReady(_ target:AVAssetWriterInput)->Bool {
            while !halted && writer.status == .writing {
                if target.isReadyForMoreMediaData {return true}
                Thread.sleep(forTimeInterval:0.002)
            }
            return false
        }
        for (audioOut,audioIn) in soundStreams {
            group.enter()
            DispatchQueue.global(qos:.userInitiated).async { [self] in
                defer{group.leave()}
                while waitReady(audioIn) {
                    let more=autoreleasepool {()->Bool in
                        guard let sample=audioOut.copyNextSampleBuffer() else{return false}
                        if !audioIn.append(sample) {fail(writer.error ?? InfoError("写入音频失败。"));return false}
                        return true
                    }
                    if !more {break}
                }
                if writer.status == .writing {audioIn.markAsFinished()}
            }
        }
        let rect=CGRect(x:0,y:0,width:width,height:height)
        var count=0, lastReport=Date.distantPast
        while waitReady(input) {
            let more=autoreleasepool {()->Bool in
                guard let frame=output.copyNextSampleBuffer() else {return false}
                let pts=CMSampleBufferGetPresentationTimeStamp(frame)
                guard let source=CMSampleBufferGetImageBuffer(frame),let pool=adaptor.pixelBufferPool else{
                    fail(writer.error ?? InfoError("无法分配画面缓存。"));return false
                }
                var dst:CVPixelBuffer?
                guard CVPixelBufferPoolCreatePixelBuffer(nil,pool,&dst)==kCVReturnSuccess,let dst else{
                    fail(InfoError("内存不足，无法创建画面。"));return false
                }
                let base=CIImage(cvPixelBuffer:source,options:[.colorSpace:NSNull()])
                let graded=lut.apply(base)
                CVBufferSetAttachment(dst,kCVImageBufferYCbCrMatrixKey,kCVImageBufferYCbCrMatrix_ITU_R_709_2,.shouldPropagate)
                CVBufferSetAttachment(dst,kCVImageBufferColorPrimariesKey,kCVImageBufferColorPrimaries_ITU_R_709_2,.shouldPropagate)
                CVBufferSetAttachment(dst,kCVImageBufferTransferFunctionKey,kCVImageBufferTransferFunction_ITU_R_709_2,.shouldPropagate)
                Render.context.render(graded,to:dst,bounds:rect,colorSpace:nil)
                guard adaptor.append(dst,withPresentationTime:pts) else {
                    fail(writer.error ?? InfoError("编码失败，请选择其他导出格式。"));return false
                }
                count+=1
                if -lastReport.timeIntervalSinceNow>0.12 {lastReport=Date();progress(min(0.995,pts.seconds/end.seconds))}
                return true
            }
            if !more {break}
        }
        if writer.status == .writing {input.markAsFinished()}
        group.wait()
        try check()
        if reader.status == .failed || writer.status == .failed || count==0 {
            throw reader.error ?? writer.error ?? InfoError("视频读取中断，请检查文件。")
        }
        writer.endSession(atSourceTime:end)
        let done=DispatchSemaphore(value:0)
        writer.finishWriting{done.signal()}
        done.wait()
        try check()
        guard writer.status == .completed else{throw writer.error ?? InfoError("无法完成导出，请检查可用空间。")}
        let outputAsset=AVURLAsset(url:temp)
        guard let v=outputAsset.tracks(withMediaType:.video).first,v.naturalSize==track.naturalSize,
              abs(outputAsset.duration.seconds-end.seconds)<max(0.15,2/clip.fps),
              outputAsset.tracks(withMediaType:.audio).count==soundStreams.count else{
            throw InfoError("导出文件的尺寸、时长或音轨校验未通过，请尝试其他格式。")
        }
        try fm.moveItem(at:temp,to:destination)
        progress(1)
    }
}
