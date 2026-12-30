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
    static let title = Font.custom("HelveticaNeue-Medium",size:22,relativeTo:.title2)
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
// Types a reply out at a steady pace, however unevenly the model sends it.
struct Reply:View {
    let text:String
    let live:Bool
    @State private var shown:Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    init(text:String,live:Bool,fresh:Bool) {
        self.text=text;self.live=live
        _shown=State(initialValue:fresh ? 0:.infinity)
    }
    var typing:Bool {!reduceMotion && shown<Double(text.count)+LessonBlock.fade}
    var body:some View {
        Group {
            if typing || live {
                let end=min(Double(text.count),shown)
                let part=Self.settled(text,Int(end),live:live)
                LessonView(text:part,typing:reduceMotion || !shown.isFinite ? nil : shown-Double(part.count)).equatable()
            } else {LessonView(text:text).equatable()}
        }
        .task(id:typing ? text.count : -1) {
            // Restarts when more text arrives, and carries on from the same letter.
            while typing && !Task.isCancelled {
                let left=Double(text.count)+LessonBlock.fade-shown
                shown=min(shown+max(2,left/12),Double(text.count)+LessonBlock.fade)
                try? await Task.sleep(for:.milliseconds(30))
            }
        }
    }
    // The first letters of a reply up to the end of a word, without a half-written drawing, formula or table.
    static func settled(_ text:String,_ count:Int,live:Bool=false)->String {
        var end=text.index(text.startIndex,offsetBy:count,limitedBy:text.endIndex) ?? text.endIndex
        while end<text.endIndex,!text[end].isWhitespace {end=text.index(after:end)}
        var part=String(text[..<end])
        // Inside a code block, ** and [[ are just code.
        if part.components(separatedBy:"```").count%2==0 {return part}
        for (open,close) in [("[[","]]"),("\\[","\\]"),("\\(","\\)")] {
            if let start=part.range(of:open,options:.backwards),part.range(of:close,range:start.upperBound..<part.endIndex)==nil {part=String(part[..<start.lowerBound])}
        }
        if part.components(separatedBy:"$$").count%2==0,let start=part.range(of:"$$",options:.backwards) {part=String(part[..<start.lowerBound])}
        var lines=part.components(separatedBy:"\n")
        if end<text.endIndex ? text[end] != "\n" : live,lines.last?.hasPrefix("|")==true {lines.removeLast()}
        let table=lines.reversed().prefix{$0.hasPrefix("|")}.count
        if table>0 && table<3 {lines.removeLast(table)}
        part=lines.joined(separator:"\n")
        // Bold text shows as bold from its first word.
        if (lines.last ?? "").components(separatedBy:"**").count%2==0 {part=part.trimmingCharacters(in:.whitespaces)+"**"}
        return part
    }
}

// A menu row in Athena's own style.
struct OptionRow:View {
    let title:String
    var detail=""
    let icon:String
    var selected=false
    let action:()->Void
    var body:some View {
        Button(action:action) {
            HStack(spacing:14) {
                Image(systemName:icon).font(.system(size:17,weight:.medium)).foregroundStyle(selected ? sky:.primary).frame(width:26)
                VStack(alignment:.leading,spacing:2) {
                    Text(title).font(ChatType.action)
                    if !detail.isEmpty {Text(detail).font(ChatType.small).foregroundStyle(.secondary)}
                }
                Spacer(minLength:8)
                if selected {Image(systemName:"checkmark").font(.system(size:15,weight:.semibold)).foregroundStyle(sky)}
            }.padding(.horizontal,14).padding(.vertical,12).frame(minHeight:50)
            .background(selected ? sky.opacity(0.09):.clear,in:RoundedRectangle(cornerRadius:15)).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected:[])
    }
}
extension View {
    // Opens Athena's menus: a short sheet on iPhone, a popover on Mac.
    func options<Rows:View>(_ title:String,isPresented:Binding<Bool>,onDismiss:@escaping ()->Void={},@ViewBuilder rows:@escaping ()->Rows)->some View {
        #if os(iOS)
        sheet(isPresented:isPresented,onDismiss:onDismiss){OptionSheet(title:title,rows:rows)}
        #else
        popover(isPresented:isPresented){VStack(spacing:2,content:rows).padding(8).frame(width:300)}
        #endif
    }
}
#if os(iOS)
private struct OptionSheet<Rows:View>:View {
    let title:String
    @ViewBuilder let rows:()->Rows
    @State private var height:CGFloat=300
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:4) {
                Text(title).font(ChatType.title).tracking(-0.4).padding(.horizontal,14).padding(.bottom,8).accessibilityAddTraits(.isHeader)
                rows()
            }.padding(.horizontal,12).padding(.top,30).padding(.bottom,12)
            .onGeometryChange(for:CGFloat.self){$0.size.height} action:{height=$0}
        }.scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.height(height)]).presentationDragIndicator(.visible).tint(.primary)
    }
}
struct ShareSheet:UIViewControllerRepresentable {
    let text:String
    func makeUIViewController(context:Context)->UIActivityViewController {UIActivityViewController(activityItems:[text],applicationActivities:nil)}
    func updateUIViewController(_ controller:UIActivityViewController,context:Context){}
}
#endif

