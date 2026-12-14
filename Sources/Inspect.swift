import Foundation
import CoreImage

struct InfoError: LocalizedError {
    let text: String
    init(_ message: String) { text = message }
    var errorDescription: String? { text }
}
enum Origin: String {
    case embedded = "视频内嵌"
    case card = "卡内同名匹配"
    case local = "本机同名匹配"
    case manual = "手动选择"
}
struct LUT {
    let name: String, source: Origin, url: URL?
    let bytes: Data, rgba: Data, n: Int
    let low, high: SIMD3<Float>
    static let marker = Data("LUT_3D_SIZE".utf8)
    static let maxBytes = 64 * 1024 * 1024
    init?(data: Data, name: String, origin: Origin, file: URL? = nil) {
        guard data.count <= Self.maxBytes, let idx = data.range(of:Self.marker)?.lowerBound else { return nil }
        var cube = CubeInfo()
        let ok = data.withUnsafeBytes { (p: UnsafeRawBufferPointer) in
            decode_cube(p.bindMemory(to:UInt8.self).baseAddress,p.count,idx-data.startIndex,origin == .embedded ? 0 : 1,&cube)
        }
        guard ok != 0, let values = cube.values else { return nil }
        self.name = name; self.source = origin; self.url = file
        let n = Int(cube.size)
        self.n = n
        rgba = Data(bytesNoCopy: values, count:n*n*n*16, deallocator:.free)
        bytes = data.subdata(in:(data.startIndex+cube.begin)..<(data.startIndex+cube.end))
        low = SIMD3(cube.low.0,cube.low.1,cube.low.2)
        high = SIMD3(cube.high.0,cube.high.1,cube.high.2)
    }
    static func file(_ input: URL, _ origin: Origin = .manual) throws -> LUT {
        let attrs = try input.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey])
        guard input.pathExtension.lowercased()=="cube",attrs.isRegularFile==true,(attrs.fileSize ?? Int.max)<=maxBytes,
              let table = LUT(data:try Data(contentsOf:input),name:input.lastPathComponent,origin:origin,file:input) else {
            throw InfoError("请选用完整的 3D CUBE 文件。支持 2–128 点，文件最大 64 MB。")
        }
        return table
    }
    func apply(_ image: CIImage) -> CIImage {
        var base = image
        if low != .zero || high != SIMD3<Float>(repeating:1) {
            let gain = SIMD3<Float>(repeating:1) / (high-low)
            let bias = -low * gain
            base = base.applyingFilter("CIColorMatrix",parameters:[
                "inputRVector":CIVector(x:CGFloat(gain.x),y:0,z:0,w:0),
                "inputGVector":CIVector(x:0,y:CGFloat(gain.y),z:0,w:0),
                "inputBVector":CIVector(x:0,y:0,z:CGFloat(gain.z),w:0),
                "inputBiasVector":CIVector(x:CGFloat(bias.x),y:CGFloat(bias.y),z:CGFloat(bias.z),w:0)])
        }
        return base.applyingFilter("CIColorCube",parameters:["inputCubeDimension":n,"inputCubeData":rgba])
    }
}

