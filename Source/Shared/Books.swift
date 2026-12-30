import SwiftUI

struct AthenaBrand:View {
    var body:some View {
        Text("Athena").font(.system(size:19,weight:.semibold)).tracking(-0.55).foregroundStyle(.primary)
    }
}

// The logo from the app icon, without its blue square.
struct AthenaMark:Shape {
    func path(in rect:CGRect)->Path {
        var p=Path()
        func at(_ x:CGFloat,_ y:CGFloat)->CGPoint {CGPoint(x:x,y:y)}
        p.move(to:at(185,760))
        p.addLine(to:at(306,555))
        p.addCurve(to:at(455,403),control1:at(352,478),control2:at(400,433))
        p.addLine(to:at(655,302))
        p.addCurve(to:at(750,243),control1:at(690,284),control2:at(722,265))
        p.addCurve(to:at(628,419),control1:at(708,315),control2:at(688,362))
        p.addLine(to:at(400,617))
        p.addLine(to:at(242,760))
        p.closeSubpath()
        p.move(to:at(337,707))
        p.addCurve(to:at(462,602),control1:at(379,674),control2:at(421,638))
        p.addLine(to:at(565,509))
        p.addCurve(to:at(682,508),control1:at(618,461),control2:at(657,466))
        p.addCurve(to:at(835,760),control1:at(733,595),control2:at(783,680))
        p.addLine(to:at(669,760))
        p.addLine(to:at(577,667))
        p.addCurve(to:at(436,652),control1:at(530,620),control2:at(493,623))
        p.addCurve(to:at(337,707),control1:at(400,670),control2:at(368,689))
        p.closeSubpath()
        // The drawing spans 185...835 by 243...760 in the 1024-point icon.
        let scale=min(rect.width/650,rect.height/517)
        return p.applying(CGAffineTransform(translationX:rect.midX,y:rect.midY).scaledBy(x:scale,y:scale).translatedBy(x:-510,y:-501.5))
    }
}
// The logo on the home screen. It sweeps in, blue light moves through it for a few seconds, then it rests.
struct AthenaGlow:View {
    // Short on iPhone, where the model is loading on the same chip.
    #if os(iOS)
    static let length=4.0
    #else
    static let length=9.0
    #endif
    // The app icon's own blues, corner to corner, with a lighter one in the middle to move around.
    static let blues=[(0,0.76),(0,0.65),(0,0.56),(0,0.65),(0.2,0.8),(0,0.5),(0,0.57),(0,0.5),(0,0.44)].map{Color(red:$0.0,green:$0.1,blue:1)}
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start=Date.now
    @State private var resting=false
    var body:some View {
        TimelineView(.animation(minimumInterval:1.0/30,paused:resting || reduceMotion)) {clock in
            let t=resting || reduceMotion ? Self.length:min(Self.length,max(0,clock.date.timeIntervalSince(start)))
            let enter=1-pow(1-min(1,t/1.1),3)
            // Fades to nothing, so the light settles instead of stopping short.
            let move=pow(cos(t/Self.length * .pi/2),2)
            let light=MeshGradient(width:3,height:3,points:[
                [0,0],[0.5,0],[1,0],
                [0,Float(0.5+0.28*move*sin(t*1.3))],[Float(0.5+0.32*move*cos(t*1.7)),Float(0.5+0.3*move*sin(t*2.1))],[1,Float(0.5+0.28*move*cos(t*1.5))],
                [0,1],[0.5,1],[1,1]
            ],colors:Self.blues)
            ZStack {
                light.mask(AthenaMark()).blur(radius:16).opacity(enter*(0.22+0.4*move))
                light.mask(AthenaMark()).mask {
                    // Reveals the logo from its foot to its tip.
                    LinearGradient(stops:[.init(color:.black,location:max(0,enter*1.3-0.3)),.init(color:.clear,location:max(0.001,enter*1.3))],startPoint:.bottomLeading,endPoint:.topTrailing)
                        .opacity(enter<1 ? 1:0).overlay(Color.black.opacity(enter<1 ? 0:1))
                }
            }.scaleEffect(0.86+0.14*enter)
        }.frame(width:78,height:62)
        .task {
            start = .now
            try? await Task.sleep(for:.seconds(Self.length))
            if !Task.isCancelled {resting=true}
        }
        .accessibilityHidden(true)
    }
}

struct ChatGlyph:View {
    enum Kind {case history,compose,send,tools,attach,copy,retry,voice,share}
    let kind:Kind
    init(_ kind:Kind){self.kind=kind}
    var body:some View {
        Path { p in
            func line(_ points:[(CGFloat,CGFloat)]) {
                for (index,point) in points.enumerated() {
                    let v=CGPoint(x:point.0,y:point.1)
                    if index==0 {p.move(to:v)} else {p.addLine(to:v)}
                }
            }
            switch kind {
            case .copy:
                p.addRoundedRect(in:CGRect(x:8,y:8,width:12,height:13),cornerSize:CGSize(width:3,height:3))
                p.move(to:CGPoint(x:4,y:15))
                p.addLine(to:CGPoint(x:4,y:6))
                p.addQuadCurve(to:CGPoint(x:7,y:3),control:CGPoint(x:4,y:3))
                p.addLine(to:CGPoint(x:15,y:3))
            case .retry:
                p.addArc(center:CGPoint(x:12,y:12),radius:8,startAngle:.degrees(-40),endAngle:.degrees(-345),clockwise:true)
                line([(14,7),(20,7),(20,1.5)])
            case .voice:
                for (x,h) in [(4,2),(8,6),(12,9),(16,5),(20,2)] {
                    line([(CGFloat(x),CGFloat(12-h)),(CGFloat(x),CGFloat(12+h))])
                }
            case .share:
                line([(7,8),(12,3),(17,8)]);line([(12,3),(12,15)])
                line([(4,12),(4,19),(6,21),(18,21),(20,19),(20,12)])
            case .history:line([(3,8),(21,8)]);line([(3,16),(15,16)])
            case .send:line([(5,11),(12,4),(19,11)]);line([(12,4),(12,20)])
            case .attach:line([(4,12),(20,12)]);line([(12,4),(12,20)])
            case .compose:
                // An open rounded square with a pencil across its corner.
                p.move(to:CGPoint(x:12,y:4))
                for (a,b) in [((3.5,4),(3.5,20.5)),((3.5,20.5),(20,20.5)),((20,20.5),(20,12))] {
                    p.addArc(tangent1End:CGPoint(x:a.0,y:a.1),tangent2End:CGPoint(x:b.0,y:b.1),radius:4.5)
                }
                p.addLine(to:CGPoint(x:20,y:12))
                line([(9.5,14.5),(10.2,11.2),(18.4,3),(21,5.6),(12.8,13.8),(9.5,14.5)])
            case .tools:
                line([(3,8),(7,8)]);line([(12,8),(21,8)])
                line([(3,16),(12,16)]);line([(17,16),(21,16)])
                p.addEllipse(in:CGRect(x:7,y:5.5,width:5,height:5))
                p.addEllipse(in:CGRect(x:12,y:13.5,width:5,height:5))
            }
        }.stroke(style:StrokeStyle(lineWidth:1.85,lineCap:.round,lineJoin:.round))
        .frame(width:24,height:24)
    }
}
