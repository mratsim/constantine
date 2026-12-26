# Constantine
# Copyright (c) 2018-2019    Status Research & Development GmbH
# Copyright (c) 2020-Present Mamy André-Ratsimbazafy
# Licensed and distributed under either of
#   * MIT license (license terms in the root directory or at http://opensource.org/licenses/MIT).
#   * Apache v2 license (license terms in the root directory or at http://www.apache.org/licenses/LICENSE-2.0).
# at your option. This file may not be copied, modified, or distributed except according to those terms.

import
  std/[unittest, os, strutils, tables, sequtils],
  constantine/hashes,
  constantine/signatures/lean_sphincs

# leanSPHINCS against EthLib's test vectors, in vectors.yaml with their origin.
# Their known-answer cases are leanVM's known answer.

const VectorsFile = currentSourcePath.parentDir / "vectors.yaml"

# Signature layout, see `LeanSphincsSignature`
const
  N = 16
  ForsOpenings = 24 * (N + 10*N)
  LayerHeights = [8, 8, 10]
  CounterLen = 4
  ChainValues = 64 * N

proc unhex(s: string): seq[byte] =
  let digits = if s.startsWith("0x"): s[2 .. ^1] else: s
  doAssert digits.len mod 2 == 0, "odd hex length"
  result = newSeq[byte](digits.len div 2)
  for i in 0 ..< result.len:
    result[i] = byte parseHexInt(digits[2*i .. 2*i + 1])

proc toArray[L: static int](s: openArray[byte]): array[L, byte] =
  doAssert s.len == L
  for i in 0 ..< L:
    result[i] = s[i]

proc bytes(s: string): seq[byte] =
  s.mapIt(byte(it))

func knownAnswerKey(): LeanSphincsSecretKey =
  ## SK.seed[i] = 37 i + 11
  for i in 0 ..< LeanSphincsSecretKeySize:
    result.seed[i] = byte((37*i + 11) and 0xFF)

func knownAnswerMessage(): array[LeanSphincsMessageSize, byte] =
  ## m[i] = 7 i + 3
  for i in 0 ..< LeanSphincsMessageSize:
    result[i] = byte((7*i + 3) and 0xFF)

# EthLib cases
# ------------------------------------------------------------

type
  ValueKind = enum
    vkNull, vkBytes, vkBool

  Value = object
    case kind: ValueKind
    of vkNull: discard
    of vkBytes: bytes: seq[byte]
    of vkBool: b: bool

  Case = object
    name: string
    input: Table[string, seq[byte]]
    output: Value

proc `==`(a, b: Value): bool =
  if a.kind != b.kind:
    return false
  case a.kind
  of vkNull: true
  of vkBytes: a.bytes == b.bytes
  of vkBool: a.b == b.b

proc parseValue(s: string): Value =
  case s
  of "null": Value(kind: vkNull)
  of "true": Value(kind: vkBool, b: true)
  of "false": Value(kind: vkBool, b: false)
  else: Value(kind: vkBytes, bytes: unhex(s.strip(chars = {'\''})))

proc loadCases(): Table[string, seq[Case]] =
  ## The cases of vectors.yaml by handler: a `handler:` line,
  ## then its cases, each a `- name: …` line followed by `key: value` lines, `output` last.
  var handler = ""
  for line in lines(VectorsFile):
    if line.strip().len == 0 or line.startsWith("#"):
      continue
    if not line.startsWith(" "):
      handler = line.strip(chars = Whitespace + {':'})
      result[handler] = @[]
      continue
    var s = line.strip()
    if s.startsWith("- "):
      result[handler].add Case()
      s = s[2 .. ^1]
    let colon = s.find(':')
    let (key, value) = (s[0 ..< colon], s[colon+1 .. ^1].strip())
    case key
    of "name": result[handler][^1].name = value
    of "output": result[handler][^1].output = parseValue(value)
    else: result[handler][^1].input[key] = parseValue(value).bytes

let vectors = loadCases()

proc cases(handler: string): seq[Case] =
  result = vectors.getOrDefault(handler)
  doAssert result.len > 0, "no EthLib case for " & handler

# Tests
# ------------------------------------------------------------

