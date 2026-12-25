// Developer-only. Stores the photo part of the model in 8 bits instead of 16; the text part is copied as it is. Build with -parse-as-library.
// usage: ShrinkVision in-folder out-folder (out-folder already holds the other files)
import Foundation
import MLX
import MLXNN
@main struct ShrinkVision {static func main() throws {
    let a=CommandLine.arguments.dropFirst().map{URL(fileURLWithPath:$0)}
    var w=try MLX.loadArrays(url:a[0].appending(path:"model.safetensors"),stream:.cpu)
    var names=[String]()
    for (k,v) in w where k.hasPrefix("vision_tower.") && k.hasSuffix(".weight") && v.ndim==2 && v.dim(1)%64==0 && !k.contains("embed") && (k.contains(".mlp.linear_fc") || k.contains(".attn.") || k.contains("merger.linear_fc")) {
        let p=String(k.dropLast(7)),q=quantized(v.asType(.float32),groupSize:64,bits:8,stream:.cpu)
        w[k]=q.wq;w[p+".scales"]=q.scales.asType(.bfloat16);w[p+".biases"]=q.biases!.asType(.bfloat16);names.append(p)
    }
    try save(arrays:w,metadata:["format":"mlx"],url:a[1].appending(path:"model.safetensors"),stream:.cpu)
    var config=try JSONSerialization.jsonObject(with:Data(contentsOf:a[0].appending(path:"config.json"))) as! [String:Any]
    for key in ["quantization","quantization_config"] {
        var q=config[key] as! [String:Any]
        for n in names {q[n]=["group_size":64,"bits":8]}
        config[key]=q
    }
    try JSONSerialization.data(withJSONObject:config,options:[.prettyPrinted,.sortedKeys]).write(to:a[1].appending(path:"config.json"))
    print(names.count,"layers stored in 8 bits")
}}
