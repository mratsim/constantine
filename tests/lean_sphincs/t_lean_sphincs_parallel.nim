# Constantine
# Copyright (c) 2018-2019    Status Research & Development GmbH
# Copyright (c) 2020-Present Mamy André-Ratsimbazafy
# Licensed and distributed under either of
#   * MIT license (license terms in the root directory or at http://opensource.org/licenses/MIT).
#   * Apache v2 license (license terms in the root directory or at http://www.apache.org/licenses/LICENSE-2.0).
# at your option. This file may not be copied, modified, or distributed except according to those terms.

import
  std/unittest,
  constantine/threadpool,
  constantine/signatures/lean_sphincs_parallel

# leanSPHINCS on a threadpool gives the serial keys and signatures, byte for byte.
# The serial ones are checked against EthLib's vectors in t_lean_sphincs.nim.

proc secretKey(k: int): LeanSphincsSecretKey =
  for i in 0 ..< LeanSphincsSecretKeySize:
    result.seed[i] = byte((37*i + 11 + 101*k) and 0xFF)

proc message(k: int): array[LeanSphincsMessageSize, byte] =
  for i in 0 ..< LeanSphincsMessageSize:
    result[i] = byte((7*i + 3 + k) and 0xFF)

proc parallelMatchesSerial(tp: Threadpool, k: int) =
  # In a proc: a signing key is 32 KiB, too big a global for the macOS linker's alignment
  let sk = secretKey(k)
  var pk, pkParallel, pkSigningKey: LeanSphincsPublicKey
  pk.keyGen(sk)
  tp.keyGen_parallel(pkParallel, sk)
  check: pkParallel.raw == pk.raw

  var signingKey: LeanSphincsSigningKey
  tp.init_parallel(signingKey, sk)
  pkSigningKey.publicKey(signingKey)
  check: pkSigningKey.raw == pk.raw

  for m in 0 ..< 4:
    let msg = message(m)
    var serial, parallel, parallelFromSecretKey: LeanSphincsSignature
    check:
      serial.sign(signingKey, msg)
      tp.sign_parallel(parallel, signingKey, msg)
      parallel.raw == serial.raw
      verify(pk, msg, parallel)
    if m == 0:
      check:
        tp.sign_parallel(parallelFromSecretKey, sk, msg)
        parallelFromSecretKey.raw == serial.raw

suite "leanSPHINCS signatures on a threadpool":
  let tp = Threadpool.new()

  test "keyGen_parallel, init_parallel and sign_parallel give the serial key and signatures":
    for k in 0 ..< 2:
      tp.parallelMatchesSerial(k)

  tp.shutdown()
