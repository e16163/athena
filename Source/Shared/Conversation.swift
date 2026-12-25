import SwiftUI
#if os(iOS)
import PhotosUI
import CoreLocationUI
import AVFoundation
#endif
struct Conversation:View {
    @ObservedObject var s:Store
    @FocusState var focused:Bool
    @State private var adding=false
    @State private var choosing=false
    @State private var tools=false
    @State private var next:(()->Void)?
    @State private var following=true
    @Environment(\.colorScheme) var scheme
    #if os(iOS)
    @Environment(\.horizontalSizeClass) var width
    var compact:Bool {width == .compact}
    #else
    var compact:Bool {false}
    #endif
    var empty:Bool {s.current?.turns.isEmpty != false}
    var body: some View {
        VStack(spacing:0){
            if !s.useQwen && !s.available && s.mode != .search && s.mode != .practice {
                Text("Apple’s model isn’t available. Turn on Apple Intelligence, or switch to Aether.").font(ChatType.small).padding(12)
            }
            if empty {
                Spacer(minLength:0)
                if !focused || !compact {
                    VStack(spacing:16) {
                        AthenaGlow()
                        Text("How can I help?").font(ChatType.heading).tracking(-0.65).multilineTextAlignment(.center)
                        Text("Athena can be wrong. Check important answers, especially about health, law or money.")
                            .font(ChatType.small).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth:300)
                    }.padding(.bottom,20)
                    if compact {Spacer(minLength:0)}
                }
            } else {
                ScrollViewReader { reader in
                    ScrollView {
                        VStack(spacing:25) {
                            ForEach(s.current?.turns ?? []) { item in Bubble(item:item,s:s) }
                        }.frame(maxWidth:730).padding(20).frame(maxWidth:.infinity).id("bottom")
                    }.onChange(of:s.current?.turns.last?.id,initial:true){following=true;reader.scrollTo("bottom",anchor:.bottom)}
                    .scrollDismissesKeyboard(.interactively)
                    // Follows a reply as it grows, until the user scrolls away from the end.
                    // Only moves on when the reply has grown. Every row is laid out, so its height is exact and never jumps back.
                    .onScrollGeometryChange(for:CGFloat.self){$0.contentSize.height} action:{old,new in
                        if new>old && following {reader.scrollTo("bottom",anchor:.bottom)}
                    }
                    .onScrollPhaseChange{_,phase,context in
                        if phase == .interacting {following=false}
                        else if phase == .idle {following=context.geometry.visibleRect.maxY>=context.geometry.contentSize.height-60}
                    }
                }.id(s.selected) // A new scroll view for each chat, so a short one never opens blank below a long one's position.
            }
            if empty && compact && !focused {
                ScrollView(.horizontal,showsIndicators:false){
                    HStack(spacing:8){suggestions}.padding(.horizontal,16)
                }.padding(.bottom,10)
            }
            composer
            if empty && !compact {
                HStack(spacing:9){suggestions}.padding(.top,18)
                Spacer(minLength:0)
            }
            if !empty && !compact {Text("Check important answers.").font(.caption).foregroundStyle(.secondary).padding(.vertical,9)}
        }.padding(.bottom,compact ? 10:6).frame(maxWidth:.infinity,maxHeight:.infinity)
        #if os(macOS)
        .onChange(of:s.draft.isEmpty){_,empty in
            guard !empty,s.useQwen,!s.busy,s.mode == .chat else{return}
            s.warmUp()
        }
        #endif
        .onChange(of:s.selected){s.draft="";s.attached=nil;s.mode = .chat;s.fresh=nil}
        #if os(iOS)
        .onReceive(NotificationCenter.default.publisher(for:UIApplication.didReceiveMemoryWarningNotification)){_ in
            // A reply in progress checks its own memory. Stopping it here would lose the answer.
            if !s.busy {s.freeMemory()}
        }
        .onChange(of:focused){if focused {s.warmUp()}}
        #endif
        .onAppear{
            #if os(macOS)
            focused=true
            #else
            s.warmUp()
            #endif
        }
    }
    // Tutor.js gives each of these its own instructions.
    static let starters=["Teach me about ","I’m curious about ","Help me plan "]
    @ViewBuilder var suggestions:some View {
        suggestion("Learn","graduationcap",Self.starters[0])
        suggestion("Explore","safari",Self.starters[1])
        suggestion("Plan","list.bullet",Self.starters[2])
    }
    func suggestion(_ title:String,_ icon:String,_ prompt:String)->some View {
        Button {
            // Keeps a topic that is already typed.
            let topic=Self.starters.first{s.draft.hasPrefix($0)}.map{String(s.draft.dropFirst($0.count))} ?? s.draft
            s.mode = .chat;s.draft=prompt+topic;focused=true
        } label:{
            HStack(spacing:6){Image(systemName:icon).foregroundStyle(sky);Text(title)}
                .font(ChatType.small).fixedSize().padding(.vertical,10).padding(.horizontal,13)
                .overlay(Capsule().stroke(.secondary.opacity(0.2)))
        }.buttonStyle(.plain)
    }
    var composer:some View {
        VStack(spacing:compact ? 9:14){
            #if os(iOS)
            if s.current?.turns.last?.label=="Choose an area" && s.mode == .chat {
                LocationButton(.shareCurrentLocation){s.locate()}.labelStyle(.titleAndIcon).frame(height:44)
            }
            if let bytes=s.attached,let preview=UIImage(data:bytes) {
                HStack(spacing:10) {
                    Image(uiImage:preview).resizable().scaledToFill().frame(width:72,height:72).clipShape(RoundedRectangle(cornerRadius:14))
                        .accessibilityLabel("Attached photo")
                        .overlay(alignment:.topTrailing) {
                            Button {s.attached=nil} label:{
                                Image(systemName:"xmark").font(.system(size:11,weight:.bold)).foregroundStyle(.white).frame(width:22,height:22).background(.black.opacity(0.65),in:Circle())
                                    .padding(4).frame(width:44,height:44,alignment:.topTrailing).contentShape(Rectangle())
                            }.accessibilityLabel("Remove photo")
                        }
                    if !s.useQwen {Text("Text recognition only").font(ChatType.caption).foregroundStyle(.secondary)}
                    Spacer()
                }.padding(.horizontal,4)
            }
            #endif
            TextField(s.mode == .practice ? "Try: graph y = x^2" : s.mode == .quiz ? "Paste a question and choices A–D" : s.mode == .chat ? "Ask Athena" : (s.mode == .search ? "Search your files" : "Ask about your files"),text:$s.draft,axis:.vertical)
                .lineLimit(1...6).font(ChatType.body).textFieldStyle(.plain).focused($focused)
                .padding(.horizontal,8).padding(.top,6)
                #if os(macOS)
                .onKeyPress(.return){
                    if NSEvent.modifierFlags.contains(.shift){return .ignored}
                    s.send();return .handled
                }
                #endif
            HStack(spacing:12){
                if s.importing {ProgressView().controlSize(.small)}
                else {
                    #if os(iOS)
                    Button {focused=false;adding=true} label:{plus}.accessibilityLabel("Add a photo or file").disabled(s.busy)
                    .options("Add to chat",isPresented:$adding,onDismiss:{next?();next=nil}) {
                        // Each picker opens once this menu has closed. A picker inside the menu closed along with it.
                        OptionRow(title:"Photos",icon:"photo.on.rectangle"){next={choosing=true};adding=false}
                        if UIImagePickerController.isSourceTypeAvailable(.camera) {OptionRow(title:"Camera",icon:"camera"){next={
                            if [.denied,.restricted].contains(AVCaptureDevice.authorizationStatus(for:.video)) {s.notice="Camera access is off. Turn it on in Settings > Athena."} else {s.camera=true}
                        };adding=false}}
                        OptionRow(title:"Files",icon:"doc"){next={s.load()};adding=false}
                    }
                    .photosPicker(isPresented:$choosing,selection:$s.photo,matching:.images)
                    .onChange(of:s.photo) {
                        guard let choice=s.photo else{return}
                        s.importing=true
                        Task {
                            defer {s.photo=nil;s.importing=false}
                            do {
                                guard let bytes=try await choice.loadTransferable(type:Data.self) else{throw CocoaError(.fileReadUnknown)}
                                let task=Task<Data,Error>.detached {try smallImage(bytes)}
                                s.attached=try await task.value
                                s.mode = .chat
                            } catch {s.notice=error.localizedDescription}
                        }
                    }
                    #else
                    Button {s.load()} label:{plus}.help("Import files").accessibilityLabel("Import files").disabled(s.busy)
                    #endif
                }
                Button {focused=false;tools=true} label:{
                    HStack(spacing:6) {
                        ChatGlyph(.tools)
                        if s.mode != .chat {Text(s.mode.rawValue).font(.subheadline.weight(.medium)).lineLimit(1)}
                    }.foregroundStyle(s.mode == .chat ? Color.primary:sky)
                    .frame(minWidth:44,minHeight:44).contentShape(Rectangle())
                }.accessibilityLabel("Mode: "+s.mode.rawValue).disabled(s.busy || s.importing || s.attached != nil)
                .options("Tools",isPresented:$tools) {
                    ForEach(Mode.allCases,id:\.self) {mode in
                        OptionRow(title:mode.rawValue,detail:mode.detail,icon:mode.icon,selected:s.mode==mode){s.mode=mode;tools=false}
                    }
                }
                if s.mode != .chat {
                    Button {s.mode = .chat} label:{Image(systemName:"xmark.circle.fill").foregroundStyle(.secondary).frame(width:32,height:44)}
                        .disabled(s.busy).accessibilityLabel("Return to chat")
                }
                Spacer(minLength:0)
                #if os(iOS)
                if focused && s.mode == .chat {Button{focused=false} label:{Image(systemName:"keyboard.chevron.compact.down").frame(width:38,height:44)}.accessibilityLabel("Dismiss keyboard")}
                #endif
                Button {if s.busy{s.stop()}else{if compact {focused=false};s.send()}} label:{
                    Group {if s.busy {RoundedRectangle(cornerRadius:3).frame(width:15,height:15)} else {ChatGlyph(.send)}}.foregroundStyle(.white).frame(width:compact ? 44:37,height:compact ? 44:37).background(sky,in:Circle())
                }.disabled(s.importing || (!s.busy && s.draft.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty))
                .accessibilityLabel(s.busy ? "Stop generating":"Send message")
            }.buttonStyle(.plain)
        }.padding(compact ? 10:13)
            .background(.background,in:RoundedRectangle(cornerRadius:28))
            .shadow(color:Color.black.opacity(scheme == .dark ? 0.2:0.07),radius:13,y:4)
            .overlay(RoundedRectangle(cornerRadius:28).stroke(.secondary.opacity(0.24)))
            .frame(maxWidth:730).padding(.horizontal,16)
    }
    var plus:some View {ChatGlyph(.attach).frame(width:compact ? 44:35,height:compact ? 44:35).background(.quaternary,in:Circle())}
}
