import SwiftUI
struct Sidebar:View {
    @ObservedObject var s:Store
    var body:some View {
        VStack(alignment:.leading,spacing:13) {
            Button {s.new();s.history=false} label:{
                HStack(spacing:10) {ChatGlyph(.compose);Text("New chat").font(ChatType.action);Spacer()}
                    .padding(11).background(sky.opacity(0.11),in:RoundedRectangle(cornerRadius:11))
            }.keyboardShortcut("n").buttonStyle(.plain).disabled(s.busy).padding(.horizontal,12)
            HStack{Image(systemName:"magnifyingglass");TextField("Search chats",text:$s.filter).textFieldStyle(.plain)}.foregroundStyle(.secondary).padding(.horizontal,21)
            Text("Recent").font(ChatType.caption).foregroundStyle(.secondary).padding(.leading,21).padding(.top,13)
            ScrollView {
                LazyVStack(spacing:3){
                    ForEach(s.data.chats.filter{c in s.filter.isEmpty || c.turns.contains{$0.text.localizedCaseInsensitiveContains(s.filter)}}){c in
                        Button {s.selected=c.id;s.history=false} label:{
                            Text(c.title).font(ChatType.small).lineLimit(1).frame(maxWidth:.infinity,alignment:.leading).padding(10)
                                .background(s.selected==c.id ? Color.secondary.opacity(0.11):.clear,in:RoundedRectangle(cornerRadius:9)).contentShape(Rectangle())
                        }.buttonStyle(.plain).contextMenu{
                            Button("Delete chat",role:.destructive){s.deleting=c.id}
                        }
                    }
                }.padding(.horizontal,10)
            }.disabled(s.busy)
            Divider()
            HStack {
                Label("On device",systemImage:"lock").font(.callout.weight(.medium))
                Spacer()
                if !s.data.docs.isEmpty {Button{s.clearing=true} label:{Image(systemName:"trash")}.buttonStyle(.plain).accessibilityLabel("Clear imported files").disabled(s.busy || s.importing)}
            }.padding(.horizontal,18)
            Text(s.data.docs.isEmpty ? "No files imported" : "\(s.data.docs.count) saved passage\(s.data.docs.count == 1 ? "" : "s")")
                .font(.caption).foregroundStyle(.secondary).padding(.horizontal,18)
        }.padding(.vertical,14)
        .confirmationDialog("Delete this conversation?",isPresented:Binding(get:{s.deleting != nil},set:{if !$0{s.deleting=nil}}),presenting:s.deleting){id in Button("Delete chat",role:.destructive){s.delete(id)}}
        .confirmationDialog("Remove imported text? Quotes in chats will remain.",isPresented:$s.clearing,titleVisibility:.visible){Button("Clear imported files",role:.destructive){s.clear()}}
    }
}
