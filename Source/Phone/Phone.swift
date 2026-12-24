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
struct PhoneContent:View {
    @StateObject var s=Store()
    var body:some View {
        NavigationStack {
            Conversation(s:s)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement:.principal){
                        Menu {
                            Button {
                                s.systemOnly=false
                            } label: { Label("Aether · 4B",systemImage:s.useQwen ? "checkmark":"cpu") }
                            Button {
                                s.systemOnly=true
                                s.tutor.unload()
                            } label: { Label("Apple · on device",systemImage:s.systemOnly ? "checkmark":"apple.logo") }
                            .disabled(!s.available)
                        } label: {
                            VStack(spacing:0) {
                                AthenaBrand()
                                Text(s.useQwen ? "Aether ⌄":"Apple · on device ⌄")
                                    .font(.caption2).foregroundStyle(.secondary)
                            }
                        }.disabled(s.busy).accessibilityHint("Choose an offline model")
                    }
                    ToolbarItem(placement:.topBarLeading){
                        Button {s.history=true} label:{ChatGlyph(.history)}.accessibilityLabel("Chat history")
                    }
                    ToolbarItem(placement:.topBarTrailing){
                        if let chat=s.current,!chat.turns.isEmpty, !s.busy {
                            ShareLink(item:chat.exportText){ChatGlyph(.share)}.accessibilityLabel("Share conversation")
                        }
                    }
                    ToolbarItem(placement:.topBarTrailing){
                        Button {s.new()} label:{ChatGlyph(.compose)}.disabled(s.busy).accessibilityLabel("New chat")
                    }
                }
        }.tint(.primary)
        .sheet(isPresented:$s.history){NavigationStack{Sidebar(s:s).navigationTitle("Chats").toolbar{Button("Done"){s.history=false}}}.tint(sky)}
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
