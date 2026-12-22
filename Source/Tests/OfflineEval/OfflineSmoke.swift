// Developer-only Mac smoke run. Compile with the same resources as the desktop
// target and the Shared sources, omitting Mac/View.swift. Uses an isolated store.
import AppKit
import MLXLMCommon
@main struct ChatProbe {
    static func testImage()->Data? {
        guard let context=CGContext(data:nil,width:400,height:300,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else{return nil}
        context.setFillColor(CGColor(gray:1,alpha:1))
        context.fill(CGRect(x:0,y:0,width:400,height:300))
        context.setFillColor(CGColor(red:0,green:0,blue:1,alpha:1))
        context.fillEllipse(in:CGRect(x:30,y:80,width:140,height:140))
        context.setFillColor(CGColor(red:1,green:0,blue:0,alpha:1))
        context.fill(CGRect(x:230,y:80,width:140,height:140))
        guard let image=context.makeImage() else{return nil}
        return NSBitmapImageRep(cgImage:image).representation(using:.png,properties:[:])
    }
    @MainActor static func main() {
        let app=NSApplication.shared
        let window=NSWindow(contentRect:NSRect(x:0,y:0,width:480,height:85),styleMask:[.titled,.closable],backing:.buffered,defer:false)
        window.title="Athena · Offline checks"
        let info=NSTextField(labelWithString:"Starting offline checks")
        info.frame=NSRect(x:16,y:5,width:448,height:70)
        window.contentView?.addSubview(info);window.center();window.makeKeyAndOrderFront(nil)
        Task { @MainActor in
            let folder=URL.temporaryDirectory.appending(path:"Kythori-probe-"+UUID().uuidString)
            let store=Store(directory:folder)
            store.allowModelFallback=false
            let output=URL.applicationSupportDirectory.appending(path:"Offline13.json")
            try! FileManager.default.createDirectory(at:URL.applicationSupportDirectory,withIntermediateDirectories:true)
            let fd=socket(AF_INET,SOCK_STREAM,0)
            var addr=sockaddr_in()
            addr.sin_family=sa_family_t(AF_INET)
            addr.sin_len=UInt8(MemoryLayout<sockaddr_in>.size)
            addr.sin_addr.s_addr=inet_addr("127.0.0.1")
            addr.sin_port=UInt16(9).bigEndian
            let code=withUnsafePointer(to:&addr){ p in
                p.withMemoryRebound(to:sockaddr.self,capacity:1){a in
                    Darwin.connect(fd,a,socklen_t(MemoryLayout<sockaddr_in>.size)) == -1 ? errno : 0
                }
            }
            close(fd)
            var rows=[["loopback errno",String(code)]]
            func save(){try! JSONEncoder().encode(rows).write(to:output,options:.atomic)}
            save()
            guard code==EPERM || code==EACCES else {app.terminate(nil);return}
            let cases=[
                ["hello hru","I named my cat Nimbus. Reply OK.","What did I name my cat? One word."],
                ["Which is a mammal?\nA. Shark\nB. Dolphin\nC. Trout\nD. Tuna"],
                ["What color and shape is on each side of the picture?"],
                ["Where is Hangry Joe's originally from?"],
                ["Teach me vectors in two sentences."],
                ["Where are Hangry Joes locations around me?","22101"],
                ["(83-17)*7"],
                ["What is the name of the observatory in my notes?"],
                ["observatory"],
                ["What is a vector?"]
            ]
            let note=Passage(source:"Local.txt",text:"The observatory in the mountain village is called Fern Tower.")
            store.data.docs=[note];store.index=Index([note])
            outer: for (i,seq) in cases.enumerated(){
                store.new()
                store.mode=[1:Mode.quiz,7:.documents,8:.search,9:.practice][i] ?? .chat
                for q in seq {
                    guard window.isVisible,ProcessInfo.processInfo.thermalState.rawValue<2 else{break outer}
                    info.stringValue=q
                    if i==2 {store.attached=testImage()}
                    store.draft=q
                    let start=ProcessInfo.processInfo.systemUptime
                    store.send()
                    await store.task?.value
                    let t=store.current?.turns.last
                    rows.append([q,t?.label ?? "-",t?.text ?? "-",String(store.firstTextMS ?? -1),String(Int((ProcessInfo.processInfo.systemUptime-start)*1000))])
                    save()
                }
            }
            store.tutor.unload()
            try? FileManager.default.removeItem(at:folder)
            app.terminate(nil)
        }
        app.run()
    }
}
