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
// A sideways swipe. Vertical scrolling, and tables or code that can still scroll that way, keep their own gestures.
struct SidePan:UIGestureRecognizerRepresentable {
    static let row="row"
    var name:String?=nil
    let starts:(CGFloat)->Bool
    let moved:(CGFloat)->Void
    let ended:(CGFloat,CGFloat)->Void
    func makeCoordinator(converter:CoordinateSpaceConverter)->Coordinator {Coordinator(starts)}
    func makeUIGestureRecognizer(context:Context)->UIPanGestureRecognizer {
        let pan=UIPanGestureRecognizer()
        pan.maximumNumberOfTouches=1
        pan.name=name
        pan.delegate=context.coordinator
        return pan
    }
    func updateUIGestureRecognizer(_ pan:UIPanGestureRecognizer,context:Context){context.coordinator.starts=starts}
    func handleUIGestureRecognizerAction(_ pan:UIPanGestureRecognizer,context:Context) {
        switch pan.state {
        // Starts from where the swipe is recognised, so nothing jumps to catch up with the finger.
        case .began:pan.setTranslation(.zero,in:pan.view)
        case .changed:moved(pan.translation(in:pan.view).x)
        case .ended:ended(pan.translation(in:pan.view).x,pan.velocity(in:pan.view).x)
        case .cancelled:ended(0,0)
        default:break
        }
    }
    final class Coordinator:NSObject,UIGestureRecognizerDelegate {
        var starts:(CGFloat)->Bool
        init(_ starts:@escaping (CGFloat)->Bool){self.starts=starts}
        func gestureRecognizerShouldBegin(_ gesture:UIGestureRecognizer)->Bool {
            guard let pan=gesture as? UIPanGestureRecognizer,let root=pan.view else{return false}
            let speed=pan.velocity(in:root)
            guard abs(speed.x)>abs(speed.y),starts(speed.x) else{return false}
            var view=root.hitTest(pan.location(in:root),with:nil)
            while let here=view {
                if let scroll=here as? UIScrollView,scroll.contentSize.width>scroll.bounds.width+1 {
                    let x=scroll.contentOffset.x+scroll.adjustedContentInset.left
                    if speed.x>0 ? x>1:x<scroll.contentSize.width-scroll.bounds.width-1 {return false}
                }
                view=here.superview
            }
            return true
        }
        func gestureRecognizer(_ gesture:UIGestureRecognizer,shouldRequireFailureOf other:UIGestureRecognizer)->Bool {
            gesture.name != SidePan.row && other.name==SidePan.row
        }
        func gestureRecognizer(_ gesture:UIGestureRecognizer,shouldBeRequiredToFailBy other:UIGestureRecognizer)->Bool {
            other is UIPanGestureRecognizer && other.view is UIScrollView
        }
    }
}
// The chat list sits under the page. Swipe right anywhere to slide the page off it, and left to put it back.
struct Drawer<Menu:View,Page:View>:View {
    @Binding var open:Bool
    @ViewBuilder let menu:Menu
    @ViewBuilder let page:Page
    @State private var drag:CGFloat?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body:some View {
        GeometryReader {space in
            let width=min(330,space.size.width*0.85)
            let shown=drag ?? (open ? width:0)
            // Only the slide is animated. Animating the page itself made a newly picked chat flicker on the way in.
            let motion:Animation?=drag != nil || reduceMotion ? nil:.spring(duration:0.36,bounce:0)
            ZStack(alignment:.leading) {
                menu.frame(width:width).accessibilityHidden(!open).accessibilityAction(.escape){open=false}
                    .animation(motion){$0.offset(x:(shown-width)*0.22)}
                page.background(Color(.systemBackground),ignoresSafeAreaEdges:.all).accessibilityHidden(open)
                    .animation(motion){$0.modifier(Slide(shown:shown,width:width){open=false})}
            }
            .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.leading)
            .background(Color(.secondarySystemBackground),ignoresSafeAreaEdges:.all)
            .gesture(SidePan(starts:{open ? $0<0:$0>0},moved:{move in
                // Lets the spring carry on at the finger's speed.
                var track=Transaction();track.tracksVelocity=true
                withTransaction(track){drag=min(max((open ? width:0)+move,0),width)}
            }) {move,speed in
                open=(open ? width:0)+move+speed*0.15>width/2
                drag=nil
            })
        }
        .onChange(of:open){UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),to:nil,from:nil,for:nil)}
    }
}
struct Slide:ViewModifier,Animatable {
    var shown:CGFloat
    let width:CGFloat
    let close:()->Void
    var animatableData:CGFloat {get{shown} set{shown=newValue}}
    func body(content:Content)->some View {
        let edge=RoundedRectangle(cornerRadius:min(44,max(0,shown)),style:.continuous)
        content.overlay {
            Color.clear.contentShape(Rectangle()).ignoresSafeArea().onTapGesture(perform:close)
                .allowsHitTesting(shown>0).accessibilityHidden(shown==0)
                .accessibilityLabel("Close chats").accessibilityAddTraits(.isButton)
        }
        .mask {edge.ignoresSafeArea()}
        .overlay {edge.stroke(Color.primary.opacity(0.14*shown/width)).ignoresSafeArea().allowsHitTesting(false)}
        .offset(x:shown)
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
        // Gets the model ready again if the phone dropped it while the app was away.
        .onReceive(NotificationCenter.default.publisher(for:UIApplication.didBecomeActiveNotification)){_ in s.warmUp()}
        .onChange(of:s.history){if !s.history {s.filter=""}}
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
