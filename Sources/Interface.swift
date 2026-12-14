import AppKit
import SwiftUI
import UniformTypeIdentifiers

extension Color {
    init(rgb:Int){ self.init(.sRGB,red:Double((rgb>>16)&255)/255,green:Double((rgb>>8)&255)/255,blue:Double(rgb&255)/255,opacity:1) }
    static let canvas=Color(rgb:0x131518)
    static let deep=Color(rgb:0x101114)
    static let panel=Color(rgb:0x1b1d21)
    static let row=Color(rgb:0x292c30)
    static let hair=Color.white.opacity(0.095)
    static let ink=Color(rgb:0xf4f6f7)
    static let subtle=Color(rgb:0xa6acb6)
    static let dim=Color(rgb:0x939aa5)
    static let minty=Color(rgb:0x81e4c9)
    static let peach=Color(rgb:0xffc386)
}
private struct Rule:View {var body:some View{Color.hair.frame(height:1)}}
private struct ActionStyle:ButtonStyle {
    var fill:Bool=false
    var large:Bool=false
    var grow:Bool=false
    func makeBody(configuration:Configuration)->some View {
        ActionBody(configuration:configuration,fill:fill,large:large,grow:grow)
    }
    struct ActionBody:View {
        @Environment(\.isEnabled) var enabled
        @UIState private var hover=false
        let configuration:ButtonStyleConfiguration
        let fill:Bool,large:Bool,grow:Bool
        var body:some View {
            configuration.label.font(.system(size:large ? 14:13,weight:.semibold)).lineLimit(1)
                .padding(.horizontal,large ? 21:13).frame(maxWidth:grow ? .infinity:nil)
                .frame(height:large ? 42:33)
                .foregroundStyle(fill ? Color(rgb:0x0c2821):.ink)
                .background(fill ? Color.minty:Color.row,in:RoundedRectangle(cornerRadius:large ? 11:8,style:.continuous))
                .overlay(RoundedRectangle(cornerRadius:large ? 11:8,style:.continuous).stroke(fill ? .clear:Color.hair,lineWidth:1))
                .brightness(configuration.isPressed ? -0.075:hover ? 0.05:0)
                .opacity(enabled ? 1:0.37)
                .contentShape(Rectangle()).onHover{hover=$0}
        }
    }
}
private struct Mini:ButtonStyle {
    func makeBody(configuration:Configuration) -> some View {
        configuration.label.font(.system(size:13,weight:.medium))
            .frame(width:29,height:29)
            .foregroundStyle(configuration.isPressed ? Color.minty:Color.subtle)
            .background(Color.white.opacity(configuration.isPressed ? 0.10:0.04),in:RoundedRectangle(cornerRadius:7))
            .contentShape(Rectangle())
    }
}
private struct Mark:View {
    var size:CGFloat
    var body:some View {
        if let im=NSImage(named:"Mark") {
            Image(nsImage:im).resizable().interpolation(.high).frame(width:size,height:size)
        }else{Image(systemName:"square.3.layers.3d").font(.system(size:size*0.7)).foregroundStyle(Color.minty)}
    }
}
private struct Top:View {
    @ObservedObject var s:Session
    var body:some View {
        HStack(spacing:11){
            Mark(size:27)
            Text("映色").font(.system(size:17,weight:.semibold)).tracking(0.6)
            Rectangle().fill(Color.hair).frame(width:1,height:14)
            Text("LUT 导出").font(.system(size:13,weight:.medium)).foregroundStyle(Color.subtle)
            Spacer()
            if s.clips.count>1 {
                Menu {
                    Button("批量导出套色视频…"){s.export(video:true,all:true)}
                    Button("批量导出 .cube…"){s.export(video:false,all:true)}
                    Divider()
                    Text("可导出 \(s.ready) / \(s.clips.count) 段")
                }label:{Label("批量导出",systemImage:"square.stack.3d.up")}
                .menuStyle(.borderlessButton).fixedSize().disabled(s.ready==0)
            }
            if s.active != nil {
                Button(action:s.chooseVideos){Label("添加视频",systemImage:"plus")}.buttonStyle(ActionStyle()).keyboardShortcut("o",modifiers:.command)
            }
            Button{ s.help=true }label:{Image(systemName:"questionmark.circle").font(.system(size:17)).frame(width:28,height:32)}
                .buttonStyle(.plain).foregroundStyle(Color.subtle).help("拍摄设置与使用说明")
        }.padding(.leading,86).padding(.trailing,18).frame(height:58)
    }
}
private struct Hero:View {
    var body:some View {
        ZStack{
            RadialGradient(colors:[Color(rgb:0x91efea).opacity(0.105),.clear],center:.center,startRadius:8,endRadius:125).frame(width:280,height:240).offset(y:-17)
            RadialGradient(colors:[Color(rgb:0x825af8).opacity(0.16),.clear],center:.center,startRadius:5,endRadius:114).frame(width:270,height:230).offset(y:29)
            Canvas { ctx,size in
                let cx=size.width/2,cy=size.height/2
                for i in -26...26 {
                    for j in -8...8 {
                        let x=CGFloat(i)*13, y=CGFloat(j)*13
                        let d=sqrt(pow(x/352,2)+pow(y/126,2))
                        if d>=1 || (abs(x)<65 && abs(y)<58) {continue}
                        let r:CGFloat=0.9
                        let loc=CGRect(x:cx+x-r,y:cy+y-r,width:2*r,height:2*r)
                        ctx.fill(Path(ellipseIn:loc),with:.color(Color.subtle.opacity(0.38*(1-d))))
                    }
                }
            }.frame(maxWidth:710).frame(height:205)
            Mark(size:147).shadow(color:Color.black.opacity(0.35),radius:10,y:10)
        }.frame(height:158).allowsHitTesting(false)
    }
}
private struct Welcome:View {
    @ObservedObject var s:Session
    var body:some View {
        VStack(spacing:0) {
            Spacer(minLength:9)
            Hero()
            Text("拖入相机原片").font(.system(size:27,weight:.semibold)).tracking(0.4).padding(.top,21)
            Text("自动识别拍摄时的 LUT，导出套色视频或独立的 .cube 文件")
                .font(.system(size:14)).foregroundStyle(Color.subtle).padding(.top,11).multilineTextAlignment(.center)
            Button(action:s.chooseVideos){
                HStack(spacing:9){
                    Image(systemName:"folder.badge.plus")
                    Text("选择视频")
                    Text("⌘O").font(.system(size:12,weight:.medium)).opacity(0.68).padding(.leading,7)
                }
            }.buttonStyle(ActionStyle(fill:true,large:true)).keyboardShortcut("o",modifiers:.command).padding(.top,27)
            Text("Sony XAVC S / HS / S-I   ·   MP4、MOV   ·   支持多选")
                .font(.system(size:12)).foregroundStyle(Color.dim).padding(.top,17)
            Spacer(minLength:16)
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
        .background(LinearGradient(colors:[Color(rgb:0x1c1f24),Color(rgb:0x191b1f)],startPoint:.top,endPoint:.bottom))
        .clipShape(RoundedRectangle(cornerRadius:19,style:.continuous))
        .overlay(RoundedRectangle(cornerRadius:19,style:.continuous)
            .strokeBorder(Color(rgb:0x474b54),style:StrokeStyle(lineWidth:1.25,dash:[6,6])))
        .padding(.horizontal,24).padding(.top,11).padding(.bottom,4)
    }
}
private struct Selection:View {
    @ObservedObject var s:Session
    let item:Entry
    var body:some View {
        HStack(spacing:10) {
            Image(systemName:"film").foregroundStyle(Color.minty)
            if s.clips.count>1 {
                Menu {
                    ForEach(Array(s.clips.enumerated()),id:\.element.id){i,entry in
                        Button{ s.select(i) }label:{
                            Label(entry.clip.title + (entry.table==nil ? "  ·  缺少 LUT":""),systemImage:i==s.selected ? "checkmark":"film")
                        }
                    }
                }label:{Text(item.clip.title).font(.system(size:15,weight:.semibold)).lineLimit(1).truncationMode(.middle)}
                    .menuStyle(.borderlessButton).fixedSize(horizontal:false,vertical:true).frame(maxWidth:315,alignment:.leading)
            } else{
                Text(item.clip.title).font(.system(size:15,weight:.semibold)).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength:0)
            if s.clips.count>1 {
                Button{s.select((s.selected+s.clips.count-1)%s.clips.count)}label:{Image(systemName:"chevron.left")}.buttonStyle(Mini()).help("上一段")
                Text("\(s.selected+1) / \(s.clips.count)").monospacedDigit().font(.system(size:12)).foregroundStyle(Color.subtle)
                Button{s.select((s.selected+1)%s.clips.count)} label:{Image(systemName:"chevron.right")}.buttonStyle(Mini()).help("下一段")
            }
            Button{s.reveal(item.id)}label:{Image(systemName:"folder")}.buttonStyle(Mini()).help("在访达中显示原片")
            Button{s.remove()} label:{Image(systemName:"xmark")}.buttonStyle(Mini()).help("从列表移除，不会删除原片")
        }.help(item.id.path)
    }
}
private struct Comparison:View {
    @ObservedObject var s:Session
    var first:CGImage
    func photo(_ cg:CGImage)->some View {
        Image(decorative:cg,scale:1).resizable().interpolation(.high)
    }
    func badge(_ title:String)->some View {
        Text(title).font(.system(size:11,weight:.medium)).foregroundStyle(.white)
            .padding(.horizontal,9).padding(.vertical,5)
            .background(Color.black.opacity(0.62),in:RoundedRectangle(cornerRadius:6))
    }
    var body:some View {
        GeometryReader { proxy in
            let w=proxy.size.width, h=proxy.size.height
            let x=w*CGFloat(s.split)
            ZStack(alignment:.leading) {
                photo(first).frame(width:w,height:h)
                if let second=s.after,s.mode != .raw {
                    photo(second).frame(width:w,height:h).mask(
                        Rectangle().frame(width:s.mode == .split ? w-x:w,height:h).frame(width:w,alignment:.trailing)
                    )
                    if s.mode == .split {
                        ZStack {
                            Color.white.frame(width:1.5,height:h)
                            Image(systemName:"chevron.left.chevron.right").font(.system(size:10,weight:.heavy)).foregroundStyle(Color.black)
                                .frame(width:29,height:29).background(.white,in:Circle())
                        }.shadow(color:.black.opacity(0.4),radius:3,y:1)
                            .position(x:x,y:h/2)
                        HStack{
                            if x>62 {badge("原片")}
                            Spacer()
                            if w-x>62 {badge("套色")}
                        }.padding(12).frame(width:w,height:h,alignment:.top)
                    }
                }
            }.frame(width:w,height:h).contentShape(Rectangle()).clipped()
                .gesture(DragGesture(minimumDistance:0).onChanged {event in
                    if s.mode == .split { s.split=max(0,min(1,Double(event.location.x/max(w,1)))) }
                })
        }.aspectRatio(CGFloat(first.width)/CGFloat(first.height),contentMode:.fit)
    }
}
private struct Preview:View {
    @ObservedObject var s:Session
    let item:Entry
    var body:some View {
        VStack(spacing:15) {
            Selection(s:s,item:item)
            ZStack {
                Color(rgb:0x090a0b)
                if let img=s.before {Comparison(s:s,first:img)}
                else if let error=s.frameError {
                    VStack(spacing:9){Image(systemName:"film.stack").font(.title2);Text("预览暂不可用").bold();Text(error).font(.caption).multilineTextAlignment(.center)}
                        .foregroundStyle(Color.subtle).padding()
                }
                if s.loadingFrame{
                    ProgressView().controlSize(.small).padding(11)
                        .background(.black.opacity(0.65),in:Circle()).padding(9)
                        .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:s.before==nil ? .center:.bottomTrailing)
                }
            }.clipShape(RoundedRectangle(cornerRadius:11))
                .overlay(RoundedRectangle(cornerRadius:11).strokeBorder(Color.hair))
            HStack(spacing:12){
                Text(clockText(s.time)).foregroundStyle(Color.ink)
                Slider(value:$s.time,in:0...max(item.clip.duration-1/item.clip.fps,0.01),onEditingChanged:{ b in if !b{s.refresh()} })
                    .controlSize(.small).tint(Color.minty).help("拖动选择预览时间，松开后更新画面")
                Text(clockText(item.clip.duration)).foregroundStyle(Color.subtle)
            }.font(.system(size:12,weight:.medium,design:.monospaced)).padding(.horizontal,1)
            HStack(spacing:2) {
                ForEach(CompareMode.allCases,id:\.self) {m in
                    Button{s.mode=m}label:{
                        HStack(spacing:6){
                            if m == .split{Image(systemName:"rectangle.split.2x1")}
                            Text(m.rawValue)
                        }.font(.system(size:12,weight:.medium)).frame(width:80,height:28)
                            .foregroundStyle(m==s.mode ? Color.ink:Color.subtle)
                            .background(m==s.mode ? Color(rgb:0x383c42) : .clear,in:RoundedRectangle(cornerRadius:7))
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain).disabled(m != .raw && item.table==nil)
                }
            }.padding(3).background(Color.deep,in:RoundedRectangle(cornerRadius:9))
            .overlay(RoundedRectangle(cornerRadius:9).stroke(Color.hair))
            .help("选择对比后，左右拖动画面中的分界线")
        }.padding(.horizontal,22).padding(.bottom,18).padding(.top,15)
    }
}

