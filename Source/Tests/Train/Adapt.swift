// Developer-only. The library refuses to put adapters on Bonsai's rotated layers, so this adds one that keeps the rotation.
import Foundation
import MLX
import MLXLMCommon
import MLXNN

final class RotatedLoRA:HadamardQuantizedLinear,LoRALayer {
    let scale:Float
    var loraEnabled=true
    @ParameterInfo(key:"lora_a") var loraA:MLXArray
    @ParameterInfo(key:"lora_b") var loraB:MLXArray
    init(_ base:HadamardQuantizedLinear,rank:Int,scale:Float) {
        self.scale=scale
        let (outputs,inputs)=base.shape,limit=1/Float(inputs).squareRoot()
        _loraA.wrappedValue=MLXRandom.uniform(low:-limit,high:limit,[inputs,rank])
        _loraB.wrappedValue=MLXArray.zeros([rank,outputs])
        super.init(weight:base.weight,bias:base.bias,scales:base.scales,biases:base.biases,signs:base.signs,
            groupSize:base.groupSize,bits:base.bits,mode:base.mode,rotation:base.rotation)
        freeze()
    }
    override func freeze(recursive:Bool=true,keys:[String]?=nil,strict:Bool=false) throws {
        let keys=(keys ?? filterMap(filter:Self.filterLocalParameters).flattened().map{$0.0}).filter{$0 != "lora_a" && $0 != "lora_b"}
        try super.freeze(recursive:recursive,keys:keys,strict:strict)
    }
    func reverted()->Module {
        HadamardQuantizedLinear(weight:weight,bias:bias,scales:scales,biases:biases,signs:signs,groupSize:groupSize,bits:bits,mode:mode,rotation:rotation)
    }
    // The packed weights are too coarse to hold a small change, so the adapter always stays separate.
    func fused()->Module {self}
    override func callAsFunction(_ x:MLXArray)->MLXArray {
        let y=super.callAsFunction(x.asType(scales.dtype))
        return loraEnabled ? y+(scale*matmul(matmul(x,loraA),loraB)).asType(y.dtype) : y
    }
}

/// Puts adapters on a stock or a rotated model, starting from `seed` when there is one.
func adapt(_ model:any LanguageModel,_ settings:LoRAConfiguration,seed:URL?) throws {
    guard let layers=(model as? LoRAModel)?.loraLayers.suffix(settings.numLayers) else{throw ModelAdapterError.incompatibleModelType}
    let p=settings.loraParameters
    model.freeze()
    for layer in layers {
        let children=layer.namedModules().compactMap{key,child->(String,Module)? in
            guard p.keys?.contains(key)==true,let linear=child as? Linear else{return nil}
            if let rotated=linear as? HadamardQuantizedLinear {return (key,RotatedLoRA(rotated,rank:p.rank,scale:p.scale))}
            return (key,LoRALinear.from(linear:linear,rank:p.rank,scale:p.scale))
        }
        layer.update(modules:.unflattened(children))
    }
    model.invalidateCompiledTraces()
    if let seed {
        try model.update(parameters:.unflattened(MLX.loadArrays(url:seed.appending(path:"adapters.safetensors"))),verify:.noUnusedKeys)
    }
    model.train(false)
    eval(model)
}
