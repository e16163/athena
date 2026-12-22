"""Run the same core checks in WebKit JavaScriptCore on Linux."""
import ctypes as c
from pathlib import Path
lib=c.CDLL('libjavascriptcoregtk-4.1.so.0')
P=c.c_void_p
def bind(name,ret,*args):
    f=getattr(lib,name)
    f.restype=ret
    f.argtypes=args
    return f
ctx=bind('JSGlobalContextCreate',P,P)(None)
run=bind('JSEvaluateScript',P,P,P,P,P,c.c_int,P)
jsstr=bind('JSStringCreateWithUTF8CString',P,c.c_char_p)
source=Path('Tutor.js').read_text()+'\nconst plan=planTurn, assert={ok(v,msg){if(!v)throw Error(msg)}};\n'+'\n'.join(Path('Tests/tutor.cjs').read_text().splitlines()[2:-1])+'\nchecks'
exception=P()
result=run(ctx,jsstr(source.encode()),None,None,1,c.byref(exception))
if exception.value: raise RuntimeError("JavaScriptCore tests failed")
print('JavaScriptCore checks passed',int(bind('JSValueToNumber',c.c_double,P,P,P)(ctx,result,None)))
