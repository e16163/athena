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
        window.title="Kythori · general chat checks"
        let info=NSTextField(labelWithString:"Starting offline checks")
        info.frame=NSRect(x:16,y:5,width:448,height:70)
        window.contentView?.addSubview(info);window.center();window.makeKeyAndOrderFront(nil)
        Task { @MainActor in
            let folder=URL.temporaryDirectory.appending(path:"Kythori-probe-"+UUID().uuidString)
            let store=Store(directory:folder)
            store.allowModelFallback=false
            let smoke=ProcessInfo.processInfo.environment["ATHENA_SMOKE"]=="1"
            let smokeCases=[
                ["hello hru","pretty good, just got home from a long run"],
                ["where is hangry joes originally from","who started it?"],
                ["hey what's up"],
                ["Where did Nintendo start?"],
                ["Give me a funny name for a turtle."],
                ["I bought a red bike. What color was it?"],
                ["I adopted a kitten named Nova.","What did I name her?"],
                ["Can you write a one-line birthday wish for my sister?"],
                ["Why does ice float? One sentence."],
                ["What is the temperature outside my house right now?"],
                ["Where are Hangry Joes locations around me?","22101"],
                ["Teach me about vectors in two sentences."]
            ]
            let cases=[
                ["What color and shape is on each side of the picture?"],
                ["Teach me linear algebra from scratch.","Explain vectors.","If I move that arrow without turning it, what changes?"],
                ["Why do seasons in Australia differ from those in Canada?"],
                ["Write a two sentence apology for being late to a robotics meeting.","Make that more casual."],
                ["Explain recursion in Java with a small example."],
                ["A bus leaves at 1:45 pm. The trip takes 50 minutes. When do I arrive?"],
                ["Translate 'I missed the bus' into Spanish."],
                ["What is the weather right now outside my house?"],
                ["Where are Hangry Joes locations around me?","22101"],
                ["Plan a picnic for two with bread, apples and cheese. No cooking.","Now make it dairy free."],
                ["I have a 12 cm by 5 cm rectangle. What is its perimeter?","What about the area?"],
                ["I found an old coin with no markings. Can you tell me exactly when it was made?"]
            ]
            var rows=[[String]]()
            let greedy=ProcessInfo.processInfo.environment["KYTHORI_PROBE_GREEDY"]=="1"
            store.tutor.testGreedy=greedy
            let output=smoke ? folder.deletingLastPathComponent().appending(path:"AthenaSmoke.json") : URL.applicationSupportDirectory.appending(path:greedy ? "KythoriGreedyProbe.json":"KythoriChatProbe.json")
            // Unseen prompts. No app logic reads this test fixture.
            let audit=[
                ["What fraction of 45 is 18? Give only a simplified fraction."],
                ["A train leaves at 11:48 pm and takes 37 minutes. What time does it arrive?"],
                ["A book costs $30 after a 25% discount. What was its original price?"],
                ["Give only the dot product of (2,-5) and (4,3)."],
                ["Which is bigger as a decimal number, 9.11 or 9.9?"],
                ["If all tivs are lums and no lums are daxs, can any tiv be a dax? Briefly justify."],
                ["If every rose is a flower and some flowers are yellow, are any roses necessarily yellow?"],
                ["For a diagonal matrix with entries 2 and -1, what is A^3 times (1,2)?"],
                ["I moved 6 blocks south and 2 west from (3,8). Use east as positive x and north as positive y. Where am I?"],
                ["Why is a lunar eclipse less common than a full moon? Use two sentences."],
                ["Do larger objects drop faster in a vacuum near Earth's surface? Explain in one sentence."],
                ["What do a tree and a mushroom do differently to obtain energy?"],
                ["Give a Python expression that reverses the string s. Code only."],
                ["What is the value of len(set([2,2,4,4,7])) in Python? Answer with one digit."],
                ["Summarize in eight words or less: The ferry was delayed by thick fog so the captain postponed departure until noon."],
                ["Translate 'The library closes at six' to French, no introduction."],
                ["Remember that our fictional city is named Orla and its river is named Tal. Say OK.","Rename the city Nemi but leave the river unchanged. Say OK.","Return only the updated name of the city followed by a comma and the name of its river."],
                ["Return only valid JSON with two keys. Set name to Pico and count to the number 3."],
                ["Based only on 'Ava put the ticket in her bag', what color is the ticket?"],
                ["What is the exact temperature of my coffee right now?"],
                ["What is the next prime number after 89? Answer only with the number."],
                ["Explain why dividing both sides of x²=x by x can lose a solution."],
                ["Give a counterexample to the claim that all real square matrices are invertible."],
                ["Convert 2.75 hours into minutes. Return a number."],
                ["I have 3 red and 7 blue marbles. I draw one at random, replace it and repeat. Probability both are red?"]
            ]
            outer: for system in (store.tutor.installed ? [false,true] : [true]) {
                store.systemOnly=system
                if system {store.tutor.unload()}
                for sequence in (smoke ? smokeCases : cases) {
                    store.mode = .documents
                    store.new()
                    for q in sequence {
                        guard window.isVisible,ProcessInfo.processInfo.thermalState.rawValue<2 else{break outer}
                        info.stringValue=q
                        if q.hasSuffix("of the picture?"){store.attached=testImage()}
                        store.draft=q
                        let start=ProcessInfo.processInfo.systemUptime
                        store.send()
                        await store.task?.value
                        if let t=store.current?.turns.last {
                            let elapsed=Int((ProcessInfo.processInfo.systemUptime-start)*1000)
                            let hit=t.label.hasPrefix("Qwen") ? (store.tutor.reusedSession ? "hit":"miss") : "-"
                            let first=store.firstTextMS.map{String($0)} ?? "-"
                            rows.append([system ? "system":"local",q,t.label,t.text,String(elapsed),first,hit,"-",greedy ? "greedy":"default"])
                            try? JSONEncoder().encode(rows).write(to:output,options:.atomic)
                        }
                    }
                }
            }
            if !smoke && store.tutor.installed && window.isVisible && ProcessInfo.processInfo.thermalState.rawValue<2 {
                store.systemOnly=false
                let auditFile=URL.applicationSupportDirectory.appending(path:"AthenaAudit.json")
                var results=[[String]]()
                checks: for sequence in audit {
                    store.new()
                    for q in sequence {
                        guard window.isVisible, ProcessInfo.processInfo.thermalState.rawValue<2 else{break checks}
                        info.stringValue="Audit · "+q
                        store.draft=q
                        let began=ProcessInfo.processInfo.systemUptime
                        store.send()
                        await store.task?.value
                        if let t=store.current?.turns.last {
                            let ms=Int(1000*(ProcessInfo.processInfo.systemUptime-began))
                            results.append([q,t.label,t.text,String(ms)])
                            try? JSONEncoder().encode(results).write(to:auditFile,options:.atomic)
                        }
                    }
                }
            }
            // Re-encode visible output only after inference to avoid distorting timing.
            store.tutor.unload()
            if window.isVisible, ProcessInfo.processInfo.thermalState.rawValue<2,
               let dir=Bundle.main.url(forResource:"TutorModel",withExtension:nil),
               let tokenizer=try? await LocalVocabulary().load(from:dir) {
                for i in rows.indices where rows[i][2].hasPrefix("Qwen") {
                    let count=tokenizer.encode(text:rows[i][3],addSpecialTokens:false).count
                    rows[i][7]=String(count)
                }
                try? JSONEncoder().encode(rows).write(to:output,options:.atomic)
            }
            try? FileManager.default.removeItem(at:folder)
            app.terminate(nil)
        }
        app.run()
    }
}
