
discard """
  targets: "c js"
"""

import std/unittest

import jscompat/[
  npointer,
]
const Js = defined(js)
when Js:
  import jscompat/utils/[
    jstypedarrays, jsdataview,
  ]

proc setSeq1(result: NPointer, n: Natural) =
  for i in 0..<n:
    result.setUint8 i, uint8(i + 1)
proc allocSeq1(n: Natural): NPointer =
  ## `0x010x02...0x0<n-1>`
  result = alloc(n)
  result.setSeq1(n)

suite "npointer":
  test "basic":
    let p = alloc0(4)
    #echo p.repr
    check 0 == p.getint8 0
    p.setUint16 2, 1
    check 1 == p.getint16(2)
    dealloc p

  test "asDataView":
    when not Js: skip()
    else:
      let p = alloc0(4)
      p.asDataViewIt:
        let arr = newUint8Array(it.buffer)
        arr[1] = 1
      check p.getint8(1) == 1
      dealloc p

  test "copyMem & moveMem":
    template chk(copyMem) =
      let src = allocSeq1(4)
      let dst = alloc0(4)

      copyMem dst, src, 4
      for i in 0..<4: check dst.getUint8(i) == uint8(i + 1)

      let shared = allocShared0(4)
      copyMem shared, src, 4
      for i in 0..<4: check shared.getUint8(i) == uint8(i + 1)

      dst.setUint8 0, 0
      copyMem dst, shared, 1
      check dst.getUint8(0) == 1
      check dst.getUint8(1) == 2  # unchanged

      copyMem dst, src, 0
      check dst.getUint8(1) == 2

      dealloc src
      dealloc dst
      deallocShared shared
    chk copyMem
    chk moveMem

  test "zeroMem":
    let p = allocSeq1(4)
    zeroMem p, 2
    check p.getUint8(0) == 0
    check p.getUint8(1) == 0
    check p.getUint8(2) == 3
    zeroMem p, 0
    check p.getUint8(2) == 3
    dealloc p

  test "equalMem":
    let a = allocSeq1(4)
    let b = alloc0(4)
    let shared = allocShared0(4)
    copyMem b, a, 4
    check equalMem(a, b, 4)
    check equalMem(a, shared, 4) == false
    check equalMem(a, b, 0)
    shared.setUint8 0, 1
    check equalMem(a, shared, 1)
    check equalMem(a, shared, 4) == false
    dealloc a
    dealloc b
    deallocShared shared

  test "cmpMem":
    let a = allocSeq1(4)
    let b = allocSeq1(4)
    let shared = allocShared0(4)
    shared.setSeq1(4)
    check cmpMem(a, b, 4) == 0
    check cmpMem(a, shared, 4) == 0
    check cmpMem(a, b, 0) == 0
    a.setUint8 2, 0
    check cmpMem(a, b, 4) < 0
    check cmpMem(b, a, 4) > 0
    check cmpMem(a, b, 2) == 0
    dealloc a
    dealloc b
    deallocShared shared


  test "withOffset":
    let p = allocSeq1(8)

    let q = p.withOffset 4
    check q.getUint8(0) == 5
    q.setUint8 0, 42
    check p.getUint8(4) == 42

    let r = q.withOffset(-2)
    check r.getUint8(0) == 3
    check r.getUint8(2) == 42

    let dst = alloc0(4)
    copyMem dst, q, 4
    check dst.getUint8(0) == 42
    check dst.getUint8(1) == 6
    check equalMem(dst, q, 4)
    zeroMem q, 1
    check p.getUint8(4) == 0

    dealloc dst
    dealloc p

