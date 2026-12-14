
from pkg/handy_sugars/assumes import unreachable
import pkg/jsbuiltins/[jsarraybuffer, jsdataview, jstypedarrays, jstypedarraysOps]
export defLittleEndian

type
  NPointer* = ref object of RootObj
  NPointerSingle = ref object of NPointer
    d: DataView[ArrayBuffer]  ## XXX: impl is unstable
  NPointerShared = ref object of NPointer
    d: DataView[SharedArrayBuffer]

using n: int
proc newNPointer(dv: DataView[ArrayBuffer]): NPointer =
  # internal.
  NPointerSingle(d: dv)
proc alloc*(n): NPointer = newNPointer newDataView newArrayBuffer n
proc alloc0*(n): NPointer = alloc(n)

proc allocShared*(n): NPointer = NPointerShared(d: newDataView newSharedArrayBuffer n)
proc allocShared0*(n): NPointer = allocShared(n)

using p: NPointer
proc dealloc*(p) = discard
proc deallocShared*(p) = discard

proc repr*(d: NPointer): string = "[object DataView]"
#proc repr*(d: NPointer): string = "[object]"

template genMeth(NPointer, g, s, T, g1, s1) {.dirty.} =
  method g*(d: NPointer, i: int, isLittleEndian=defLittleEndian): T = d.d.g1(i, isLittleEndian)
  method s*(d: NPointer, i: int, v: T, isLittleEndian=defLittleEndian) = d.d.s1(i, v, isLittleEndian)

template genGS(g, s, T, _, g1: untyped = g; s1: untyped = s){.dirty.} =
  method g*(d: NPointer, i: int, isLittleEndian=defLittleEndian): T {.base, raises: [].} = unreachable
  method s*(d: NPointer, i: int, v: T, isLittleEndian=defLittleEndian) {.base, raises: [].} = unreachable
  genMeth NPointerSingle, g, s, T, g1, s1
  genMeth NPointerShared, g, s, T, g1, s1

template genBigI(int64) {.dirty.} =
  genGS `get int64`, `set int64`, int64, 64, `getBig int64`, `setBig int64`

template genIGS(n){.dirty.} =
  genGS `getUint n`, `setUint n`, `uint n`, n
  genGS `getInt n`, `setInt n`, `int n`, n
template genFGS(n){.dirty.} =
  genGS `getFloat n`, `setFloat n`, `float n`, n

genBigI int64
genBigI uint64

genIGS 32
genIGS 16
genIGS 8

genFGS 64
genFGS 32

proc asDataView(x: NPointerSingle): DataView[ArrayBuffer] = x.d
proc asDataView(x: NPointerShared): DataView[SharedArrayBuffer] = x.d
template asDataViewIt*(x: NPointer; body): untyped {.dirty.} =
  ## JS only.
  bind NPointerSingle, NPointerShared, asDataView
  if x is NPointerSingle:
    let it = asDataView NPointerSingle(x)
    body
  else:
    let it = asDataView NPointerShared(x)
    body

proc uint8ArrayView*[Buf: ArrayBuffer|SharedArrayBuffer](
  d: DataView[Buf], size: Natural): TypedArray[uint8, Buf] =
  ## JS only.
  ## unstable.
  newUint8Array(d.buffer, d.byteOffset, cint size)

template genImpl(T) {.dirty.} =
  proc getROPtr*(s: T, start=0, stop=s.len): (NPointer, int) =
    let arr = s.toUint8Array
    assert arr.byteOffset == 0
    let L = stop - start
    let dv = newDataView(arr.buffer, start, L)
    (newNPointer dv, L)

genImpl openArray[char]
genImpl cstring

proc add*(s: var string, p: NPointer, len: int) =
  p.asDataViewIt:
    s.add it.uint8ArrayView(len)

proc copyMemFrom[DB: ArrayBuffer|SharedArrayBuffer](
  dst: DataView[DB], src: NPointer, size: Natural) =
  src.asDataViewIt:
    uint8ArrayView(dst, size).set uint8ArrayView(it, size)

proc copyMem*(dst, src: NPointer, size: Natural) =
  if size == 0: return
  dst.asDataViewIt:
    copyMemFrom(it, src, size)

proc moveMem*(dst, src: NPointer, size: Natural) =
  copyMem(dst, src, size)

proc zeroMem*(p: NPointer, size: Natural) =
  if size == 0: return
  p.asDataViewIt:
    uint8ArrayView(it, size).fill(uint8 0)

template cmpAux(unequalDo) {.dirty.} =
  b.asDataViewIt:
    let av = uint8ArrayView(a, size)
    let bv = uint8ArrayView(it, size)
    for i in 0..<size:
      let x = av[i]
      let y = bv[i]
      if av[i] != bv[i]:
        unequalDo

proc equalMemFrom[DB: ArrayBuffer|SharedArrayBuffer](
  a: DataView[DB], b: NPointer, size: Natural): bool =
  cmpAux:
    return false
  return true

proc equalMem*(a, b: NPointer, size: Natural): bool =
  if size == 0: return true
  a.asDataViewIt:
    equalMemFrom(it, b, size)

proc cmpMemFrom[DB: ArrayBuffer|SharedArrayBuffer](
  a: DataView[DB], b: NPointer, size: Natural): int =
  cmpAux:
    return (if x < y: -1 else: 1)

proc cmpMem*(a, b: NPointer, size: Natural): int =
  if size == 0: return 0
  a.asDataViewIt:
    cmpMemFrom(it, b, size)


proc withOffset*(p: NPointer, offset: int): NPointer =
  if p is NPointerSingle:
    let it = asDataView NPointerSingle(p)
    let o = it.byteOffset.int + offset
    NPointerSingle(d: newDataView(
      it.buffer, cint o, cint(it.buffer.byteLength.int - o)))
  else:
    let it = asDataView NPointerShared(p)
    let o = it.byteOffset.int + offset
    NPointerShared(d: newDataView(
      it.buffer, cint o, cint(it.buffer.byteLength.int - o)))
