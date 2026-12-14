import AppKit
import SwiftUI

@main final class App: NSObject, NSApplicationDelegate,NSWindowDelegate {
    let session=Session()
    var window:NSWindow!
    static func main() {
        let app=NSApplication.shared
        let delegate=App()
        app.delegate=delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate){app.run()}
    }
    func applicationDidFinishLaunching(_ note:Notification) {
        let app=NSApplication.shared
        app.appearance=NSAppearance(named:.darkAqua)
        setupMenu()
        let screen=NSScreen.main?.visibleFrame ?? NSRect(x:0,y:0,width:1450,height:880)
        let frame=NSRect(x:0,y:0,width:min(screen.width-60,1050),height:min(screen.height-40,671))
        window=NSWindow(contentRect:frame,styleMask:[.titled,.closable,.miniaturizable,.resizable,.fullSizeContentView],backing:.buffered,defer:false)
        window.title="映色 · LUT 导出"
        window.titlebarAppearsTransparent=true
        window.titleVisibility = .hidden
        window.titlebarSeparatorStyle = .none
        window.isReleasedWhenClosed=false
        window.minSize=NSSize(width:860,height:556)
        window.backgroundColor=NSColor(calibratedWhite:0.08,alpha:1)
        window.isMovableByWindowBackground=true
        let host=NSHostingView(rootView:Interface(s:session).ignoresSafeArea())
        host.sizingOptions=[]
        window.contentView=host
        window.setContentSize(frame.size)
        window.center()
        window.delegate=self
        window.makeKeyAndOrderFront(nil)
        app.activate(ignoringOtherApps:true)
    }
    func application(_ sender:NSApplication,open urls:[URL]){
        window?.makeKeyAndOrderFront(nil)
        session.open(urls.filter(\.isFileURL))
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool {true}
    func windowShouldClose(_ win:NSWindow)->Bool {
        if session.busy {
            let dialog=NSAlert()
            dialog.messageText="正在处理文件"
            dialog.informativeText=session.canCancel ? "如果要退出，请先取消导出。":"请等待读取结束。"
            dialog.addButton(withTitle:"好")
            dialog.runModal()
            return false
        }
        return true
    }
    func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply {
        if session.busy && window != nil && !windowShouldClose(window){return .terminateCancel}
        return .terminateNow
    }
    func setupMenu(){
        let main=NSMenu()
        func menu(_ name:String)->NSMenu {
            let entry=NSMenuItem()
            let sub=NSMenu(title:name)
            main.addItem(entry);entry.submenu=sub
            return sub
        }
        let about=menu("映色")
        about.addItem(withTitle:"关于映色",action:#selector(NSApplication.orderFrontStandardAboutPanel(_:)),keyEquivalent:"")
        about.addItem(.separator())
        about.addItem(withTitle:"隐藏映色",action:#selector(NSApplication.hide(_:)),keyEquivalent:"h")
        about.addItem(withTitle:"退出映色",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        let file=menu("文件")
        func item(_ title:String,_ sel:Selector,_ key:String="",in menu:NSMenu?=nil){
            let v=NSMenuItem(title:title,action:sel,keyEquivalent:key)
            v.target=self;(menu ?? file).addItem(v)
        }
        item("打开视频…",#selector(open),"o")
        item("选择 LUT…",#selector(pick),"l")
        item("设置常用 LUT 文件夹…",#selector(pickFolder))
        item("重新识别",#selector(refresh),"r")
        file.addItem(.separator())
        item("导出套色视频…",#selector(saveVideo),"e")
        item("导出 LUT 文件…",#selector(saveTable),"s")
        file.addItem(.separator())
        item("移除全部视频",#selector(clear))
        file.addItem(withTitle:"关闭窗口",action:#selector(NSWindow.performClose(_:)),keyEquivalent:"w")
        let edit=menu("编辑")
        edit.addItem(withTitle:"撤销",action:Selector(("undo:")),keyEquivalent:"z")
        edit.addItem(.separator())
        edit.addItem(withTitle:"剪切",action:#selector(NSText.cut(_:)),keyEquivalent:"x")
        edit.addItem(withTitle:"复制",action:#selector(NSText.copy(_:)),keyEquivalent:"c")
        edit.addItem(withTitle:"粘贴",action:#selector(NSText.paste(_:)),keyEquivalent:"v")
        edit.addItem(withTitle:"全选",action:#selector(NSText.selectAll(_:)),keyEquivalent:"a")
        let help=menu("帮助")
        item("拍摄设置与使用说明",#selector(showHelp),"?",in:help)
        NSApp.mainMenu=main
    }
    @objc func open(){session.chooseVideos()}
    @objc func pick(){session.pickLUT()}
    @objc func refresh(){session.reload()}
    @objc func pickFolder(){session.pickLibrary()}
    @objc func saveVideo(){session.export(video:true)}
    @objc func saveTable(){session.export(video:false)}
    @objc func showHelp(){if !session.busy {session.help=true}}
    @objc func clear(){session.remove(all:true)}
}
