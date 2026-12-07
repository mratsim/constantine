# Constantine
# Copyright (c) 2018-2019    Status Research & Development GmbH
# Copyright (c) 2020-Present Mamy André-Ratsimbazafy
# Licensed and distributed under either of
#   * MIT license (license terms in the root directory or at http://opensource.org/licenses/MIT).
#   * Apache v2 license (license terms in the root directory or at http://www.apache.org/licenses/LICENSE-2.0).
# at your option. This file may not be copied, modified, or distributed except according to those terms.

import
  # Internals
  constantine/hashes,
  constantine/signatures/lean_sphincs,
  # Helpers
  ./bench_blueprint

proc separator*() = separator(110)

proc report(op: string, startTime, stopTime: MonoTime, startClk, stopClk: int64, iters: int) =
  let ns = inNanoseconds((stopTime-startTime) div iters)
  let throughput = 1e9 / float64(ns)
  when SupportsGetTicks:
    let cycles = (stopClk - startClk) div iters
    echo &"{op:<45} {throughput:>12.3f} ops/s {ns:>14} ns/op {cycles:>14} cycles"
  else:
    echo &"{op:<45} {throughput:>12.3f} ops/s {ns:>14} ns/op"

template bench(op: string, iters: int, body: untyped): untyped =
  block:
    measure(iters, startTime, stopTime, startClk, stopClk, body)
    report(op, startTime, stopTime, startClk, stopClk, iters)

const NumMessages = 16
  # Signing time varies with the message, through the WOTS+C counter search:
  # the same messages are signed round-robin in every run.

proc main() =
  var sk: LeanSphincsSecretKey
  for i in 0 ..< LeanSphincsSecretKeySize:
    sk.seed[i] = byte((37*i + 11) and 0xFF)
  var messages = newSeq[array[LeanSphincsMessageSize, byte]](NumMessages)
  for k in 0 ..< NumMessages:
    for i in 0 ..< LeanSphincsMessageSize:
      messages[k][i] = byte((7*i + 3 + k) and 0xFF)

  separator()
  var pk: LeanSphincsPublicKey
  bench("leanSPHINCS key generation", 10):
    pk.keyGen(sk)

  var sigs = newSeq[LeanSphincsSignature](NumMessages)
  var k = 0
  var signed = true
  bench("leanSPHINCS sign (" & $NumMessages & " messages)", NumMessages):
    signed = signed and sigs[k].sign(sk, messages[k])
    k += 1
  doAssert signed

  var verified = true
  k = 0
  bench("leanSPHINCS verify", 2000):
    verified = verified and verify(pk, messages[k mod NumMessages], sigs[k mod NumMessages])
    k += 1
  doAssert verified
  separator()

  # The same digest as the Rust benchmark prints, if the signatures are identical
  var ctx {.noInit.}: keccak256
  ctx.init()
  for sig in sigs:
    ctx.update(sig.raw)
  var digest {.noInit.}: array[32, byte]
  ctx.finish(digest)
  var hex = ""
  for b in digest:
    hex.add b.toHex(2).toLowerAscii()
  echo "Keccak-256 of the ", NumMessages, " signatures: ", hex

main()
