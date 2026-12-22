import SwiftUI

struct AthenaBrand:View {
    var body:some View {
        HStack(spacing:6) {
            Path { p in
                p.move(to:CGPoint(x:0,y:19))
                for (x,y) in [(9,1),(12,1),(21,19),(16,19),(10.5,7),(5,19)] as [(CGFloat,CGFloat)] {p.addLine(to:CGPoint(x:x,y:y))}
                p.closeSubpath()
                p.move(to:CGPoint(x:8,y:19))
                p.addLine(to:CGPoint(x:10.5,y:13))
                p.addLine(to:CGPoint(x:13,y:19))
                p.closeSubpath()
            }.fill().frame(width:21,height:20).accessibilityHidden(true)
            Text("Athena").font(.system(size:19,weight:.semibold)).tracking(-0.55)
        }.foregroundStyle(.primary)
    }
}

struct ChatGlyph:View {
    enum Kind {case history,compose,send,tools,attach}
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
            case .history:line([(3,8),(21,8)]);line([(3,16),(15,16)])
            case .compose:
                line([(14,4),(7,4)])
                p.addQuadCurve(to:CGPoint(x:3,y:8),control:CGPoint(x:3,y:4))
                p.addLine(to:CGPoint(x:3,y:17))
                p.addQuadCurve(to:CGPoint(x:7,y:21),control:CGPoint(x:3,y:21))
                p.addLine(to:CGPoint(x:16,y:21))
                p.addQuadCurve(to:CGPoint(x:20,y:17),control:CGPoint(x:20,y:21))
                p.addLine(to:CGPoint(x:20,y:11))
                line([(10,14),(11,11),(19,3),(21,5),(13,13),(10,14)])
            case .send:line([(5,11),(12,4),(19,11)]);line([(12,4),(12,20)])
            case .attach:line([(4,12),(20,12)]);line([(12,4),(12,20)])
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
