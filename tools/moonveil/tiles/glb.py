import json, struct, numpy as np
CT={5120:np.int8,5121:np.uint8,5122:np.int16,5123:np.uint16,5125:np.uint32,5126:np.float32}
NC={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}
def load(path):
    b=open(path,'rb').read()
    magic,ver,length=struct.unpack('<4sII',b[:12])
    off=12; js=None; bin_=None
    while off<length:
        clen,ctype=struct.unpack('<II',b[off:off+8]); data=b[off+8:off+8+clen]
        if ctype==0x4E4F534A: js=json.loads(data)
        else: bin_=data
        off+=8+clen
    return js,bin_
def accessor(js,bin_,i):
    a=js['accessors'][i]; bv=js['bufferViews'][a['bufferView']]
    dt=CT[a['componentType']]; n=NC[a['type']]
    start=bv.get('byteOffset',0)+a.get('byteOffset',0)
    stride=bv.get('byteStride',0); cnt=a['count']; isz=np.dtype(dt).itemsize*n
    if stride and stride!=isz:
        raw=np.frombuffer(bin_,dtype=np.uint8,count=stride*(cnt-1)+isz,offset=start)
        out=np.stack([np.frombuffer(raw[k*stride:k*stride+isz].tobytes(),dtype=dt) for k in range(cnt)])
    else:
        out=np.frombuffer(bin_,dtype=dt,count=cnt*n,offset=start).reshape(cnt,n) if n>1 else np.frombuffer(bin_,dtype=dt,count=cnt,offset=start)
    return out
