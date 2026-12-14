import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct Entry: Identifiable {
    let clip:Clip
    var custom:LUT?
    var discovered:LUT?=nil
    var table:LUT? {custom ?? discovered ?? clip.findings.lut}
    var id:URL {clip.url}
}
enum CompareMode:String, CaseIterable { case raw="原片", split="对比", lut="套色" }
struct AlertText:Identifiable {
    let id=UUID()
    var title:String
    var text:String
}
struct SaveInfo {
    var message:String
    var path:URL
}
func clockText(_ s:Double) ->String {
    guard s.isFinite,s>0 else{return "00:00"}
    let n=Int(s)
    if n<3600 {return String(format:"%02d:%02d",n/60,n%60)}
    return String(format:"%02d:%02d:%02d",n/3600,n/60%60,n%60)
}

final class Session:ObservableObject {
    @Published var clips:[Entry]=[]
    @Published var selected=0
    @Published var preset=Preset(rawValue:UserDefaults.standard.string(forKey:"format") ?? "") ?? .h264 {
        didSet{UserDefaults.standard.set(preset.rawValue,forKey:"format")}
    }
    @Published var mode=CompareMode.split
    @Published var split=0.50
    @Published var time=0.0
    @Published var before:CGImage?
    @Published var after:CGImage?
    @Published var loadingFrame=false
    @Published var frameError:String?
    @Published var notice:AlertText?
    @Published var saved:SaveInfo?
    @Published var help=false
    @Published var operation:String?
    @Published var progress:Double?
    @Published var stopping=false
    @Published var folder:URL? {
        didSet{UserDefaults.standard.set(folder?.path,forKey:"library")}
    }
    private var task:ExportJob?
    private var generation=0
    private let frameQueue=OperationQueue()
    private let userDefaults=UserDefaults.standard
    var active:Entry? {clips.indices.contains(selected) ? clips[selected]:nil}
    var busy:Bool {operation != nil}
    var canCancel:Bool {task != nil}
    var ready:Int {clips.filter{$0.table != nil}.count}
    var recentDirectory:URL {
        if let path=userDefaults.string(forKey:"exportdir"),FileManager.default.fileExists(atPath:path) {return URL(fileURLWithPath:path)}
        return FileManager.default.urls(for:.desktopDirectory,in:.userDomainMask).first ?? FileManager.default.homeDirectoryForCurrentUser
    }
    init() {
        frameQueue.maxConcurrentOperationCount=1
        frameQueue.qualityOfService = .userInitiated
        if let path=userDefaults.string(forKey:"library") {folder=URL(fileURLWithPath:path)}
    }
    func alert(_ title:String,_ desc:String) {notice=AlertText(title:title,text:desc)}
    func chooseVideos(){
        guard !busy else{return}
        let p=NSOpenPanel()
        p.title="打开相机原片";p.prompt="导入"
        p.allowedContentTypes=[.mpeg4Movie,.quickTimeMovie,UTType(filenameExtension:"m4v")!]
        p.allowsMultipleSelection=true
        if p.runModal() == .OK {open(p.urls)}
    }
    func open(_ urls:[URL]){
        guard !urls.isEmpty,!busy else{return}
        let videos=urls.filter{["mp4","mov","m4v"].contains($0.pathExtension.lowercased())}
        let table=urls.first{$0.pathExtension.lowercased()=="cube"}
        if videos.isEmpty {
            if let table, active != nil { attach(table) }
            else{alert("请先选择视频","可以拖入 MP4 或 MOV 相机原片，再添加自己的 .cube 文件。")}
            return
        }
        let existing=Set(clips.map{$0.id})
        let lib=folder
        saved=nil;operation="正在读取视频和 LUT";progress=nil
        DispatchQueue.global(qos:.userInitiated).async { [weak self] in
            var loaded=[Entry](), notes=[String](), used=existing
            var manual:LUT?
            if let table {
                do {manual=try LUT.file(table)}
                catch {notes.append(error.localizedDescription)}
            }
            for (i,url) in videos.enumerated() where !used.contains(url) {
                used.insert(url)
                if videos.count>1 {
                    DispatchQueue.main.async {[weak self] in self?.operation="正在读取第 \(i+1) / \(videos.count) 段视频"}
                }
                do {let c=try autoreleasepool{try Clip(url:url,library:lib)}
                    loaded.append(Entry(clip:c,custom:manual))}
                catch {notes.append(url.lastPathComponent+"  "+error.localizedDescription)}
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else{return}
                self.clips+=loaded
                self.operation=nil
                if let idx=self.clips.firstIndex(where:{$0.id==videos[0]}) ?? self.clips.firstIndex(where:{$0.id==loaded.first?.id}) {
                    if let manual {self.clips[idx].custom=manual}
                    self.select(idx)
                }
                if !notes.isEmpty {self.alert("部分文件未能导入",notes.prefix(6).joined(separator:"\n"))}
            }
        }
    }
    func select(_ n:Int) {
        guard clips.indices.contains(n), !busy else{return}
        selected=n;time=clips[n].clip.defaultTime
        split=0.50; mode=clips[n].table==nil ? .raw:.split
        before=nil;after=nil;saved=nil
        refresh()
    }
    func remove(all:Bool=false){
        guard !busy,active != nil else{return}
        frameQueue.cancelAllOperations();generation+=1
        if all{clips.removeAll()} else{clips.remove(at:selected)}
        if clips.isEmpty {selected=0;before=nil;after=nil;saved=nil;loadingFrame=false}
        else {select(min(selected,clips.count-1))}
    }
    func refresh() {
        guard let current=active else{return}
        loadingFrame=true;frameError=nil
        generation+=1;let token=generation,when=time
        frameQueue.cancelAllOperations()
        frameQueue.addOperation { [weak self] in
            let frames=Result{try autoreleasepool{try Render.frame(current.clip,at:when,lut:current.table)}}
            DispatchQueue.main.async { [weak self] in
                guard let self,self.generation==token else{return}
                self.loadingFrame=false
                switch frames {
                    case .success(let pair):self.before=pair.0;self.after=pair.1
                    case .failure(let err):self.before=nil;self.after=nil;self.frameError=err.localizedDescription
                }
            }
        }
    }
    func pickLUT(){
        guard active != nil,!busy else{return}
        let p=NSOpenPanel(); p.title="选择 3D LUT";p.prompt="应用 LUT"
        p.allowedContentTypes=[UTType(filenameExtension:"cube") ?? .data]
        p.directoryURL=folder ?? active?.table?.url?.deletingLastPathComponent()
        if p.runModal() == .OK,let url=p.url{attach(url)}
    }
    func attach(_ url:URL){
        do {
            let lut=try LUT.file(url)
            clips[selected].custom=lut
            folder=url.deletingLastPathComponent()
            saved=nil;mode = .split;after=nil;refresh()
        }catch{alert("无法读取 LUT",error.localizedDescription)}
    }
    func automatic() {
        guard active != nil,!busy else{return}
        clips[selected].custom=nil;saved=nil
        mode=active?.table==nil ? .raw:.split
        after=nil;refresh()
    }
    func pickLibrary() {
        guard !busy else{return}
        let p=NSOpenPanel();p.canChooseDirectories=true;p.canChooseFiles=false
        p.title="选择常用 LUT 文件夹";p.prompt="设为 LUT 文件夹";p.directoryURL=folder
        guard p.runModal() == .OK,let dir=p.url else{return}
        folder=dir
        reload()
    }
    func reload() {
        guard !busy,!clips.isEmpty else{return}
        let files=clips,library=folder
        operation="正在重新匹配 LUT";saved=nil
        DispatchQueue.global(qos:.userInitiated).async { [weak self] in
            let refreshed=files.map { old -> Entry in
                guard let c=try? Clip(url:old.id,library:library) else{return old}
                return Entry(clip:c,custom:old.custom)
            }
            DispatchQueue.main.async {[weak self] in
                guard let self else{return}
                self.clips=refreshed;self.operation=nil;self.select(self.selected)
            }
        }
    }
    static func available(_ target:URL) -> URL {
        let base=target.deletingPathExtension().lastPathComponent, ext=target.pathExtension
        var n=2,candidate=target
        while FileManager.default.fileExists(atPath:candidate.path) {
            candidate=target.deletingLastPathComponent().appendingPathComponent("\(base) (\(n)).\(ext)")
            n+=1
        }
        return candidate
    }
    static func suggested(_ e:Entry,video:Bool,preset:Preset) -> String {
        let stem=e.id.deletingPathExtension().lastPathComponent
        return video ? "\(stem)_套色.\(preset.ext)" : (e.table?.name ?? "\(stem)_LUT.cube")
    }
    func export(video:Bool,all:Bool=false) {
        guard !busy,let current=active else{return}
        let items=(all ? clips:[current]).filter{$0.table != nil}
        guard !items.isEmpty else{return}
        let target:URL
        let codec=preset
        if all {
            let panel=NSOpenPanel()
            panel.title="选择导出文件夹"
            panel.canChooseFiles=false;panel.canChooseDirectories=true;panel.canCreateDirectories=true
            panel.directoryURL=recentDirectory
            let rest=clips.count-items.count
            let summary=video ? "按 \(codec.rawValue) 导出 \(items.count) 段套色视频。" : "导出 \(items.count) 个 CUBE 文件，文件名包含原片名称。"
            panel.message=summary+(rest>0 ? " 跳过 \(rest) 段没有 LUT 的视频。":"")
            panel.prompt="批量导出"
            guard panel.runModal() == .OK,let dir=panel.url else{return}
            userDefaults.set(dir.path,forKey:"exportdir")
            target=dir
        } else {
            let p=NSSavePanel()
            p.title=video ? "导出套色视频":"导出 LUT 文件"
            p.prompt="导出";p.canCreateDirectories=true
            p.directoryURL=recentDirectory
            p.allowedContentTypes=[video ? (codec == .prores ? .quickTimeMovie:.mpeg4Movie) : (UTType(filenameExtension:"cube") ?? .data)]
            let proposed=recentDirectory.appendingPathComponent(Self.suggested(current,video:video,preset:codec))
            p.nameFieldStringValue=Self.available(proposed).lastPathComponent
            p.message=video ? "将当前 LUT 应用到整段视频，保留原尺寸与帧率。":"保存当前使用的 3D LUT，来源为\(current.table?.source.rawValue ?? "")。"
            guard p.runModal() == .OK,let chosen=p.url else{return}
            target=Self.available(chosen)
            userDefaults.set(target.deletingLastPathComponent().path,forKey:"exportdir")
        }
        start(items:items,to:target,asBatch:all,video:video,preset:codec)
    }
    func start(items:[Entry],to target:URL,asBatch:Bool,video:Bool,preset:Preset){
        let job=ExportJob(); task=job;stopping=false
        saved=nil;operation=video ? "正在导出套色视频":"正在导出 LUT";progress=0
        DispatchQueue.global(qos:.userInitiated).async { [weak self] in
            let token=ProcessInfo.processInfo.beginActivity(options:[.userInitiated,.idleSystemSleepDisabled],reason:"导出 LUT 与套色视频")
            defer{ProcessInfo.processInfo.endActivity(token)}
            var results=[URL](), errors=[String]()
            for (i,item) in items.enumerated() {
                guard let lut=item.table,!job.cancelled else{break}
                let file:URL
                if asBatch {
                    let name=Self.suggested(item,video:video,preset:preset)
                    let key=video ? name:item.id.deletingPathExtension().lastPathComponent+"_"+name
                    file=Self.available(target.appendingPathComponent(key))
                } else {file=target}
                let label=(video ? "正在套色  ":"正在保存 LUT  ")+(asBatch ? "\(i+1) / \(items.count) · ":"")+item.clip.title
                DispatchQueue.main.async {[weak self] in self?.operation=label}
                do {
                    if video {
                        try ExportJob.runOne(parent:job,clip:item.clip,lut:lut,preset:preset,to:file) { part in
                            DispatchQueue.main.async {[weak self] in self?.progress=(Double(i)+part)/Double(items.count)}
                        }
                    }else{
                        try Self.saveCube(lut,to:file)
                    }
                    results.append(file)
                }catch is CancellationError {break}
                catch {errors.append(item.clip.title+"  "+error.localizedDescription)}
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else{return}
                self.progress=nil;self.operation=nil;self.task=nil;self.stopping=false
                if let first=results.first {
                    self.saved=SaveInfo(message:asBatch ? "已导出 \(results.count) 个文件" : "已保存  \(first.lastPathComponent)",path:asBatch ? target:first)
                }
                if !errors.isEmpty {self.alert("未能完成全部导出",errors.prefix(6).joined(separator:"\n"))}
            }
        }
    }
    static func saveCube(_ lut:LUT,to file:URL)throws {
        let temp=file.deletingLastPathComponent().appendingPathComponent(".\(UUID().uuidString).cube")
        defer{try? FileManager.default.removeItem(at:temp)}
        try lut.bytes.write(to:temp,options:.withoutOverwriting)
        guard let read=try? LUT.file(temp),read.n==lut.n,read.rgba==lut.rgba else{throw InfoError("色表数据校验失败。")}
        try FileManager.default.moveItem(at:temp,to:file)
    }
    func cancel(){stopping=true;task?.cancel()}
    func reveal(_ url:URL) {
        if url.hasDirectoryPath {NSWorkspace.shared.open(url)}
        else {NSWorkspace.shared.activateFileViewerSelecting([url])}
    }
}
extension Session {
    func searchAll(){
        guard let current=active,!busy else{return}
        let job=ExportJob()
        task=job;progress=0;operation="正在查找内嵌色表  "+current.clip.title
        DispatchQueue.global(qos:.userInitiated).async { [weak self] in
            let result=Result{try Inspector(current.id).deep(reference:current.clip.findings.reference,job:job){p in
                DispatchQueue.main.async {[weak self] in self?.progress=p}
            }}
            DispatchQueue.main.async {[weak self] in
                guard let self else{return}
                self.task=nil;self.progress=nil;self.operation=nil;self.stopping=false
                guard !job.cancelled else{return}
                switch result {
                case .success(let lut):
                    if let lut {self.clips[self.selected].discovered=lut;self.automatic()}
                    else{self.alert("没有找到完整的内嵌色表",current.table != nil ? "已扫描整段视频。仍可使用同名匹配的 LUT，导出前请核对预览。" : "已扫描整段视频。请从相机卡的 M4ROOT/GENERAL/LUT 文件夹或本机选择对应的 .cube 文件。")}
                case .failure(let error):self.alert("未完成查找",error.localizedDescription)
                }
            }
        }
    }
}
