import Foundation
import PDFKit
import Vision

struct Arithmetic {
    let chars:[Character]
    var i = 0
    init(_ raw:String) {
        chars = Array(raw.filter{!$0.isWhitespace}.replacingOccurrences(of:"×",with:"*").replacingOccurrences(of:"÷",with:"/").replacingOccurrences(of:"−",with:"-"))
    }
    mutating func take(_ c:Character)->Bool {
        if i < chars.count && chars[i]==c {i+=1; return true}
        return false
    }
    mutating func atom()->Double? {
        if take("-"){return atom().map{-$0}}
        if take("("){guard let a=sum(), take(")") else{return nil};return a}
        let start=i
        while i<chars.count && (chars[i].isNumber || chars[i]=="."){i+=1}
        return Double(String(chars[start..<i]))
    }
    mutating func product()->Double? {
        guard var a=atom() else{return nil}
        while i<chars.count && "*/".contains(chars[i]){
            let op=chars[i]; i+=1
            guard let b=atom(),op != "/" || b != 0 else{return nil}
            a = op=="*" ? a*b : a/b
        }
        return a
    }
    mutating func sum()->Double? {
        guard var a=product() else{return nil}
        while i<chars.count && "+-".contains(chars[i]){
            let op=chars[i]; i+=1
            guard let b=product() else{return nil}
            a = op=="+" ? a+b : a-b
        }
        return a
    }
    mutating func answer()->String? {
        guard chars.count<=256,chars.contains(where:{"+-*/".contains($0)}),chars.allSatisfy({$0.isNumber || "()+-*/.".contains($0)}) else{return nil}
        guard let n=sum(),i==chars.count,n.isFinite else{return "Check the expression, including parentheses and division by zero."}
        return String(format:"%.14g",n)
    }
}

func readLocal(_ url:URL) throws -> [Passage] {
    let name=url.lastPathComponent
    if let bytes=try url.resourceValues(forKeys:[.fileSizeKey]).fileSize,bytes>32_000_000 {throw CocoaError(.fileReadTooLarge)}
    var parts=[Passage]()
    var available=1_500_000
    func add(_ s:String,_ label:String) throws {
        available -= s.utf8.count
        if available<0 {throw CocoaError(.fileReadTooLarge)}
        let words=s.split(whereSeparator:{$0.isWhitespace})
        for i in stride(from:0,to:words.count,by:110) {
            parts.append(Passage(source:label,text:words[i..<min(i+125,words.count)].joined(separator:" ")))
        }
    }
    if url.pathExtension.lowercased()=="pdf" {
        guard let pdf=PDFDocument(url:url),!pdf.isLocked else {throw CocoaError(.fileReadCorruptFile)}
        for i in 0..<pdf.pageCount {
            if let s=pdf.page(at:i)?.string {try add(s,"\(name) · p. \(i+1)")}
        }
    } else if ["txt","md","markdown"].contains(url.pathExtension.lowercased()) {
        try add(try String(contentsOf:url,encoding:.utf8),name)
    } else {
        let request=VNRecognizeTextRequest()
        request.usesLanguageCorrection=true
        request.automaticallyDetectsLanguage=true
        try VNImageRequestHandler(url:url).perform([request])
        try add((request.results ?? []).compactMap{$0.topCandidates(1).first?.string}.joined(separator:" "),name)
    }
    guard !parts.isEmpty else {throw CocoaError(.fileReadCorruptFile)}
    return parts
}