private let MB=1024*1024
private func textMatch(_ pattern: String, _ text: String) -> String? {
    guard let exp = try? NSRegularExpression(pattern:pattern,options:.caseInsensitive),
          let m = exp.firstMatch(in:text,range:NSRange(text.startIndex...,in:text)),
          m.numberOfRanges>=2, let r=Range(m.range(at:1),in:text) else { return nil }
    return String(text[r])
}
private func cleanName(_ input:String?) -> String? {
    guard let s=input?.trimmingCharacters(in:.whitespacesAndNewlines),
          s.lowercased().hasSuffix(".cube"),s.utf8.count<=190,s.count>5,!s.hasPrefix("."),
          s.rangeOfCharacter(from:CharacterSet(charactersIn:"/:\\").union(.controlCharacters))==nil else {return nil}
    return s
}
private struct Cursor {
    var data: Data
    var i: Int = 0
    mutating func next(_ width:Int) -> Int? {
        guard (0...8).contains(width),i+width<=data.count else{return nil}
        var v:UInt64=0
        for _ in 0..<width {v=v<<8|UInt64(data[i]); i+=1}
        return Int(exactly:v)
    }
}
private struct Box {
    var type:String, payload:Int, end:Int
    var size:Int { end-payload }
}
struct Findings {
    var camera:String?, gamma:String?, gamut:String?, reference:String?
    var lut:LUT?
    var warning:String?
    var refs:[String]=[]
    var isLog:Bool {gamma?.lowercased().contains("log") == true}
    var profile:String {
        if gamma?.lowercased().contains("s-log3")==true {
            return "S-Log3" + (gamut?.lowercased().contains("cine")==true ? " / S-Gamut3.Cine" : (gamut?.lowercased()=="s-gamut3" ? " / S-Gamut3" : ""))
        }
        if gamma?.lowercased()=="rec709" && gamut?.lowercased()=="rec709" { return "Rec. 709" }
        return [gamma,gamut].compactMap{$0}.joined(separator:" / ")
    }
}
final class Inspector {
    let video:URL
    private let file:FileHandle, size:Int
    private var result=Findings()
    private var embedded:Data?
    private var sawInvalid=false
    private var candidates=[String]()
    private var boxBudget=24000
    private var scanBudget=112*MB
    private var attempts=96
    private let tableCap=24*MB
    init(_ url:URL) throws {
        video=url
        file=try FileHandle(forReadingFrom:url)
        size=try Int(file.seekToEnd())
    }
    deinit {try? file.close()}
    private func read(_ start:Int, _ length:Int)->Data {
        guard start>=0, start<=size, length>0,length<=64*MB, length<=size-start else{return Data()}
        do {
            try file.seek(toOffset:UInt64(start))
            return try file.read(upToCount:length) ?? Data()
        }catch{return Data()}
    }
    private func boxes(_ start:Int, _ end:Int) -> [Box] {
        var p=start, found=[Box]()
        while p<=end-8 && boxBudget>0 {
            boxBudget-=1
            var c=Cursor(data:read(p,min(16,end-p)))
            guard let n=c.next(4), c.data.count>=8 else {break}
            let type=String(decoding:c.data[4..<8],as:UTF8.self)
            c.i=8
            guard let len = (n==1 ? c.next(8) : (n==0 ? end-p : n)), len>=c.i, len<=end-p else{break}
            found.append(Box(type:type,payload:p+c.i,end:p+len))
            p+=len
        }
        return found
    }
    private func parseXML(_ d:Data) {
        let text=String(decoding:d.prefix(2*MB),as:UTF8.self)
        result.camera=result.camera ?? textMatch(#"<Device\b[^>]*\bmodelName="([^"]{1,90})""#,text)
        result.gamma=result.gamma ?? textMatch(#"name="CaptureGammaEquation"\s+value="([^"]{1,48})""#,text)
        result.gamut=result.gamut ?? textMatch(#"name="CaptureColorPrimaries"\s+value="([^"]{1,48})""#,text)
        if let name=cleanName(textMatch(#"["'/\\>]\s*([^<>"/\\'\n\r]{1,150}\.cube)\s*["'<]"#,text)) { add(name) }
    }
    private func add(_ s:String) {
        if !candidates.contains(s) && candidates.count<12 {candidates.append(s)}
    }
    private func readNames(_ d:Data) {
        // Sony real-time camera metadata carries a short, zero-padded filename.
        for tag in [0x13,0x09] {
            let key=Data([0xe1,UInt8(tag),0])
            var start=0
            for _ in 0..<8 {
                guard let r=d.range(of:key,in:start..<d.count), r.upperBound<d.count else{break}
                start=r.upperBound
                let len=Int(d[start]); start+=1
                if len>=6,len<=192,start+len<=d.count,
                   let name=cleanName(String(bytes:d[start..<(start+len)].prefix(while:{$0 != 0}),encoding:.utf8)){add(name)}
            }
        }
        if candidates.isEmpty {
            for pattern in [".cube",".CUBE",".Cube"] {
                guard let r=d.range(of:Data(pattern.utf8)) else {continue}
                var p=r.lowerBound
                while p>0,r.lowerBound-p<120 {
                    let c=d[p-1]
                    guard c>=32,c<=126,![34,39,47,58,60,62,63,92].contains(c) else {break}
                    p-=1
                }
                if let s=cleanName(String(bytes:d[p..<r.upperBound],encoding:.utf8)){add(s)}
            }
        }
    }
    private func table(_ d:Data) ->Bool {
        guard d.range(of:LUT.marker) != nil else{return false}
        if let lut=LUT(data:d,name:"LUT.cube",origin:.embedded){ embedded=lut.bytes;return true }
        sawInvalid=true
        return false
    }
    private func compressed(_ d:Data, _ offset:Int, raw:Bool=false) ->Bool {
        guard offset>=0,offset<d.count,attempts>0 else{return false}
        attempts-=1
        let dst=UnsafeMutablePointer<UInt8>.allocate(capacity:tableCap)
        defer{dst.deallocate()}
        let n=d.withUnsafeBytes{(p:UnsafeRawBufferPointer)->Int in
            unpack_table(p.bindMemory(to:UInt8.self).baseAddress!.advanced(by:offset),p.count-offset,dst,tableCap,raw ? 1:0)
        }
        return n>0 && table(Data(bytes:dst,count:n))
    }
    private func inspect(_ d:Data, unpack:Bool=true, names:Bool=true) {
        guard !d.isEmpty,scanBudget>0,embedded==nil else{return}
        scanBudget-=d.count
        if names {readNames(d)}
        if table(d){return}
        guard unpack else{return}
        if d.range(of:Data("TFVUXzNEX1NJWkU".utf8)) != nil || d.range(of:Data("LjAwMDAwM".utf8)) != nil || d.range(of:Data("YmFzZTY0".utf8)) != nil || d.range(of:Data("base64".utf8)) != nil {
            let bytes=[UInt8](d)
            var start=0,count=0
            for i in 0...bytes.count {
                let b=i<bytes.count ? bytes[i] : 0
                if (65...90).contains(b)||(97...122).contains(b)||(48...57).contains(b)||[43,47,61,10,13].contains(b) { continue }
                if i-start>160,count<8 {
                    count+=1
                    if let x=Data(base64Encoded:Data(bytes[start..<i]),options:.ignoreUnknownCharacters),table(x){return}
                }
                start=i+1
            }
        }
        for key in [Data([0x1f,0x8b,8]),Data([80,75,3,4]),Data([0x78,0x9c]),Data([0x78,0xda]),Data([0x78,0x01]),Data([0x78,0x5e])] {
            var i=0
            for _ in 0..<12 {
                guard attempts>0,let r=d.range(of:key,in:i..<d.count) else{break}
                let p=r.lowerBound
                i=r.upperBound
                if key.count==4 {
                    if p+30<=d.count,d[p+8]==8,d[p+9]==0 {
                        let extra=Int(d[p+26])+256*Int(d[p+27])+Int(d[p+28])+256*Int(d[p+29])
                        if compressed(d,p+30+extra,raw:true){return}
                    }
                }else if compressed(d,p){return}
            }
        }
    }
    // ISO BMFF item locations may be relative to the file or to the idat body.
    private func locations(_ b:Box, _ idat:Box?) {
        var c=Cursor(data:read(b.payload,min(b.size,MB)))
        guard let v=c.next(1),v<=2,c.next(3) != nil,let a=c.next(1),let m=c.next(1),
              let items=c.next(v==2 ? 4:2),items<512 else{return}
        for _ in 0..<items {
            guard c.next(v==2 ? 4:2) != nil,let method=(v>0 ? c.next(2):0),let ref=c.next(2),
                  let base=c.next(m>>4),let count=c.next(2),count<=1024 else{return}
            var bytes=Data()
            for _ in 0..<count {
                guard c.next(v>0 ? m&15:0) != nil,let offset=c.next(a>>4),let length=c.next(a&15) else {return}
                let mode=method&15
                let begin=mode==1 ? idat?.payload : 0
                let limit=mode==1 ? idat?.end : size
                guard ref==0,mode<2,let begin=begin,let limit=limit,base<=limit-begin,offset<=limit-begin-base,
                      length<=limit-begin-base-offset,length<=tableCap-bytes.count,scanBudget>0 else {return}
                bytes.append(read(begin+base+offset,length))
            }
            if bytes.count>64 {inspect(bytes)}
            if embedded != nil {return}
        }
    }
    private func visit(_ list:[Box],level:Int=0) {
        guard level<8 else{return}
        for b in list where b.type=="trak" {
            let children=boxes(b.payload,b.end)
            if let mdia=children.first(where:{$0.type=="mdia"}),
               let minf=boxes(mdia.payload,mdia.end).first(where:{$0.type=="minf"}),
               let stbl=boxes(minf.payload,minf.end).first(where:{$0.type=="stbl"}) {
                let st=boxes(stbl.payload,stbl.end)
                if let desc=st.first(where:{$0.type=="stsd"}),read(desc.payload,min(desc.size,256)).range(of:Data("rtmd".utf8)) != nil,
                   let chunks=st.first(where:{$0.type=="stco"||$0.type=="co64"}) {
                    let w=chunks.type=="co64" ? 8:4
                    var count=Cursor(data:read(chunks.payload+4,4))
                    if let n=count.next(4), n>0, n<=(chunks.size-8)/w {
                        for index in [0,n/2,n-1] {
                            var ptr=Cursor(data:read(chunks.payload+8+index*w,w))
                            if let loc=ptr.next(w),loc<size { readNames(read(loc,min(65536,size-loc))) }
                        }
                    }
                }
            }
        }
        for b in list {
            switch b.type {
            case "moov","udta","trak": visit(boxes(b.payload,b.end),level:level+1)
            case "meta":
                let contents=boxes(b.payload+4,b.end)
                for child in contents where child.type=="xml " { parseXML(read(child.payload,min(2*MB,child.size))) }
                if let item=contents.first(where:{$0.type=="iinf"}) {readNames(read(item.payload,min(MB,item.size)))}
                if let loc=contents.first(where:{$0.type=="iloc"}) { locations(loc,contents.first(where:{$0.type=="idat"})) }
                if b.size<=tableCap {inspect(read(b.payload,b.size))}
                else {visit(contents,level:level+1)}
            case "uuid","idat","free","wide","skip","luts","LUT ","lut ","xml ","ilst","nrtm":
                if b.size<=tableCap, scanBudget>0 {inspect(read(b.payload,b.size),unpack:b.type != "free" || b.size>8192)}
            default:
                if b.type != "mdat",b.size>32000,b.size<=tableCap,scanBudget>0 {inspect(read(b.payload,b.size))}
            }
        }
    }
    func lookup(_ name:String,library:URL?) -> (LUT?,Bool) {
        let fm=FileManager.default, parent=video.deletingLastPathComponent()
        var dirs=[(URL,Origin)]()
        func addDir(_ dir:URL,_ type:Origin) {
            if !dirs.contains(where:{$0.0==dir}) {dirs.append((dir,type))}
        }
        var node=parent
        for _ in 0..<5 {
            if ["M4ROOT","XDROOT"].contains(node.lastPathComponent.uppercased()) {
                for suffix in ["GENERAL/LUT","General/LUT","General/Sony/LUT"] {
                    addDir(node.appendingPathComponent(suffix),.card)
                }
                addDir(node.deletingLastPathComponent().appendingPathComponent("SONY/PRO/LUT"),.card)
                break
            }
            if node.path=="/"{break}
            node=node.deletingLastPathComponent()
        }
        addDir(parent,.local)
        for suffix in ["LUT","LUTs","GENERAL/LUT","M4ROOT/GENERAL/LUT","PRIVATE/M4ROOT/GENERAL/LUT"] {addDir(parent.appendingPathComponent(suffix),.local)}
        addDir(parent.deletingLastPathComponent().appendingPathComponent("GENERAL/LUT"),.card)
        if let library {addDir(library,.local)}
        let cine=result.gamut?.lowercased() != "s-gamut3"
        let groups=cine ? ["sgamut3cine-slog3","sgamut3-slog3"]:["sgamut3-slog3","sgamut3cine-slog3"]
        let local=fm.homeDirectoryForCurrentUser.appendingPathComponent("Documents/Sony/Catalyst/Color/Looks")
        let stock=URL(fileURLWithPath:"/Applications/Catalyst Prepare V3.app/Contents/Resources/ColorManagement/Looks")
        addDir(local,.local)
        for folder in groups { addDir(local.appendingPathComponent(folder),.local) }
        for folder in groups.prefix(1) { addDir(stock.appendingPathComponent(folder),.local) }
        // Also allow a folder of looks stored next to a clip.
        if let nearby=try? fm.contentsOfDirectory(at:parent,includingPropertiesForKeys:[.isDirectoryKey],options:[.skipsHiddenFiles]) {
            for url in nearby.prefix(240) where url.lastPathComponent.lowercased().contains("lut") && url.hasDirectoryPath {
                addDir(url,.local)
            }
        }
        var matches=[LUT]()
        for (dir,origin) in dirs {
            var path=dir.appendingPathComponent(name)
            if !fm.fileExists(atPath:path.path) {
                if origin != .card && library != dir {continue}
                guard let n=(try? fm.contentsOfDirectory(atPath:dir.path))?.first(where:{$0.caseInsensitiveCompare(name) == .orderedSame}) else{continue}
                path=dir.appendingPathComponent(n)
            }
            if let lut=try? LUT.file(path,origin) {
                if origin == .card {return (lut,false)}
                if matches.isEmpty { matches.append(lut) }
                else if matches.first?.bytes != lut.bytes {return (nil,true)}
            }
        }
        return (matches.first,false)
    }
    func run(library:URL?=nil,local:Bool=true)->Findings {
        let top=boxes(0,size)
        visit(top)
        if embedded==nil {
            let start=top.first(where:{$0.type=="mdat"})?.payload ?? 0
            let n=min(4*MB,size-start)
            inspect(read(start,n),unpack:false)
            if size>start+n {inspect(read(max(start+n,size-4*MB),min(size-start-n,4*MB)),unpack:false)}
        }
        if candidates.isEmpty || result.gamma==nil {
            let base=video.deletingPathExtension()
            for ext in ["M01.XML",".XML",".xml"] {
                let u=URL(fileURLWithPath:base.path+ext)
                if let l=try? u.resourceValues(forKeys:[.fileSizeKey]).fileSize,l<2*MB,let data=try? Data(contentsOf:u) {parseXML(data);break}
            }
        }
        result.refs=candidates
        result.reference=candidates.first
        if let embedded {
            let name=candidates.first ?? (video.deletingPathExtension().lastPathComponent+"_LUT.cube")
            result.lut=LUT(data:embedded,name:name,origin:.embedded)
        } else if candidates.count>1 {
            result.warning="检测到多个 LUT 名称。请手动选择要使用的 .cube 文件。"
        } else if let name=candidates.first,local {
            let (match,conflict)=lookup(name,library:library)
            result.lut=match
            if conflict{result.warning="找到内容不同的同名文件，请手动选择正确的 LUT。"}
        }
        if result.lut==nil && result.warning==nil && sawInvalid {
            result.warning="发现 LUT 标记，色表不完整或格式暂不支持。请手动选择 .cube。"
        }
        return result
    }
}

extension Inspector {
    // Optional full-file pass. Skip over the bulk of video data during normal imports.
    func deep(reference:String?,job:ExportJob,progress:(Double)->Void)throws ->LUT? {
        let markers=[LUT.marker,Data([0x1f,0x8b,8]),Data([80,75,3,4])]
        var pos=0,last=Date.distantPast
        while pos<size {
            if job.cancelled{throw CancellationError()}
            let block=read(pos,min(8*MB+16,size-pos))
            if block.isEmpty {throw InfoError("无法继续读取原片，请检查连接。")}
            for (idx,key) in markers.enumerated() {
                var offset=0
                while let loc=block.range(of:key,in:offset..<block.count) {
                    if job.cancelled{throw CancellationError()}
                    let mark=pos+loc.lowerBound
                    offset=loc.upperBound
                    if idx==0 {
                        let base=max(0,mark-65536)
                        let data=read(base,min(32*MB,size-base))
                        if let lut=LUT(data:data,name:reference ?? video.deletingPathExtension().lastPathComponent+"_LUT.cube",origin:.embedded) {return lut}
                    } else if attempts>0 {
                        let header=read(mark,min(30,size-mark))
                        if header.count<30 {continue}
                        if idx==1 {
                            if header[3]>=32 {continue}
                            _=compressed(read(mark,min(12*MB,size-mark)),0)
                        } else if header[8]==8 && header[9]==0 {
                            let extra=Int(header[26])+256*Int(header[27])+Int(header[28])+256*Int(header[29])
                            _=compressed(read(mark,min(12*MB,size-mark)),30+extra,raw:true)
                        }
                        if let data=embedded {
                            return LUT(data:data,name:reference ?? video.deletingPathExtension().lastPathComponent+"_LUT.cube",origin:.embedded)
                        }
                    }
                }
            }
            pos+=8*MB
            if -last.timeIntervalSinceNow>0.09{progress(min(Double(pos)/Double(size),1));last=Date()}
        }
        return nil
    }
}
