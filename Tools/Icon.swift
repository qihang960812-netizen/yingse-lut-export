import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
let cs=CGColorSpace(name:CGColorSpace.sRGB)!
func col(_ n:Int,_ a:Double=1)->CGColor {CGColor(colorSpace:cs,components:[Double((n>>16)&255)/255,Double((n>>8)&255)/255,Double(n&255)/255,a])!}
func draw(_ size:Int, flat:Bool, name:String){
 let ctx=CGContext(data:nil,width:size,height:size,bitsPerComponent:8,bytesPerRow:size*4,space:cs,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
 ctx.scaleBy(x:CGFloat(size)/1024,y:CGFloat(size)/1024)
 ctx.translateBy(x:0,y:1024);ctx.scaleBy(x:1,y:-1)
 func grad(_ colors:[CGColor],_ s:CGPoint,_ e:CGPoint){
    ctx.drawLinearGradient(CGGradient(colorsSpace:cs,colors:colors as CFArray,locations:nil)!,start:s,end:e,options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
 }
 func line(_ a:CGPoint,_ b:CGPoint,_ width:CGFloat,_ color:CGColor) {
    ctx.beginPath();ctx.move(to:a);ctx.addLine(to:b);ctx.setStrokeColor(color);ctx.setLineWidth(width);ctx.strokePath()
 }
 if !flat {
    let square=CGPath(roundedRect:CGRect(x:99,y:99,width:826,height:826),cornerWidth:190,cornerHeight:190,transform:nil)
    ctx.saveGState();ctx.setShadow(offset:CGSize(width:0,height:-13),blur:27,color:col(0x000000,0.32))
    ctx.addPath(square);ctx.setFillColor(col(0x191c25));ctx.fillPath();ctx.restoreGState()
    ctx.saveGState();ctx.addPath(square);ctx.clip()
    grad([col(0x353943),col(0x171922),col(0x0b0c13)],CGPoint(x:370,y:90),CGPoint(x:650,y:930))
    ctx.addPath(square);ctx.setLineWidth(8);ctx.setStrokeColor(col(0xffffff,0.18));ctx.strokePath()
    ctx.restoreGState()
 }else{
    ctx.translateBy(x:512,y:512);ctx.scaleBy(x:1.43,y:1.43);ctx.translateBy(x:-512,y:-512)
 }
 let layers:[[Int]]=[[0xff739b,0xfa508d,0x8f46f6,0x5b63ff],[0xffb36b,0xec689b,0x9852fc,0x418df8],[0xffef8d,0x6cecc7,0x59b2fc,0x8754ff]]
 for i in 0...2 {
    ctx.saveGState()
    let y=Double(2-i)*137+375
    let unit:CGFloat=232
    let sides=layers[i]
    func matrix(_ add:Double)->CGAffineTransform {
        CGAffineTransform(a:0.67,b:0.39,c:-0.67,d:0.39,tx:512,ty:y+add)
    }
    for j in [1,0] {
        ctx.saveGState()
        ctx.concatenate(matrix(Double(j)*18))
        let r=CGRect(x:-unit,y:-unit,width:unit*2,height:unit*2)
        let path=CGPath(roundedRect:r,cornerWidth:37,cornerHeight:37,transform:nil)
        if j==1{
            ctx.setShadow(offset:CGSize(width:0,height:-20*CGFloat(size)/1024),blur:40*CGFloat(size)/1024,color:col(0x00000a,0.55))
            ctx.setFillColor(col(0x241f37));ctx.addPath(path);ctx.fillPath()
            ctx.setShadow(offset:.zero,blur:0,color:nil)
        }
        ctx.addPath(path);ctx.clip()
        grad(sides.map{col($0,1)},CGPoint(x:-185,y:185),CGPoint(x:220,y:-220))
        if j==1{ctx.setFillColor(col(0x0b0923,0.33));ctx.fill(r)}
        else{
            let overlay: [CGColor] = [col(i==2 ? 0xb7ffa2:0xffbd55,0.44),col(0xffffff,0.01),col(i==2 ? 0x7a50fd:0xaf1399,0.51)]
            grad(overlay,CGPoint(x:-210,y:-210),CGPoint(x:202,y:202))
            if i==2 && size>=48 {
                for k in -3...3 {
                    let pos=CGFloat(k)*58
                    line(CGPoint(x:-unit,y:pos),CGPoint(x:unit,y:pos),2.3,col(0xffffff,0.27))
                    line(CGPoint(x:pos,y:-unit),CGPoint(x:pos,y:unit),2.3,col(0xffffff,0.27))
                }
            }
            ctx.addPath(path);ctx.setLineWidth(11);ctx.setStrokeColor(col(0xffffff,i==2 ? 0.61:0.36));ctx.strokePath()
        }
        ctx.restoreGState()
    }
    ctx.restoreGState()
 }
 let url=URL(fileURLWithPath:name)
 let dst=CGImageDestinationCreateWithURL(url as CFURL,UTType.png.identifier as CFString,1,nil)!
 CGImageDestinationAddImage(dst,ctx.makeImage()!,nil);CGImageDestinationFinalize(dst)
}
for n in [16,32,128,256,512] {
   draw(n,flat:false,name:".build/Art.iconset/icon_\(n)x\(n).png")
   draw(2*n,flat:false,name:".build/Art.iconset/icon_\(n)x\(n)@2x.png")
}
draw(600,flat:true,name:".build/Mark.png")
let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)

// Package the PNGs as an ICNS file without relying on the GUI icon services.
func chunk(_ name: String, _ payload: Data) -> Data {
    var size = UInt32(8 + payload.count).bigEndian
    var result = Data(name.utf8)
    withUnsafeBytes(of: &size) { result.append(contentsOf: $0) }
    result.append(payload)
    return result
}
var body = Data()
for (size, normal, retina) in [(16,"icp4","ic11"), (32,"icp5","ic12"),
                              (128,"ic07","ic13"), (256,"ic08","ic14"), (512,"ic09","ic10")] {
    for (tag, suffix) in [(normal, ""), (retina, "@2x")] {
        let png = folder.appendingPathComponent("icon_\(size)x\(size)\(suffix).png")
        body.append(chunk(tag, try Data(contentsOf: png)))
    }
}
try chunk("icns", body).write(to: URL(fileURLWithPath: CommandLine.arguments[2]), options: .atomic)
