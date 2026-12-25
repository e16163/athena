import SwiftUI
struct Sidebar:View {
    @ObservedObject var s:Store
    #if os(iOS)
    @State private var swiped:UUID?
    #endif
    var chats:[Chat] {s.data.chats.filter{$0.matches(s.filter)}}
    var body:some View {
        VStack(alignment:.leading,spacing:0) {
            #if os(iOS)
            HStack {
                Text("Chats").font(ChatType.heading).tracking(-0.65).accessibilityAddTraits(.isHeader)
                Spacer()
                Button {s.new();s.history=false} label:{ChatGlyph(.compose).frame(width:44,height:44).contentShape(Rectangle())}.buttonStyle(.plain).disabled(s.busy).accessibilityLabel("New chat")
            }.padding(.leading,20).padding(.trailing,10).padding(.bottom,6)
            #else
            Button {s.new()} label:{
                HStack(spacing:10) {ChatGlyph(.compose);Text("New chat").font(ChatType.action);Spacer()}
                    .padding(11).background(sky.opacity(0.11),in:RoundedRectangle(cornerRadius:11))
            }.keyboardShortcut("n").buttonStyle(.plain).disabled(s.busy).padding(.horizontal,12).padding(.vertical,10)
            #endif
            HStack(spacing:8) {
                Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
                TextField("Search",text:$s.filter).textFieldStyle(.plain).font(ChatType.small).autocorrectionDisabled()
                if !s.filter.isEmpty {
                    Button {s.filter=""} label:{Image(systemName:"xmark.circle.fill").foregroundStyle(.secondary)}.buttonStyle(.plain).accessibilityLabel("Clear search")
                }
            }.padding(.horizontal,12).frame(minHeight:40).background(Color.secondary.opacity(0.11),in:RoundedRectangle(cornerRadius:12)).padding(.horizontal,12).padding(.bottom,8)
            #if os(iOS)
            ScrollView {
                LazyVStack(spacing:2) {ForEach(chats) {ChatRow(chat:$0,s:s,swiped:$swiped)}}.padding(.horizontal,10)
            }.scrollDismissesKeyboard(.immediately)
            .overlay {if chats.isEmpty {Text("No chats found").font(ChatType.small).foregroundStyle(.secondary)}}
            // Closing the list also puts away any open Share and Delete buttons.
            .onChange(of:s.history){swiped=nil}
            #else
            List(chats) {c in
                Button {s.selected=c.id} label:{
                    Text(c.title).font(ChatType.small).lineLimit(1).frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,10).padding(.vertical,12)
                        .background(s.selected==c.id ? Color.secondary.opacity(0.13):.clear,in:RoundedRectangle(cornerRadius:11)).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(s.selected==c.id ? .isSelected:[])
                .listRowInsets(EdgeInsets(top:1,leading:10,bottom:1,trailing:10)).listRowSeparator(.hidden).listRowBackground(Color.clear)
                .swipeActions(edge:.trailing,allowsFullSwipe:false) {
                    Button("Delete",systemImage:"trash"){s.deleting=c.id}.tint(.red)
                }
                .contextMenu {
                    Button("Delete",systemImage:"trash",role:.destructive){s.deleting=c.id}
                }
            }.listStyle(.plain).scrollContentBackground(.hidden).environment(\.defaultMinListRowHeight,10).disabled(s.busy)
            .overlay {if chats.isEmpty {Text("No chats found").font(ChatType.small).foregroundStyle(.secondary)}}
            #endif
            HStack {
                Label(s.data.docs.isEmpty ? "On device" : "\(s.data.docs.count) saved passage\(s.data.docs.count == 1 ? "" : "s")",systemImage:s.data.docs.isEmpty ? "lock":"doc")
                Spacer()
                if !s.data.docs.isEmpty {Button{s.clearing=true} label:{Image(systemName:"trash").frame(width:44,height:36)}.buttonStyle(.plain).accessibilityLabel("Clear imported files").disabled(s.busy || s.importing)}
            }.font(ChatType.small).foregroundStyle(.secondary).padding(.horizontal,20).padding(.top,10).padding(.bottom,10)
        }
        .alert("Delete this chat?",isPresented:Binding(get:{s.deleting != nil},set:{if !$0{s.deleting=nil}}),presenting:s.deleting) {id in
            Button("Delete",role:.destructive){s.delete(id)}
            Button("Cancel",role:.cancel){}
        } message:{id in Text(s.data.chats.first{$0.id==id}?.title ?? "")}
        .confirmationDialog("Remove imported text? Quotes in chats will remain.",isPresented:$s.clearing,titleVisibility:.visible){Button("Clear imported files",role:.destructive){s.clear()}}
    }
}
#if os(iOS)
// Swiping left narrows the row to make room for its buttons, so the title stays in view beside them.
struct ChatRow:View {
    let chat:Chat
    @ObservedObject var s:Store
    @Binding var swiped:UUID?
    @State private var drag:CGFloat?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var open:Bool {swiped==chat.id}
    var room:CGFloat {chat.turns.isEmpty ? 50:100}
    var body:some View {
        let shown=drag ?? (open ? room:0)
        HStack(spacing:0) {
            Button {
                if swiped != nil {settle(nil)} else {s.selected=chat.id;s.history=false}
            } label:{
                Text(chat.title).font(ChatType.small).lineLimit(1).frame(maxWidth:.infinity,minHeight:44,alignment:.leading).padding(.horizontal,12)
                    .background(s.selected==chat.id ? Color.secondary.opacity(0.15):.clear,in:RoundedRectangle(cornerRadius:13)).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityAddTraits(s.selected==chat.id ? .isSelected:[])
            .accessibilityActions {
                if !chat.turns.isEmpty {Button("Share"){s.shared=chat.exportText}}
                Button("Delete"){s.deleting=chat.id}
            }
            HStack(spacing:6) {
                if !chat.turns.isEmpty {action("Share",sky){s.shared=chat.exportText} icon:{ChatGlyph(.share).scaleEffect(0.8)}}
                action("Delete",.red){s.deleting=chat.id} icon:{Image(systemName:"trash").font(.system(size:16,weight:.medium))}
            }.padding(.leading,6).frame(width:room,alignment:.leading).frame(width:shown,alignment:.leading).clipped()
            .opacity(shown/room).accessibilityHidden(true)
        }
        .contextMenu {
            if !chat.turns.isEmpty {Button("Share",systemImage:"square.and.arrow.up"){s.shared=chat.exportText}}
            Button("Delete",systemImage:"trash",role:.destructive){s.deleting=chat.id}
        }
        .disabled(s.busy)
        .gesture(SidePan(name:SidePan.row,starts:{!s.busy && (open ? $0>0:$0<0)},moved:{drag=min(max((open ? room:0)-$0,0),room)}) {move,speed in
            settle((open ? room:0)-move-speed*0.15>room/2 ? chat.id:open ? nil:swiped)
        })
    }
    func settle(_ id:UUID?) {
        withAnimation(reduceMotion ? nil:.spring(duration:0.3,bounce:0)) {drag=nil;swiped=id}
    }
    func action(_ name:String,_ tint:Color,_ run:@escaping ()->Void,@ViewBuilder icon:()->some View)->some View {
        Button {settle(nil);run()} label:{
            icon().foregroundStyle(tint).frame(width:44,height:44).background(tint.opacity(0.14),in:RoundedRectangle(cornerRadius:13)).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(name)
    }
}
#endif