struct Bubble: View {
    let item:Turn
    @ObservedObject var s:Store
    #if os(iOS)
    let tap:CGFloat=44
    #else
    let tap:CGFloat=21
    #endif
    var draft:Bool {s.checking && s.current?.turns.last?.id == item.id}
    var body:some View {
        VStack(alignment:item.user ? .trailing:.leading,spacing:10) {
            if !item.user && !["On device","Qwen · offline","Qwen · vision"].contains(item.label) {
                Label(item.displayLabel,systemImage:"doc.text").font(ChatType.caption).foregroundStyle(.secondary)
            }
            #if os(iOS)
            if let bytes=item.picture,let photo=UIImage(data:bytes){
                Image(uiImage:photo).resizable().scaledToFit().frame(maxHeight:230).clipShape(RoundedRectangle(cornerRadius:16)).accessibilityLabel("Attached image")
            }
            #endif
            if !item.user && (item.text.isEmpty || draft) {
                if s.busy && s.current?.turns.last?.id == item.id { ThinkingIndicator() }
                else { Text("Response interrupted").font(ChatType.small).foregroundStyle(.secondary) }
            }
            else if !item.user && !item.label.contains("excerpts") && !item.label.contains("Excerpts") {
                Reply(text:item.text,live:s.busy && s.current?.turns.last?.id == item.id,fresh:s.fresh==item.id).onAppear{if s.fresh==item.id {s.fresh=nil}}
            }
            else {
                Text(verbatim:item.text)
                    .font(ChatType.body).lineSpacing(5).textSelection(.enabled)
                    .padding(.horizontal,item.user ? 17:0).padding(.vertical,item.user ? 12:0)
                    .background(item.user ? sky.opacity(0.105):.clear,in:RoundedRectangle(cornerRadius:21))
            }
            if !item.references.isEmpty && !draft {
                DisclosureGroup("Sources (\(item.references.count))") {
                    ForEach(item.references.indices,id:\.self){n in
                        let p=item.references[n]
                        VStack(alignment:.leading,spacing:5){
                            Text("[\(n+1)] "+p.source).bold()
                            Text(p.text).textSelection(.enabled)
                        }.frame(maxWidth:.infinity,alignment:.leading).padding(8)
                    }
                    if item.references.contains(where:{$0.source.hasPrefix(Wiki.source)}) {
                        Text("Shortened from [Wikipedia](https://en.wikipedia.org) under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/).").font(ChatType.small).padding(8)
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
                    } label:{ChatGlyph(.copy).frame(width:tap,height:tap)}.accessibilityLabel("Copy").help("Copy")
                    Button {
                        if s.speech.isSpeaking {s.speech.stopSpeaking(at:.immediate)}
                        else {s.speech.speak(AVSpeechUtterance(string:String(rich(item.text.replacingOccurrences(of:#"\[\[[a-z]+:[^\]\n]+\]\]"#,with:"",options:.regularExpression)).characters)))}
                    } label:{ChatGlyph(.voice).frame(width:tap,height:tap)}.accessibilityLabel("Read aloud").help("Read aloud or stop")
                    if s.current?.turns.last?.id == item.id && !s.busy && s.draft.isEmpty {
                        if s.mode == .chat && s.attached==nil && !item.text.isEmpty {
                            Button {
                                s.draft="Continue from the end of your previous answer without repeating it."
                                s.send()
                            } label:{Image(systemName:"forward.end").frame(width:tap,height:tap)}.accessibilityLabel("Continue answer").help("Continue answer")
                        }
                        Button {s.retry()} label:{ChatGlyph(.retry).frame(width:tap,height:tap)}.accessibilityLabel("Ask again").help("Ask again")
                    }
                }.buttonStyle(.plain).foregroundStyle(.secondary).padding(.vertical,4).controlSize(.large)
            }
        }.frame(maxWidth:.infinity,alignment:item.user ? .trailing:.leading)
    }
}
