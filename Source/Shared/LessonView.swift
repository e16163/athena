import SwiftUI
#if canImport(SwiftMath)
import SwiftMath
#if os(iOS)
struct Formula:UIViewRepresentable {
    let latex:String
    func makeUIView(context:Context)->MTMathUILabel {
        let label=MTMathUILabel()
        label.textColor = .label
        return label
    }
    func updateUIView(_ uiView:MTMathUILabel,context:Context){
        if uiView.latex != latex {uiView.latex=latex}
    }
}
#else
struct Formula:NSViewRepresentable {
    let latex:String
    func makeNSView(context:Context)->MTMathUILabel {MTMathUILabel()}
    func updateNSView(_ label:MTMathUILabel,context:Context) {
        label.textColor = .labelColor
        guard label.latex != latex else{return}
        label.latex=latex
        label.invalidateIntrinsicContentSize()
    }
}
#endif
#endif

struct LessonView:View,Equatable {
    let text:String
    static let pattern=try! NSRegularExpression(pattern:#"\$\$[\s\S]+?\$\$|\\\[[\s\S]+?\\\]|\\\(.+?\\\)|\$(?!\s)[^\n\$]+?\$|\[\[(?:vector|flow):[^\]\n]+\]\]"#)
    var blocks:[String] {
        let source=text as NSString
        var result=[String](),offset=0
        for hit in Self.pattern.matches(in:text,range:NSRange(location:0,length:source.length)).prefix(40) {
            if offset<hit.range.location {result.append(source.substring(with:NSRange(location:offset,length:hit.range.location-offset)))}
            result.append(source.substring(with:hit.range))
            offset=NSMaxRange(hit.range)
        }
        result.append(source.substring(from:offset))
        return result.map{$0.trimmingCharacters(in:.whitespacesAndNewlines)}.filter{!$0.isEmpty}
    }
    var body:some View {
        let parts=blocks
        VStack(alignment:.leading,spacing:10) {
            ForEach(parts.indices,id:\.self){n in block(parts[n])}
        }
    }
    @ViewBuilder func block(_ part:String)->some View {
        let xy=part.dropFirst(9).dropLast(2).split(separator:",").compactMap{Double($0.trimmingCharacters(in:.whitespaces))}
        if part.hasPrefix("[[vector:"),part.hasSuffix("]]"),xy.count==2,xy.allSatisfy({$0.isFinite && abs($0)<=1e9}){
            VectorPlot(x:xy[0],y:xy[1])
        } else if part.hasPrefix("[[flow:"),part.hasSuffix("]]") {
            let labels=part.dropFirst(7).dropLast(2).split(separator:"|").prefix(8).map(String.init)
            VStack(spacing:5){
                ForEach(labels.indices,id:\.self){i in
                    if i>0 {Image(systemName:"arrow.down").foregroundStyle(sky)}
                    Text(labels[i]).padding(10).frame(maxWidth:.infinity).background(sky.opacity(0.10),in:RoundedRectangle(cornerRadius:12))
                }
            }
        } else if (part.hasPrefix("$") && part.hasSuffix("$") && part.count>2) || part.hasPrefix("\\[") || part.hasPrefix("\\(") {
            let trim=part.hasPrefix("$") && !part.hasPrefix("$$") ? 1:2
            let latex=String(part.dropFirst(trim).dropLast(trim)).trimmingCharacters(in:.whitespacesAndNewlines)
            ScrollView(.horizontal,showsIndicators:false){
                #if canImport(SwiftMath)
                Formula(latex:latex).fixedSize().accessibilityLabel(latex).padding(8)
                #else
                Text(latex).monospaced().textSelection(.enabled)
                #endif
            }
        } else {Text(rich(part)).font(ChatType.body).lineSpacing(5).textSelection(.enabled)}
    }
}

struct VectorPlot:View {
    let x:Double,y:Double
    var body:some View {
        VStack {
            Canvas { context,size in
                let origin=CGPoint(x:size.width/2,y:size.height/2)
                let unit=min(size.width,size.height)*0.40/CGFloat(max(1,abs(x),abs(y)))
                let tip=CGPoint(x:origin.x+unit*CGFloat(x),y:origin.y-unit*CGFloat(y))
                var axes=Path()
                axes.move(to:CGPoint(x:0,y:origin.y));axes.addLine(to:CGPoint(x:size.width,y:origin.y))
                axes.move(to:CGPoint(x:origin.x,y:0));axes.addLine(to:CGPoint(x:origin.x,y:size.height))
                context.stroke(axes,with:.color(.secondary),lineWidth:1)
                var legs=Path()
                legs.move(to:origin);legs.addLine(to:CGPoint(x:tip.x,y:origin.y));legs.addLine(to:tip)
                context.stroke(legs,with:.color(.secondary),style:StrokeStyle(lineWidth:1,dash:[4,4]))
                var arrow=Path()
                arrow.move(to:origin);arrow.addLine(to:tip)
                let angle=atan2(tip.y-origin.y,tip.x-origin.x)
                let length=min(12,hypot(tip.x-origin.x,tip.y-origin.y)/3)
                for delta in [CGFloat(-0.45),CGFloat(0.45)] {
                    arrow.move(to:tip)
                    arrow.addLine(to:CGPoint(x:tip.x-length*cos(angle+delta),y:tip.y-length*sin(angle+delta)))
                }
                context.stroke(arrow,with:.color(sky),lineWidth:3)
                context.fill(Path(ellipseIn:CGRect(x:origin.x-3,y:origin.y-3,width:6,height:6)),with:.color(sky))
            }.frame(height:196)
            Text("(\(x.formatted()), \(y.formatted()))").font(.callout.monospacedDigit())
        }.padding(10).background(sky.opacity(0.06),in:RoundedRectangle(cornerRadius:16))
        .accessibilityElement(children:.ignore).accessibilityLabel("Vector from the origin to x \(x.formatted()), y \(y.formatted())")
    }
}
