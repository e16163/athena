import SwiftUI

struct AthenaBrand:View {
    var body:some View {
        Text("Athena").font(.system(size:19,weight:.semibold)).tracking(-0.55)
            .foregroundStyle(.primary)
            .padding(.horizontal,29)
            .overlay(alignment:.leading) {
                Image("Kythori").renderingMode(.original).resizable().scaledToFit()
                    .frame(width:25,height:25)
                    .clipShape(RoundedRectangle(cornerRadius:6,style:.continuous))
                    .accessibilityHidden(true)
            }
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