private struct Properties:View {
    @ObservedObject var s:Session
    let item:Entry
    var clip:Clip {item.clip}
    var details:Findings {clip.findings}
    var lut:LUT? {item.table}
    var matched:Bool {lut?.source == .local || lut?.source == .card}
    var stateColor:Color {matched || lut==nil ? .peach:.minty}
    var description:String {
        if let t=lut {
            switch t.source {
            case .embedded: return "从视频中读取了完整的 \(t.n) 点色表。"
            case .manual: return "使用你选择的 \(t.n) 点色表。"
            default: return "按文件名匹配 · \(t.n) 点，请核对预览效果。"
            }
        }
        if let warn=details.warning{return warn}
        return details.reference==nil ? "未找到可读取的内嵌色表。可选择自己的 .cube 文件。":"只读到 LUT 名称，未找到同名文件。请手动选择。"
    }
    func prop(_ name:String,_ value:String)->some View {
        HStack(spacing:6) {
            Text(name).foregroundStyle(Color.dim)
            Spacer(minLength:4)
            Text(value).foregroundStyle(Color.ink).lineLimit(1).truncationMode(.middle).help(value)
        }.font(.system(size:12.5))
    }
    var body:some View {
        GeometryReader { geo in
          let small=geo.size.height<516
          VStack(spacing:0) {
            ScrollView {
                VStack(alignment:.leading,spacing:small ? 9:13) {
                    HStack(alignment:.center) {
                        Text("当前 LUT").font(.system(size:15,weight:.semibold))
                        Spacer()
                        HStack(spacing:5) {
                            Circle().fill(stateColor).frame(width:6,height:6)
                            Text(lut?.source.rawValue ?? (details.reference==nil ? "未检测到":"仅有名称"))
                        }.font(.system(size:11.5,weight:.medium)).foregroundStyle(stateColor)
                    }
                    VStack(alignment:.leading,spacing:7){
                        if let name=lut?.name ?? details.reference {
                            HStack(spacing:7){
                                Image(systemName:"cube").font(.system(size:14)).foregroundStyle(Color.minty)
                                Text(name).font(.system(size:12.5,weight:.medium)).lineLimit(1).minimumScaleFactor(0.82).truncationMode(.middle).textSelection(.enabled).help(name)
                                Spacer(minLength:0)
                                if let u=lut?.url{Button{s.reveal(u)}label:{Image(systemName:"arrow.up.forward.square")}.buttonStyle(.plain).help(u.path).foregroundStyle(Color.subtle)}
                            }
                        }
                        Text(description).font(.system(size:12)).lineSpacing(3).foregroundStyle(Color.subtle).fixedSize(horizontal:false,vertical:true)
                    }.frame(maxWidth:.infinity,alignment:.leading)
                        .padding(12).background(Color.deep,in:RoundedRectangle(cornerRadius:10))
                    HStack {
                        Button(action:s.pickLUT){Label(lut==nil ? "选择 LUT":"更换 LUT",systemImage:"folder")}.buttonStyle(ActionStyle())
                        Spacer()
                        if item.custom != nil {
                            Button("恢复自动识别",action:s.automatic).buttonStyle(.plain).foregroundStyle(Color.minty)
                        }else if lut?.source != .embedded{
                            Button("深度查找",action:s.searchAll).buttonStyle(.plain).foregroundStyle(Color.minty)
                        }
                    }.font(.system(size:12))
                    Rule().padding(.vertical,3)
                    if !small {Text("原片信息").font(.system(size:14,weight:.semibold))}
                    VStack(spacing:small ? 6:9) {
                        if let model=details.camera {prop("相机",model=="ILCE-7M5" ? "Sony α7 V":model)}
                        prop("画面","\(clip.width) × \(clip.height)  ·  \(clip.displayFPS) fps")
                        if !details.profile.isEmpty {prop("色彩",details.profile)}
                        prop("时长",clockText(clip.duration)+(clip.sound ? "  ·  有音频":"  ·  无音频"))
                    }
                }.padding(.horizontal,20).padding(.top,small ? 15:21).padding(.bottom,12)
            }.scrollBounceBehavior(.basedOnSize)
            Rule().padding(.horizontal,20)
            VStack(alignment:.leading,spacing:9){
                HStack(spacing:13) {
                    Text("视频格式").font(.system(size:13,weight:.medium))
                    Picker("视频格式",selection:$s.preset) {
                        ForEach(Preset.allCases){p in Text(p.rawValue).tag(p)}
                    }.labelsHidden().pickerStyle(.menu).controlSize(.regular)
                }
                Text("原尺寸与帧率  ·  预计 \(s.preset.estimate(clip))").font(.system(size:12)).foregroundStyle(Color.dim)
            }.padding(.horizontal,20).padding(.top,small ? 10:17).padding(.bottom,small ? 0:8)
            VStack(spacing:10){
                Button{ s.export(video:true) }label:{ Label("导出套色视频",systemImage:"square.and.arrow.up") }
                    .buttonStyle(ActionStyle(fill:true,large:true,grow:true)).keyboardShortcut("e",modifiers:.command)
                Button{ s.export(video:false) }label:{ Label(lut?.source == .embedded ? "提取内嵌 LUT  (.cube)" : "导出 LUT  (.cube)",systemImage:"cube") }
                    .buttonStyle(ActionStyle(large:true,grow:true)).keyboardShortcut("s",modifiers:.command)
            }.disabled(lut==nil).padding(.horizontal,20).padding(.bottom,small ? 12:20).padding(.top,10)
          }
        }.frame(width:310).background(Color.panel)
    }
}
private struct Status:View {
    @ObservedObject var s:Session
    var body:some View {
        HStack(spacing:8){
            if let saved=s.saved {
                Image(systemName:"checkmark.circle.fill").foregroundStyle(Color.minty)
                Text(saved.message).lineLimit(1).truncationMode(.middle).foregroundStyle(Color.ink).help(saved.path.path)
                Button("在访达中显示"){s.reveal(saved.path)}.buttonStyle(.plain).foregroundStyle(Color.minty)
                Spacer()
                Button{s.saved=nil}label:{Image(systemName:"xmark")}.buttonStyle(.plain).help("关闭提示")
            } else {
                Image(systemName:"lock").font(.system(size:11.5))
                Text("仅在本机处理，原片保持不变")
                Spacer()
                if let dir=s.folder {
                    Button{ s.reveal(dir) }label:{Text(dir.lastPathComponent).lineLimit(1).truncationMode(.middle)}
                        .buttonStyle(.plain).help(dir.path)
                }
                Button(action:s.pickLibrary){Label(s.folder==nil ? "设置 LUT 文件夹":"更改 LUT 文件夹",systemImage:"folder")}
                    .buttonStyle(.plain).foregroundStyle(Color.subtle)
                if s.folder != nil {
                    Button{s.folder=nil;s.reload()}label:{Image(systemName:"xmark.circle")}.buttonStyle(.plain).help("移除常用文件夹，不删除文件")
                }
            }
        }.font(.system(size:12)).foregroundStyle(Color.dim).frame(height:43).padding(.horizontal,23)
    }
}
private struct Guide:View {
    @ObservedObject var s:Session
    func part(_ head:String,_ body:String)->some View {
        VStack(alignment:.leading,spacing:5) {
            Text(head).font(.system(size:14,weight:.semibold))
            Text(body).font(.system(size:13)).lineSpacing(4).foregroundStyle(Color.subtle).fixedSize(horizontal:false,vertical:true)
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:18){
            HStack(spacing:13){
                Mark(size:37)
                Text("用拍摄时的 LUT 导出").font(.system(size:19,weight:.semibold))
                Spacer()
            }
            part("在 α7 V 上开启内嵌","菜单 → 拍摄 → 影像质量/记录 → Log 拍摄设置 → 内置 LUT 文件 → 开。选好用户 LUT 后再录制，建议保留整张卡的目录。")
            part("确认色表来源","“视频内嵌”表示读到了完整的 3D 色表。只有文件名时，会查找卡内 M4ROOT/GENERAL/LUT、原片附近、常用文件夹及本机 Catalyst 色表。同名文件可能有多个版本，请核对后导出。")
            part("查看与导出","拖动时间条选择画面，左右拖动分界线对比套色效果。⌘E 导出整段套色视频，⌘S 单独保存当前 .cube。多选原片后，可从右上角批量导出。")
            part("没有嵌入色表时","可以把 .cube 拖到已打开的视频上。画面已经套色、只剩名称或使用未支持的封装时，无法从像素还原原始 LUT。")
            HStack{
                Link("索尼相机设置说明",destination:URL(string:"https://helpguide.sony.net/ilc/2540/v1/zh-cn/contents/211h_log_shoot_setting.html")!)
                    .foregroundStyle(Color.minty)
                Spacer()
                Button("知道了"){s.help=false}.buttonStyle(ActionStyle(fill:true)).keyboardShortcut(.defaultAction)
            }
        }.padding(28).frame(width:506).background(Color.panel).foregroundStyle(Color.ink)
    }
}
struct Interface:View {
    @ObservedObject var s:Session
    @UIState private var hovered=false
    var body:some View {
        ZStack {
            Color.canvas
            VStack(spacing:0) {
                Top(s:s)
                if let item=s.active {
                    Rule()
                    HStack(spacing:0) {
                        Preview(s:s,item:item).frame(maxWidth:.infinity,maxHeight:.infinity)
                        Color.hair.frame(width:1)
                        Properties(s:s,item:item)
                    }
                    Rule()
                }else {Welcome(s:s)}
                Status(s:s)
            }.disabled(s.busy)
            if hovered && !s.busy {
                RoundedRectangle(cornerRadius:16).fill(Color.minty.opacity(0.08))
                    .overlay(RoundedRectangle(cornerRadius:16).strokeBorder(Color.minty,lineWidth:2)).padding(5)
                    .allowsHitTesting(false)
            }
            if let operation=s.operation {
                Color.black.opacity(0.53).contentShape(Rectangle()).onTapGesture{}
                VStack(spacing:17) {
                    if s.progress==nil {ProgressView().controlSize(.regular)}
                    Text(s.stopping ? "正在取消…":operation).font(.system(size:15,weight:.semibold))
                        .lineLimit(2).multilineTextAlignment(.center).truncationMode(.middle)
                    if let value=s.progress {
                        HStack(spacing:12){
                            ProgressView(value:min(1,max(value,0))).tint(Color.minty)
                            Text("\(Int(value*100))%").font(.system(size:13,weight:.medium,design:.monospaced))
                        }
                    }
                    if s.canCancel {Button("取消",action:s.cancel).buttonStyle(ActionStyle()).disabled(s.stopping)}
                }.padding(26).frame(width:370).background(Color.panel,in:RoundedRectangle(cornerRadius:18))
                    .overlay(RoundedRectangle(cornerRadius:18).stroke(Color.hair)).shadow(color:.black.opacity(0.3),radius:24)
            }
        }
        .foregroundStyle(Color.ink).tint(Color.minty)
        .frame(minWidth:860,minHeight:556)
        .onDrop(of:[UTType.fileURL],isTargeted:$hovered){providers in
            guard !s.busy else{return false}
            let group=DispatchGroup()
            var files=[Int:URL]()
            for (i,provider) in providers.enumerated(){
                group.enter()
                provider.loadDataRepresentation(forTypeIdentifier:UTType.fileURL.identifier){ d,_ in
                    let value=d.flatMap{URL(dataRepresentation:$0,relativeTo:nil)}
                    DispatchQueue.main.async {if let value,value.isFileURL{files[i]=value};group.leave()}
                }
            }
            group.notify(queue:.main){s.open(files.keys.sorted().compactMap{files[$0]})}
            return true
        }
        .alert(item:$s.notice){msg in Alert(title:Text(msg.title),message:Text(msg.text),dismissButton:.default(Text("好")))}
        .sheet(isPresented:$s.help){Guide(s:s)}
        .preferredColorScheme(.dark)
    }
}

private typealias UIState<V> = SwiftUI.State<V>
