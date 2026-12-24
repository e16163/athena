import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct Camera: UIViewControllerRepresentable {
    @ObservedObject var store:Store
    func makeCoordinator()->Coordinator {Coordinator(store)}
    func makeUIViewController(context:Context)->UIImagePickerController {
        let p=UIImagePickerController()
        p.sourceType = .camera
        p.delegate=context.coordinator
        return p
    }
    func updateUIViewController(_ p:UIImagePickerController,context:Context){}
    @MainActor final class Coordinator:NSObject,UINavigationControllerDelegate,UIImagePickerControllerDelegate {
        let s:Store
        init(_ store:Store){s=store}
        func imagePickerControllerDidCancel(_ picker:UIImagePickerController){s.camera=false}
        func imagePickerController(_ picker:UIImagePickerController,didFinishPickingMediaWithInfo info:[UIImagePickerController.InfoKey:Any]){
            s.camera=false
            guard let image=info[.originalImage] as? UIImage else{return}
            let scale=min(1,2000/max(image.size.width,image.size.height))
            let size=CGSize(width:image.size.width*scale,height:image.size.height*scale)
            let format=UIGraphicsImageRendererFormat()
            format.scale=1
            let jpg=UIGraphicsImageRenderer(size:size,format:format).jpegData(withCompressionQuality:0.88){_ in image.draw(in:CGRect(origin:.zero,size:size))}
            do {s.attached=try smallImage(jpg);s.mode = .chat}
            catch {s.notice=error.localizedDescription}
        }
    }
}
// The chat list slides in from the left. Swipe right from the edge to open it, and left to close it.
struct Drawer<Menu:View,Page:View>:View {
    @Binding var open:Bool
    @ViewBuilder let menu:Menu
    @ViewBuilder let page:Page
    @GestureState private var drag:CGFloat=0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body:some View {
        GeometryReader {space in
            let width=min(330,space.size.width*0.85)
            let shown=min(max((open ? width:0)+drag,0),width)
            ZStack(alignment:.leading) {
                page.offset(x:shown).accessibilityHidden(open)
                    .overlay {
                        if shown>0 {
                            Color.black.opacity(0.28*shown/width).ignoresSafeArea().offset(x:shown).onTapGesture{open=false}
                                .accessibilityLabel("Close chats").accessibilityAddTraits(.isButton)
                        }
                    }
                menu.frame(width:width).background(Color(.systemBackground),ignoresSafeAreaEdges:.all)
                    .offset(x:shown-width).accessibilityHidden(!open).accessibilityAction(.escape){open=false}
            }
            .simultaneousGesture(DragGesture(minimumDistance:18).updating($drag){move,state,_ in
                guard sideways(move,width) else{return}
                state=move.translation.width
            }.onEnded {move in
                guard sideways(move,width) else{return}
                open=(open ? width:0)+move.predictedEndTranslation.width>width/2
            })
            .animation(reduceMotion ? nil:.interactiveSpring(response:0.32,dampingFraction:0.9),value:open)
            .animation(reduceMotion ? nil:.interactiveSpring(response:0.32,dampingFraction:0.9),value:drag==0)
        }
        .onChange(of:open){UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),to:nil,from:nil,for:nil)}
    }
    // Swiping left on a chat shows its buttons, so only the page beside the list closes the drawer.
    func sideways(_ move:DragGesture.Value,_ width:CGFloat)->Bool {
        abs(move.translation.width)>abs(move.translation.height) && (open ? move.startLocation.x>width-24 : move.startLocation.x<70)
    }
}
struct PhoneContent:View {
    @StateObject var s=Store()
    @State private var models=false
    var body:some View {
        Drawer(open:$s.history) {Sidebar(s:s)} page:{
        NavigationStack {
            Conversation(s:s)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement:.principal){
                        Button {models=true} label:{
                            VStack(spacing:0) {
                                AthenaBrand()
                                HStack(spacing:3) {Text(s.useQwen ? "Aether":"Apple · on device");Image(systemName:"chevron.down").imageScale(.small)}
                                    .font(ChatType.caption).foregroundStyle(.secondary)
                            }
                        }.buttonStyle(.plain).disabled(s.busy).accessibilityHint("Choose an offline model")
                    }
                    ToolbarItem(placement:.topBarLeading){
                        Button {s.history=true} label:{ChatGlyph(.history)}.accessibilityLabel("Chats")
                    }
                    ToolbarItem(placement:.topBarTrailing){
                        Button {s.new()} label:{ChatGlyph(.compose)}.disabled(s.busy).accessibilityLabel("New chat")
                    }
                }
        }
        }.tint(.primary)
        .onChange(of:s.history){if s.history {s.nameChats()} else {s.filter=""}}
        .options("Model",isPresented:$models) {
            OptionRow(title:"Aether",detail:"Best answers, works offline",icon:"cpu",selected:s.useQwen){s.systemOnly=false;models=false;s.warmUp()}
            OptionRow(title:"Apple",detail:s.available ? "Built into your iPhone":"Turn on Apple Intelligence to use it",icon:"apple.logo",selected:s.systemOnly){
                s.systemOnly=true;s.tutor.unload();models=false
            }.disabled(!s.available)
        }
        .sheet(isPresented:Binding(get:{s.shared != nil},set:{if !$0{s.shared=nil}})){ShareSheet(text:s.shared ?? "").presentationDetents([.medium,.large])}
        .fullScreenCover(isPresented:$s.camera){Camera(store:s).ignoresSafeArea()}
        .fileImporter(isPresented:$s.picker,allowedContentTypes:[.json,.plainText,.pdf,.jpeg,.png,.heic,UTType(filenameExtension:"md") ?? .plainText],allowsMultipleSelection:true){result in
            do {s.ingest(try result.get())} catch {s.notice=error.localizedDescription}
        }
        .alert("Athena",isPresented:Binding(get:{!s.notice.isEmpty},set:{if !$0{s.notice=""}})){Button("OK"){s.notice=""}} message:{Text(s.notice)}
    }
}
@main struct PhoneApp:App {
    var body:some Scene {WindowGroup {PhoneContent()}}
}
