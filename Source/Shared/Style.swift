import SwiftUI
import AVFoundation
#if os(iOS)
import UIKit
#else
import AppKit
#endif

let sky = Color(red:0.09,green:0.61,blue:0.94)
func rich(_ source:String)->AttributedString {
    var result=(try? AttributedString(markdown:source,options:.init(interpretedSyntax:.inlineOnlyPreservingWhitespace))) ?? AttributedString(source)
    result.link=nil
    return result
}
enum ChatType {
    #if os(macOS)
    static let body = Font.custom("HelveticaNeue",size:16,relativeTo:.body)
    #else
    static let body = Font.custom("HelveticaNeue",size:17,relativeTo:.body)
    #endif
    static let heading = Font.custom("HelveticaNeue-Medium",size:28,relativeTo:.title)
    static let action = Font.custom("HelveticaNeue-Medium",size:16,relativeTo:.headline)
    static let small = Font.custom("HelveticaNeue",size:15,relativeTo:.callout)
    static let caption = Font.custom("HelveticaNeue-Medium",size:12,relativeTo:.caption)
}

private struct ThinkingIndicator:View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo:.callout) private var diameter:CGFloat=4.5
    var body:some View {
        HStack(spacing:7) {
            Text("Thinking").font(ChatType.small).foregroundStyle(.secondary)
            TimelineView(.animation(minimumInterval:1.0/24,paused:reduceMotion)){ clock in
                HStack(spacing:3) {
                    ForEach(0..<3,id:\.self){ i in
                        let t=clock.date.timeIntervalSinceReferenceDate*6-Double(i)*1.1
                        let wave=reduceMotion ? 1.0 : (1+sin(t))/2
                        Circle().fill(sky).frame(width:diameter,height:diameter)
                            .opacity(0.3+0.7*wave).offset(y:reduceMotion ? 0:-diameter*0.7*wave)
                    }
                }
            }
        }.accessibilityElement(children:.ignore).accessibilityLabel("Thinking")
    }
}
struct Bubble: View {
    let item:Turn
    @ObservedObject var s:Store
    #if os(iOS)
    let tap:CGFloat=44
    #else
    let tap:CGFloat=21
    #endif
    var body:some View {
        VStack(alignment:item.user ? .trailing:.leading,spacing:10) {
            if !item.user && !["On device","Qwen · offline","Qwen · vision"].contains(item.label) {
                Label(item.label,systemImage:"doc.text").font(ChatType.caption).foregroundStyle(.secondary)
            }
            #if os(iOS)
            if let bytes=item.picture,let photo=UIImage(data:bytes){
                Image(uiImage:photo).resizable().scaledToFit().frame(maxHeight:230).clipShape(RoundedRectangle(cornerRadius:16)).accessibilityLabel("Attached image")
            }
            #endif
            if !item.user && item.text.isEmpty {
                if s.busy && s.current?.turns.last?.id == item.id { ThinkingIndicator() }
                else { Text("Response interrupted").font(ChatType.small).foregroundStyle(.secondary) }
            }
            else if !item.user && (!s.busy || s.current?.turns.last?.id != item.id) && !item.label.contains("excerpts") && !item.label.contains("Excerpts") {LessonView(text:item.text).equatable()}
            else {
                Text(verbatim:item.text)
                    .font(ChatType.body).lineSpacing(5).textSelection(.enabled)
                    .padding(.horizontal,item.user ? 17:0).padding(.vertical,item.user ? 12:0)
                    .background(item.user ? sky.opacity(0.105):.clear,in:RoundedRectangle(cornerRadius:21))
            }
            if !item.references.isEmpty {
                DisclosureGroup("Sources (\(item.references.count))") {
                    ForEach(item.references.indices,id:\.self){n in
                        let p=item.references[n]
                        VStack(alignment:.leading,spacing:5){
                            Text("[\(n+1)] "+p.source).bold()
                            Text(p.text).textSelection(.enabled)
                        }.frame(maxWidth:.infinity,alignment:.leading).padding(8)
                    }
                }.font(.callout).foregroundStyle(.secondary)
            }
            if !item.user && !item.text.isEmpty && (!s.busy || item.id != s.current?.turns.last?.id) {
                HStack(spacing:10) {
                    Button {
                        #if os(macOS)
                        NSPasteboard.general.clearContents();NSPasteboard.general.setString(item.text,forType:.string)
                        #else
                        UIPasteboard.general.string=item.text
                        #endif
                    } label:{Image(systemName:"doc.on.doc").frame(width:tap,height:tap)}.accessibilityLabel("Copy").help("Copy")
                    Button {
                        if s.speech.isSpeaking {s.speech.stopSpeaking(at:.immediate)}
                        else {s.speech.speak(AVSpeechUtterance(string:String(rich(item.text).characters)))}
                    } label:{Image(systemName:"speaker.wave.2").frame(width:tap,height:tap)}.accessibilityLabel("Read aloud").help("Read aloud or stop")
                    if s.current?.turns.last?.id == item.id && !s.busy && s.draft.isEmpty {
                        if s.mode == .chat && s.attached==nil && !item.text.isEmpty {
                            Button {
                                s.draft="Continue from the end of your previous answer without repeating it."
                                s.send()
                            } label:{Image(systemName:"forward.end").frame(width:tap,height:tap)}.accessibilityLabel("Continue answer").help("Continue answer")
                        }
                        Button {s.retry()} label:{Image(systemName:"arrow.clockwise").frame(width:tap,height:tap)}.accessibilityLabel("Ask again").help("Ask again")
                    }
                }.buttonStyle(.plain).foregroundStyle(.secondary).padding(.vertical,4).controlSize(.large)
            }
        }.frame(maxWidth:.infinity,alignment:item.user ? .trailing:.leading)
    }
}