suite "leanSPHINCS signatures":
  test "PK.seed, SK.prf and the randomizer are derived as specified":
    let sk = knownAnswerKey()
    let message = knownAnswerMessage()
    var pk: LeanSphincsPublicKey
    pk.keyGen(sk)
    var sig: LeanSphincsSignature
    check: sig.sign(sk, message)

    # PK.seed = Trunc_16(Keccak-256("leanSPHINCS" | SK.seed | 0))
    let pkSeed = keccak256.hash(bytes"leanSPHINCS" & @(sk.seed) & @[0'u8])
    check: pk.raw[0 ..< N] == pkSeed[0 ..< N]

    # R = Trunc_16(Keccak-256(SK.prf | PK.seed | 0x00 | len(ctx) | ctx | M)), ctx = "leanSPHINCS"
    let skPrf = keccak256.hash(bytes"leanSPHINCS" & @(sk.seed) & @[1'u8])
    proc randomizer(context: string): seq[byte] =
      @(keccak256.hash(@skPrf & pk.raw[0 ..< N] & @[0'u8, byte context.len] & bytes(context) & @message))[0 ..< N]
    check:
      randomizer("leanSPHINCS") == sig.raw[0 ..< N]
      randomizer("LeanSPHINCS") != sig.raw[0 ..< N]

  test "Signatures verify, and a flipped bit in any value or counter is refused":
    var sk: LeanSphincsSecretKey
    for i in 0 ..< LeanSphincsSecretKeySize:
      sk.seed[i] = byte((3*31 + i) and 0xFF)
    var message: array[LeanSphincsMessageSize, byte]
    for i in 0 ..< LeanSphincsMessageSize:
      message[i] = byte(3 + i)

    var pk: LeanSphincsPublicKey
    pk.keyGen(sk)
    var sig: LeanSphincsSignature
    check: sig.sign(sk, message)
    check: verify(pk, message, sig)

    var other = message
    other[0] = other[0] xor 1
    check: not verify(pk, other, sig)

    var otherKey = pk
    otherKey.raw[0] = otherKey.raw[0] xor 1
    check: not verify(otherKey, message, sig)

    # The first byte of every value: the randomizer, the FORS secrets and paths,
    # then each layer's counter bytes, chain values and path.
    var positions = toSeq(countup(0, N + ForsOpenings - 1, N))
    var at = N + ForsOpenings
    for height in LayerHeights:
      for i in 0 ..< CounterLen:
        positions.add at + i
      for p in countup(at + CounterLen, at + CounterLen + ChainValues + height*N - 1, N):
        positions.add p
      at += CounterLen + ChainValues + height*N
    check: at == LeanSphincsSignatureSize

    var refused = 0
    for p in positions:
      var bad = sig
      bad.raw[p] = bad.raw[p] xor 1
      if not verify(pk, message, bad):
        refused += 1
      else:
        checkpoint "accepted a signature with byte " & $p & " flipped"
    check: refused == positions.len

  test "A signing key gives the public key and signatures of its secret key":
    proc signingKeyMatchesSecretKey() =
      # In a proc: a signing key is 32 KiB, too big a global for the macOS linker's alignment
      let sk = knownAnswerKey()
      var signingKey: LeanSphincsSigningKey
      signingKey.init(sk)
      var pk, fromSigningKey: LeanSphincsPublicKey
      pk.keyGen(sk)
      fromSigningKey.publicKey(signingKey)
      check: fromSigningKey.raw == pk.raw

      for k in 0 ..< 3:
        var message = knownAnswerMessage()
        message[0] = message[0] xor byte(k)
        var fromSecretKey, fromSigningKeySig: LeanSphincsSignature
        check:
          fromSecretKey.sign(sk, message)
          fromSigningKeySig.sign(signingKey, message)
          fromSigningKeySig.raw == fromSecretKey.raw
          verify(pk, message, fromSigningKeySig)

    signingKeyMatchesSecretKey()

  test "EthLib key_gen cases, with the known answer":
    for c in cases("key_gen"):
      checkpoint c.name
      let seed = c.input["seed"]
      var output = Value(kind: vkNull)
      if seed.len == LeanSphincsSecretKeySize:
        var pk: LeanSphincsPublicKey
        pk.keyGen(LeanSphincsSecretKey(seed: toArray[LeanSphincsSecretKeySize](seed)))
        output = Value(kind: vkBytes, bytes: @(pk.raw))
      check: output == c.output

  test "EthLib sign cases, with the known answer":
    for c in cases("sign"):
      checkpoint c.name
      let (seed, message) = (c.input["seed"], c.input["message"])
      var output = Value(kind: vkNull)
      if seed.len == LeanSphincsSecretKeySize and message.len == LeanSphincsMessageSize:
        var sig: LeanSphincsSignature
        check: sig.sign(LeanSphincsSecretKey(seed: toArray[LeanSphincsSecretKeySize](seed)),
                        toArray[LeanSphincsMessageSize](message))
        output = Value(kind: vkBytes, bytes: @(sig.raw))
      check: output == c.output

  test "EthLib verify cases":
    for c in cases("verify"):
      checkpoint c.name
      let (pk, message, sig) = (c.input["public_key"], c.input["message"], c.input["signature"])
      var output = Value(kind: vkNull)
      if pk.len == LeanSphincsPublicKeySize and message.len == LeanSphincsMessageSize and
          sig.len == LeanSphincsSignatureSize:
        let ok = verify(LeanSphincsPublicKey(raw: toArray[LeanSphincsPublicKeySize](pk)),
                        toArray[LeanSphincsMessageSize](message),
                        LeanSphincsSignature(raw: toArray[LeanSphincsSignatureSize](sig)))
        output = Value(kind: vkBool, b: ok)
      check: output == c.output
