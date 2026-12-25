// Developer-only. Answers each practice question several times so check_practice.py can mark the tries.
// usage: Practice <model dir> <adapter dir> <questions.json> <out.json> <tries>
import Foundation
import MLX
import MLXLMCommon
import MLXVLM

struct Question:Codable {let prompt:String,gold:String,worked:String;var tries:[String]?}

@main struct Practice {
    static func main() async throws {
        let a=CommandLine.arguments,out=URL(fileURLWithPath:a[4]),tries=Int(a[5])!
        var rows=try JSONDecoder().decode([Question].self,from:Data(contentsOf:URL(fileURLWithPath:a[3])))
        Memory.cacheLimit=700_000_000
        MLXRandom.seed(11)
        let container=try await VLMModelFactory.shared.loadContainer(from:URL(fileURLWithPath:a[1]),using:LocalVocabulary())
        let start=Date()
        for i in rows.indices {
            let row=rows[i]
            rows[i].tries=try await container.perform{context in
                if i==0 {
                    let seed=URL(fileURLWithPath:a[2])
                    try adapt(context.model,JSONDecoder().decode(LoRAConfiguration.self,from:Data(contentsOf:seed.appending(path:"adapter_config.json"))),seed:seed)
                }
                let prompt=MLXArray(context.tokenizer.encode(text:row.prompt,addSpecialTokens:false).map(Int32.init))
                // The first try is the answer the app would give. The others vary.
                return try (0..<tries).map{n in
                    let result:GenerateResult=try generate(input:LMInput(tokens:prompt),parameters:GenerateParameters(maxTokens:320,temperature:n==0 ? 0 : 0.8,topP:n==0 ? 1 : 0.95),context:context){(_:[Int]) in .more}
                    return result.output
                }
            }
            if i%25==24 || i+1==rows.count {
                try JSONEncoder().encode(rows).write(to:out,options:.atomic)
                print("answered",i+1,"of",rows.count,"seconds",Int(Date().timeIntervalSince(start)),"peak GB",Double(Memory.peakMemory)/1e9);fflush(stdout)
                Memory.clearCache()
            }
            while ProcessInfo.processInfo.thermalState.rawValue>=2 {usleep(5_000_000)}
        }
    }
}
