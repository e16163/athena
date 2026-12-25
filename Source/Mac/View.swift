import SwiftUI
import UniformTypeIdentifiers
struct Content: View {
    #if ATHENA_LAB
    @StateObject var s=Store(directory:URL.applicationSupportDirectory.appending(path:"AthenaLab"))
    #else
    @StateObject var s=Store()
    #endif
    var body:some View {
        NavigationSplitView {
            Sidebar(s:s).navigationSplitViewColumnWidth(min:180,ideal:226,max:320)
        } detail:{
            Conversation(s:s)
                .safeAreaInset(edge:.top) {
                    if let bytes=s.attached,let preview=NSImage(data:bytes) {
                        HStack {
                            Image(nsImage:preview).resizable().scaledToFit().frame(height:54)
                            Text(s.useQwen ? "Photo attached" : "Text recognition only")
                            Button("Remove"){s.attached=nil}
                        }.padding(6)
                    }
                }
                .toolbar {
                    ToolbarItem(placement:.principal){
                        HStack {
                            AthenaBrand()
                            #if ATHENA_LAB
                            Text("Lab").font(.caption.weight(.semibold)).foregroundStyle(sky)
                            #endif
                        }
                    }
                    ToolbarItem(placement:.automatic) {
                        if s.tutor.installed && (s.available || s.systemOnly) {
                            Button(s.systemOnly ? "Use Aether" : "Use Apple"){s.systemOnly.toggle();s.tutor.unload()}.disabled(s.busy)
                        }
                        Button("Photo",systemImage:"photo"){
                            let panel=NSOpenPanel()
                            panel.allowedContentTypes=[.jpeg,.png,.heic]
                            guard panel.runModal() == .OK,let url=panel.url else{return}
                            do {
                                s.attached=try smallImage(Data(contentsOf:url,options:.mappedIfSafe))
                                s.mode = .chat
                            } catch {s.notice=error.localizedDescription}
                        }.disabled(s.busy || s.importing)
                    }
                    ToolbarItem(placement:.primaryAction) {
                        Button {s.exportChat()} label:{ChatGlyph(.share).accessibilityLabel("Export chat")}.help("Export chat").disabled(s.busy || s.current?.turns.isEmpty != false)
                    }
                }
        }.tint(sky).frame(minWidth:740,minHeight:510)
        .onAppear{Quit.store=s}
        .alert("Athena",isPresented:Binding(get:{!s.notice.isEmpty},set:{if !$0{s.notice=""}})){Button("OK"){s.notice=""}} message:{Text(s.notice)}
    }
}
@MainActor final class Quit:NSObject,NSApplicationDelegate {
    static weak var store:Store?
    func applicationShouldTerminate(_ app:NSApplication)->NSApplication.TerminateReply {
        guard let store=Self.store,store.working else{return .terminateNow}
        Task {await store.finish();app.reply(toApplicationShouldTerminate:true)}
        return .terminateLater
    }
}
@main struct DesktopApp:App {
    @NSApplicationDelegateAdaptor(Quit.self) var quit
    var body:some Scene {
        Window("Athena",id:"main"){Content()}.defaultSize(width:1080,height:730).windowToolbarStyle(.unifiedCompact)
    }
}
