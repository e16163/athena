import Charts
import SwiftUI
#if canImport(SwiftMath)
import SwiftMath
#endif

struct LessonView:View,Equatable {
    let text:String
    // While a reply types out: how far the typing point is past the end of the text. The last letters fade in behind it.
    var typing:Double?=nil
    static let pattern=try! NSRegularExpression(pattern:#"(?m)^[ \t]*```[^\n`]*\n[\s\S]*?(?:^[ \t]*```|\z)|^[ \t]*\|.+\|[ \t]*\n[ \t]*\|[ :|-]+\|[ \t]*(?:\n[ \t]*\|.*\|[ \t]*)+|\$\$[\s\S]+?\$\$|\\\[[\s\S]+?\\\]|`?\[\[[a-z]+:[^\]\n]+\]\]`?\.?"#)
    // Prices such as "$5 and $10" are not math.
    static let inlineMath=try! NSRegularExpression(pattern:#"\\\((.+?)\\\)|\$(?!\s)([^\n\$]+?)(?<!\s)\$(?!\d)"#)
    var blocks:[String] {
        // Math too long to sit inside a sentence gets its own line, where it can scroll.
        let text=text.replacingOccurrences(of:#"\\\(([^\n]{36,}?)\\\)[.,;]?|(?<!\$)\$(?![\s\$])([^\n\$]{36,}?)(?<!\s)\$(?![\d\$])[.,;]?"#,with:"\n\\\\[$1$2\\\\]\n",options:.regularExpression)
        let source=text as NSString
        var result=[String](),offset=0
        for hit in Self.pattern.matches(in:text,range:NSRange(location:0,length:source.length)).prefix(40) {
            if offset<hit.range.location {result.append(source.substring(with:NSRange(location:offset,length:hit.range.location-offset)))}
            let part=source.substring(with:hit.range)
            // The model sometimes writes `[[bar:...]]`. with code marks or a full stop.
            result.append(part.hasPrefix("[[") || part.hasPrefix("`[[") ? part.trimmingCharacters(in:CharacterSet(charactersIn:"`.")):part)
            offset=NSMaxRange(hit.range)
        }
        result.append(source.substring(from:offset))
        return result.map{$0.trimmingCharacters(in:.whitespacesAndNewlines)}.filter{!$0.isEmpty}
    }
    var body:some View {
        let parts=blocks
        VStack(alignment:.leading,spacing:10) {
            ForEach(parts.indices,id:\.self){n in LessonBlock(part:parts[n],typing:n==parts.count-1 ? typing:nil).equatable()}
        }
    }
}

// One paragraph, formula, table or drawing. Finished ones are not redrawn while the rest types out.
struct LessonBlock:View,Equatable {
    static let fade=24.0
    let part:String
    let typing:Double?
    var body:some View {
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
        } else if part.hasPrefix("[["),part.hasSuffix("]]"),let drawing=Drawing(part) {
            drawing
        } else if part.range(of:#"^\[\[[a-z]+:[^\]\n]+\]\]$"#,options:.regularExpression) != nil {
            // A drawing the app does not know. Its code means nothing to a reader.
            EmptyView()
        } else if part.hasPrefix("|"),part.contains("\n") {
            TableView(source:part)
        } else if part.hasPrefix("```"),part.contains("\n") {
            let lines=part.components(separatedBy:"\n").dropFirst()
            ScrollView(.horizontal,showsIndicators:false){
                Text(verbatim:(lines.last?.hasSuffix("```")==true ? lines.dropLast():lines).joined(separator:"\n"))
                    .font(.system(.callout,design:.monospaced)).lineSpacing(3).textSelection(.enabled).padding(12)
            }.background(sky.opacity(0.06),in:RoundedRectangle(cornerRadius:16))
        } else if (part.hasPrefix("$$") && part.hasSuffix("$$") && part.count>4) || part.hasPrefix("\\[") {
            let latex=String(part.dropFirst(2).dropLast(2)).trimmingCharacters(in:.whitespacesAndNewlines)
            ScrollView(.horizontal,showsIndicators:false){
                if let math=equation(latex,display:true) {
                    math.image.accessibilityLabel(latex).padding(8)
                } else {Text(latex).monospaced().textSelection(.enabled)}
            }
        } else {prose(part).font(ChatType.body).lineSpacing(5).textSelection(.enabled)}
    }
    /// The model sometimes writes one solid block. It is broken at the first sentence end after 180 characters, so text already on screen never moves.
    nonisolated static func spaced(_ text:String)->String {
        text.replacingOccurrences(of:#"(?m)(?:^(?![ \t]*(?:[-*+•]|\d+[.)]) )|\G(?!^))([^\n]{180,}?(?<!\b(?:Mrs|etc|Prof|Gen|Capt|Mt|vs|approx))(?<=[a-z\d)%”"]{2})[.!?]) +(?=[A-Z*“"])"#,with:"$1\n\n",options:.regularExpression)
            .replacingOccurrences(of:#"(?m)^([ \t]*(?:[-*+•]|\d+[.)]) [^\n]{50,})\n(?=[ \t]*(?:[-*+•]|\d+[.)]) )"#,with:"$1\n\n",options:.regularExpression)
    }
    // Keeps short math such as $x^2$ inside its sentence.
    func prose(_ raw:String)->Text {
        // A "## Heading" line shows as bold, and "- " as a bullet.
        let part=Self.spaced(raw).replacingOccurrences(of:#"(?m)^#{1,6} +\**(.+?)[ *]*$"#,with:"**$1**",options:.regularExpression)
            .replacingOccurrences(of:#"(?m)^([ \t]*)[-*+] +"#,with:"$1•  ",options:.regularExpression)
        let source=part as NSString
        var result=Text(verbatim:""),offset=0
        for hit in LessonView.inlineMath.matches(in:part,range:NSRange(location:0,length:source.length)) {
            let inner=hit.range(at:1).location==NSNotFound ? hit.range(at:2):hit.range(at:1)
            result=Text("\(result)\(Text(rich(source.substring(with:NSRange(location:offset,length:hit.range.location-offset)))))\(symbol(source.substring(with:inner)))")
            offset=NSMaxRange(hit.range)
        }
        return Text("\(result)\(Text(faded(rich(source.substring(from:offset)))))")
    }
    func faded(_ text:AttributedString)->AttributedString {
        guard let typing else{return text}
        var text=text,end=text.endIndex,distance=0.0
        while distance+typing<Self.fade,end>text.startIndex {
            let start=text.characters.index(before:end)
            text[start..<end].foregroundColor=Color.primary.opacity(max(0,(typing+distance)/Self.fade))
            end=start;distance+=1
        }
        return text
    }
    func symbol(_ latex:String)->Text {
        // Wider math would not wrap, so it stays as text.
        guard let math=equation(latex,display:false),math.width<=240 else{return Text(latex).monospaced()}
        return Text(math.image).baselineOffset(-math.descent).accessibilityLabel(latex)
    }
    func equation(_ latex:String,display:Bool)->(image:Image,width:CGFloat,descent:CGFloat)? {
        #if canImport(SwiftMath)
        var math=MathImage(latex:latex,fontSize:display ? 20:18,textColor:.black,labelMode:display ? .display:.text)
        let (_,picture,layout)=math.asImage()
        guard let picture,let layout else{return nil}
        #if os(iOS)
        return (Image(uiImage:picture.withRenderingMode(.alwaysTemplate)),picture.size.width,layout.descent)
        #else
        picture.isTemplate=true
        return (Image(nsImage:picture),picture.size.width,layout.descent)
        #endif
        #else
        return nil
        #endif
    }
}

struct TableView:View {
    let rows:[[String]]
    @ScaledMetric(relativeTo:.body) private var unit=9.0
    init(source:String) {
        let lines=source.split(separator:"\n").enumerated().filter{$0.offset != 1}.map {
            $0.element.trimmingCharacters(in:.whitespaces).dropFirst().dropLast().replacingOccurrences(of:"\\|",with:"\u{1}")
                .split(separator:"|",omittingEmptySubsequences:false)
                .map{$0.replacingOccurrences(of:"\u{1}",with:"|").replacingOccurrences(of:"<br>",with:"\n").trimmingCharacters(in:.whitespaces)}
        }
        let width=lines.map(\.count).max() ?? 0
        rows=lines.map{$0+Array(repeating:"",count:width-$0.count)}
    }
    func width(_ column:Int)->CGFloat {
        let longest=rows.map{$0[column].count}.max() ?? 0
        return min(max(CGFloat(longest)*unit,unit*6),unit*20)
    }
    var body:some View {
        ScrollView(.horizontal) {
            Grid(alignment:.topLeading,horizontalSpacing:14,verticalSpacing:9) {
                ForEach(rows.indices,id:\.self){r in
                    GridRow {
                        ForEach(rows[r].indices,id:\.self){c in
                            LessonView(text:rows[r][c]).fontWeight(r==0 ? .semibold:nil).fixedSize(horizontal:false,vertical:true)
                                .frame(width:width(c),alignment:.leading)
                                .accessibilityLabel(r==0 ? rows[r][c] : rows[0][c]+": "+rows[r][c])
                        }
                    }
                    if r<rows.count-1 {Divider()}
                }
            }.padding(12)
        }.background(sky.opacity(0.06),in:RoundedRectangle(cornerRadius:16))
    }
}

// Charts and shapes written as [[kind:values]], from the drawing tool or the model.
struct Drawing:View {
    struct Item:Identifiable {let id:Int,name:String,value:Double,x:Double,run:Int}
    let kind:String
    var items=[Item]()
    var sides=[Double]()
    init?(_ tag:String) {
        let body=tag.dropFirst(2).dropLast(2)
        guard let colon=body.firstIndex(of:":") else{return nil}
        kind=String(body[..<colon])
        let entries=body[body.index(after:colon)...].split(separator:"|",omittingEmptySubsequences:false).prefix(120)
        func number(_ s:Substring)->Double? {
            guard let v=Double(s.replacingOccurrences(of:",",with:"").trimmingCharacters(in:CharacterSet(charactersIn:" %$"))),v.isFinite,abs(v)<=1e15 else{return nil}
            return v
        }
        switch kind {
        case "bar","line","pie":
            for entry in entries {
                guard let cut=entry.lastIndex(of:"="),let value=number(entry[entry.index(after:cut)...]) else{return nil}
                items.append(Item(id:items.count,name:entry[..<cut].trimmingCharacters(in:.whitespaces),value:value,x:0,run:0))
            }
            guard !items.isEmpty,kind != "pie" || (items.allSatisfy{$0.value>=0} && items.contains{$0.value>0}) else{return nil}
        case "graph":
            var run=0
            guard let points=Lesson.curve(String(body[body.index(after:colon)...])) else{return nil}
            for entry in points.split(separator:"|",omittingEmptySubsequences:false) {
                if entry.isEmpty {run+=1;continue}
                let xy=entry.split(separator:",").compactMap(number)
                guard xy.count==2 else{return nil}
                items.append(Item(id:items.count,name:"",value:xy[1],x:xy[0],run:run))
            }
            guard items.count>1 else{return nil}
        case "triangle","circle","rectangle","parallelogram":
            sides=body[body.index(after:colon)...].split(separator:",").compactMap(number)
            guard sides.count==["triangle":3,"circle":1,"rectangle":2,"parallelogram":2][kind],sides.allSatisfy({$0>0}) else{return nil}
            let s=sides.sorted()
            if kind=="triangle" && s[0]+s[1]<=s[2] {return nil}
        default:return nil
        }
    }
    var body:some View {
        Group {
            switch kind {
            case "bar":
                Chart(items){item in
                    BarMark(x:.value("Name",item.name),y:.value("Value",item.value)).foregroundStyle(sky).cornerRadius(4)
                        .annotation(position:.top){Text(item.value.formatted()).font(.caption).foregroundStyle(.secondary)}
                }
            case "line":
                Chart(items){item in
                    LineMark(x:.value("Name",item.name),y:.value("Value",item.value)).foregroundStyle(sky)
                    PointMark(x:.value("Name",item.name),y:.value("Value",item.value)).foregroundStyle(sky)
                        .annotation(position:.top){Text(item.value.formatted()).font(.caption).foregroundStyle(.secondary)}
                }
            case "pie":
                Chart(items){item in
                    SectorMark(angle:.value("Value",item.value),angularInset:1).foregroundStyle(by:.value("Name",item.name+" "+item.value.formatted()))
                }
            case "graph":
                Chart {
                    RuleMark(x:.value("x",0)).foregroundStyle(Color.gray).lineStyle(StrokeStyle(lineWidth:1))
                    RuleMark(y:.value("y",0)).foregroundStyle(Color.gray).lineStyle(StrokeStyle(lineWidth:1))
                    ForEach(items){item in
                        LineMark(x:.value("x",item.x),y:.value("y",item.value),series:.value("Part",item.run)).foregroundStyle(sky)
                    }
                }.chartXAxis{AxisMarks(values:.automatic(desiredCount:10))}
            default:shape
            }
        }.frame(height:kind=="pie" ? 230:210).frame(maxWidth:460).padding(12)
        .background(sky.opacity(0.06),in:RoundedRectangle(cornerRadius:16))
    }
    private var shape:some View {
        Canvas { context,size in
            let room=CGSize(width:size.width-90,height:size.height-50)
            let middle=CGPoint(x:size.width/2,y:size.height/2)
            func label(_ value:Double,_ x:CGFloat,_ y:CGFloat){context.draw(Text(value.formatted()).font(.callout),at:CGPoint(x:x,y:y))}
            func paint(_ path:Path){
                context.fill(path,with:.color(sky.opacity(0.14)))
                context.stroke(path,with:.color(sky),style:StrokeStyle(lineWidth:3,lineJoin:.round))
            }
            if kind=="circle" {
                let r=min(room.width,room.height)/2
                paint(Path(ellipseIn:CGRect(x:middle.x-r,y:middle.y-r,width:2*r,height:2*r)))
                var radius=Path();radius.move(to:middle);radius.addLine(to:CGPoint(x:middle.x+r,y:middle.y))
                context.stroke(radius,with:.color(.secondary),style:StrokeStyle(lineWidth:1.5,dash:[4,4]))
                label(sides[0],middle.x+r/2,middle.y-12)
            } else if kind=="rectangle" {
                let scale=min(room.width/sides[0],room.height/sides[1]),w=sides[0]*scale,h=sides[1]*scale
                paint(Path(CGRect(x:middle.x-w/2,y:middle.y-h/2,width:w,height:h)))
                label(sides[0],middle.x,middle.y+h/2+14)
                label(sides[1],middle.x+w/2+22,middle.y)
            } else if kind=="parallelogram" {
                // Base and height, leaning a third of the base to the right.
                let lean=sides[0]/3,scale=min(room.width/(sides[0]+lean),room.height/sides[1]),w=sides[0]*scale,h=sides[1]*scale,k=lean*scale
                let left=middle.x-(w+k)/2,top=middle.y-h/2,foot=middle.y+h/2
                var path=Path();path.move(to:CGPoint(x:left,y:foot));path.addLine(to:CGPoint(x:left+w,y:foot));path.addLine(to:CGPoint(x:left+w+k,y:top));path.addLine(to:CGPoint(x:left+k,y:top));path.closeSubpath()
                paint(path)
                var height=Path();height.move(to:CGPoint(x:left+k,y:top));height.addLine(to:CGPoint(x:left+k,y:foot))
                context.stroke(height,with:.color(.secondary),style:StrokeStyle(lineWidth:1.5,dash:[4,4]))
                label(sides[0],left+w/2,foot+14)
                label(sides[1],left+k+14,middle.y)
            } else {
                // The longest side is not the base, so 3, 4, 5 stands on its 4 with the right angle at the left.
                let s=sides.sorted(),a=s[0],b=s[1],c=s[2]
                let px=(b*b+a*a-c*c)/(2*b),py=(a*a-px*px).squareRoot()
                let left=min(0,px),wide=max(b,px)-left
                let scale=min(room.width/wide,room.height/py)
                func at(_ x:Double,_ y:Double)->CGPoint {CGPoint(x:middle.x+(x-left-wide/2)*scale,y:middle.y+(py/2-y)*scale)}
                let p=at(0,0),q=at(b,0),t=at(px,py)
                var path=Path();path.move(to:p);path.addLine(to:q);path.addLine(to:t);path.closeSubpath()
                paint(path)
                label(b,(p.x+q.x)/2,p.y+14)
                label(a,(p.x+t.x)/2-18,(p.y+t.y)/2)
                label(c,(q.x+t.x)/2+20,(q.y+t.y)/2-8)
            }
        }.accessibilityElement(children:.ignore).accessibilityLabel(kind.capitalized+", "+sides.map{$0.formatted()}.joined(separator:" by "))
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
