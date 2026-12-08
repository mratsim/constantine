# Constantine
# Copyright (c) 2018-2019    Status Research & Development GmbH
# Copyright (c) 2020-Present Mamy André-Ratsimbazafy
# Licensed and distributed under either of
#   * MIT license (license terms in the root directory or at http://opensource.org/licenses/MIT).
#   * Apache v2 license (license terms in the root directory or at http://www.apache.org/licenses/LICENSE-2.0).
# at your option. This file may not be copied, modified, or distributed except according to those terms.

import
  std/volatile,
  constantine/hashes,
  constantine/serialization/endians

# ############################################################
#
#                       leanSPHINCS
#
# ############################################################

# leanSPHINCS is the stateless hash-based signature of lean Ethereum.
# It is SLH-DSA (FIPS 205) over Keccak-256, with:
# - n = 16 bytes for every hash value, PK.seed and tree node,
# - WOTS+C as the one-time signature: a target-sum code and a counter
#   replace the Winternitz checksum,
# - a hypertree of 3 layers of heights 8, 8 and 10, from the bottom,
# - 24 FORS trees of height 10.
#
# A public key is 32 bytes, a signature 7740 bytes,
# and a verification costs 515 Keccak-f[1600] permutations.
# Signing is deterministic and stateless; a key signs at most 2^30 messages.
#
# The hashes follow FIPS 205's SHAKE instances, with Keccak-256 standing in
# for SHAKE256 and its output truncated to n bytes.
#
# References:
# - leanVM, `crates/lean_sphincs` and `doc/lean_sphincs/main.tex`
#   https://github.com/leanEthereum/leanVM
# - EthLib, the Lean specification of the scheme
#   https://github.com/ethereum/EthLib
# - FIPS 205, Stateless Hash-Based Digital Signature Standard
#   https://nvlpubs.nist.gov/nistpubs/FIPS/NIST.FIPS.205.pdf

{.push raises: [], checks: off.}

# Parameters
# ------------------------------------------------------------

const
  N = 16                  # n: the length of every hash value, PK.seed and node

  # The one-time signature (WOTS+C)
  W = 2                   # w: chunk size in bits
  ChainLen = 1 shl W      # 2^w: one more than the steps of a hash chain
  V = 64                  # v: code length, one hash chain per chunk
  TargetSum = 128         # T: the sum of every codeword's chunks
  CounterLen = 4          # the serialized width of an encoding counter

  # The hypertree
  Layers = 3                  # d
  LayerHeights = [8, 8, 10]   # the height of each layer's trees, bottom first
  H = 26                      # h: the bits of an index, a bottom leaf and its FORS instance

  # The few-time signature (FORS)
  ForsTrees = 24          # k
  ForsHeight = 10         # a

  # The message digest (FIPS 205 Algorithm 19): the FORS message `md`,
  # then the tree index, then the bottom leaf index.
  MdBytes = (ForsTrees * ForsHeight + 7) div 8
  TreeIndexBytes = (H - LayerHeights[0] + 7) div 8
  LeafIndexBytes = (LayerHeights[0] + 7) div 8
  DigestBytes = MdBytes + TreeIndexBytes + LeafIndexBytes  # m: the bytes H_msg outputs
  DigestCalls = (DigestBytes + 31) div 32                  # the Keccak-256 calls that give them

  AdrsLen = 32
  ForsOpeningSize = N + ForsHeight * N   # a FORS tree's opening: the secret, then the path
  MaxTreeHeight = 10

  # Hashed before SK.seed, so that no other scheme derives from the same bytes.
  # Also the context that frames the message in PRF_msg.
  SeedTag = block:
    const tag = "leanSPHINCS"
    var bytes: array[tag.len, byte]
    for i in 0 ..< tag.len:
      bytes[i] = byte(tag[i])
    bytes

  # Address types (FIPS 205 §4.2), and WOTS+C's encoding, which FIPS 205 has none of.
  WotsHash = 0'u32
  WotsPk = 1'u32
  Tree = 2'u32
  ForsTree = 3'u32
  ForsRoots = 4'u32
  WotsPrf = 5'u32
  ForsPrf = 6'u32
  WotsEnc = 7'u32

func layerSigSize(height: int): int =
  ## One layer's signature: the counter, the chain values and the path.
  CounterLen + V*N + height*N

func layerOffset(layer: int): int =
  ## Where layer `layer`'s signature starts: after the randomizer, the FORS openings
  ## and every layer below it.
  result = N + ForsTrees*ForsOpeningSize
  for l in 0 ..< layer:
    result += layerSigSize(LayerHeights[l])

const
  LeanSphincsSecretKeySize* = 32
  LeanSphincsPublicKeySize* = 2*N
  LeanSphincsMessageSize* = 32
  LeanSphincsSignatureSize* = layerOffset(Layers)

static:
  doAssert W * V == 8 * N
  doAssert TargetSum < V * (ChainLen - 1)
  doAssert H == LayerHeights[0] + LayerHeights[1] + LayerHeights[2]
  doAssert DigestBytes == 34 and DigestCalls == 2
  doAssert LeanSphincsSignatureSize == 7740

# Types
# ------------------------------------------------------------

type
  LeanSphincsSecretKey* = object
    ## `SK.seed`, the only secret.
    ## `PK.seed` and `SK.prf` are derived from it.
    seed*: array[LeanSphincsSecretKeySize, byte]

  LeanSphincsPublicKey* = object
    ## `PK.seed | PK.root`
    raw*: array[LeanSphincsPublicKeySize, byte]

  LeanSphincsSignature* = object
    ## The specification's serialization:
    ##   randomizer R: 16 bytes
    ##   24 FORS openings: secret 16 bytes | 10 path nodes of 16 bytes
    ##   3 layers, bottom first: counter (4 bytes, big-endian) | 64 chain values of 16 bytes | h path nodes of 16 bytes
    raw*: array[LeanSphincsSignatureSize, byte]

  Digest = array[N, byte]

  Adrs = object
    ## FIPS 205's address: 32 bytes, eight big-endian words.
    ## The layer (bytes 0..4), the tree (4..16), the type (16..20),
    ## then three words whose meaning the type gives:
    ## the key pair, the chain or tree height, and the hash or tree index.
    raw: array[AdrsLen, byte]

  ExpandedKey = object
    ## `SK.seed` with what key generation derives from it:
    ##   PK.seed = Trunc_n(Keccak-256(tag | SK.seed | 0))
    ##   SK.prf  = Keccak-256(tag | SK.seed | 1), 32 bytes
    skSeed: array[LeanSphincsSecretKeySize, byte]
    skPrf: array[32, byte]
    pkSeed: Digest

  OtsKey = object
    ## A one-time key of the hypertree: its layer, counted from the bottom,
    ## its tree on that layer, and its leaf in that tree.
    layer: int
    tree: uint64
    leaf: uint32

  TreeNodes = array[2 shl MaxTreeHeight, Digest]
    ## Every level of a tree of height up to 10, leaves first:
    ## see `levelStart`.

# Bytes
# ------------------------------------------------------------

func readDigest(src: openArray[byte], at: int): Digest {.inline.} =
  for i in 0 ..< N:
    result[i] = src[at+i]

func writeDigest(dst: var openArray[byte], at: int, d: Digest) {.inline.} =
  for i in 0 ..< N:
    dst[at+i] = d[i]

func readBE32(src: openArray[byte], at: int): uint32 {.inline.} =
  (uint32(src[at]) shl 24) or (uint32(src[at+1]) shl 16) or
    (uint32(src[at+2]) shl 8) or uint32(src[at+3])

# Addresses
# ------------------------------------------------------------

func initAdrs(layer: uint32, tree: uint64): Adrs =
  ## The address of tree `tree` of hypertree layer `layer`, type WOTS_HASH.
  result.raw.dumpRawInt(layer, 0, bigEndian)
  result.raw.dumpRawInt(tree, 8, bigEndian)

func withWord(a: Adrs, at: int, w: uint32): Adrs {.inline.} =
  result = a
  result.raw.dumpRawInt(w, at, bigEndian)

func withType(a: Adrs, t: uint32): Adrs =
  ## `setTypeAndClear`: type `t`, the last three words zero.
  result = a
  for i in 20 ..< AdrsLen:
    result.raw[i] = 0
  result.raw.dumpRawInt(t, 16, bigEndian)

func withKeyPair(a: Adrs, i: uint32): Adrs {.inline.} = a.withWord(20, i)
func withChain(a: Adrs, i: uint32): Adrs {.inline.} = a.withWord(24, i)
func withTreeHeight(a: Adrs, z: uint32): Adrs {.inline.} = a.withWord(24, z)
func withHash(a: Adrs, j: uint32): Adrs {.inline.} = a.withWord(28, j)
func withTreeIndex(a: Adrs, j: uint32): Adrs {.inline.} = a.withWord(28, j)

# Hash functions
# ------------------------------------------------------------
#
# Almost every hash of the scheme is PK.seed | ADRS | M with M of 16 or 32 bytes,
# 64 or 80 bytes, which fits one block of Keccak-256's 136-byte rate.
# Those load the 25 lanes of the Keccak state directly, pad, and permute once:
# going through the generic Keccak-256 context costs about 15% more per hash.
# Every field starts on a lane boundary (lane x+5y holds A[x, y], bytes little-endian).
# The longer hashes (T_v over 64 chain ends, T_k over 24 roots, H_msg, PRF_msg, key derivation)
# use the Keccak-256 context.

const Rate = 136   # Keccak-256's rate in bytes

func xorLanes(s: var array[25, uint64], lane: int, data: openArray[byte]) {.inline.} =
  ## XOR `data`, a whole number of 8-byte lanes, into the state from lane `lane`
  for i in 0 ..< data.len div 8:
    var w {.noInit.}: uint64
    when cpuEndian == littleEndian:
      copyMem(w.addr, data[8*i].unsafeAddr, 8)
    else:
      w = 0
      for j in 0 ..< 8:
        w = w or (uint64(data[8*i + j]) shl (8*j))
    s[lane + i] = s[lane + i] xor w

func padAndPermute(s: var array[25, uint64], len: static int) {.inline.} =
  ## Keccak-256's padding after `len` bytes, within a single block, then the permutation
  static: doAssert len < Rate
  s[len div 8] = s[len div 8] xor (0x01'u64 shl (8*(len mod 8)))
  s[Rate div 8 - 1] = s[Rate div 8 - 1] xor (0x80'u64 shl 56)
  keccak_f1600(s)

func squeezeTruncated(s: array[25, uint64]): Digest {.inline.} =
  ## Trunc_n of the digest: the first n bytes of the state
  for i in 0 ..< N:
    result[i] = byte(s[i div 8] shr (8*(i mod 8)))

func wipe[T](x: var T) {.inline.} =
  ## Zero `x`, which held secret data: a Keccak state, a context or a digest.
  ## Keccak-f is a permutation, so a permuted state gives back its input.
  ## Volatile stores: the compiler cannot drop them, although `x` is not read again.
  ## (`KeccakContext.clear` makes no such guarantee.)
  when sizeof(T) mod 8 == 0 and alignof(T) mod 8 == 0:
    let words = cast[ptr UncheckedArray[uint64]](x.addr)
    for i in 0 ..< sizeof(T) div 8:
      volatileStore(words[i].addr, 0'u64)
  else:
    let bytes = cast[ptr UncheckedArray[byte]](x.addr)
    for i in 0 ..< sizeof(T):
      volatileStore(bytes[i].addr, 0'u8)

func finishTruncated(ctx: var keccak256): Digest {.inline.} =
  ## `Trunc_n` of the Keccak-256 digest
  var digest {.noInit.}: array[32, byte]
  ctx.finish(digest)
  for i in 0 ..< N:
    result[i] = digest[i]

func prefixed(pkSeed: Digest, adrs: Adrs): keccak256 {.inline.} =
  ## A Keccak-256 context that has absorbed `PK.seed | ADRS`
  result.init()
  result.update(pkSeed)
  result.update(adrs.raw)

func th(pkSeed: Digest, adrs: Adrs, m: openArray[byte]): Digest =
  ## F, H, T_l and PRF: Trunc_n(Keccak-256(PK.seed | ADRS | M)).
  ## PRF(PK.seed, SK.seed, ADRS) is `th` of SK.seed.
  if m.len == N or m.len == 2*N:
    var s: array[25, uint64]
    s.xorLanes(0, pkSeed)
    s.xorLanes(2, adrs.raw)
    s.xorLanes(6, m)
    if m.len == N: s.padAndPermute(N + AdrsLen + N)
    else: s.padAndPermute(N + AdrsLen + 2*N)
    result = s.squeezeTruncated()
    s.wipe() # M may be secret: SK.seed for PRF, a chain value, a FORS secret
    return
  var ctx = prefixed(pkSeed, adrs)
  ctx.update(m)
  ctx.finishTruncated()

func th(pkSeed: Digest, adrs: Adrs, left, right: Digest): Digest =
  ## `th` of a tree node's two children, left then right.
  var s: array[25, uint64]
  s.xorLanes(0, pkSeed)
  s.xorLanes(2, adrs.raw)
  s.xorLanes(6, left)
  s.xorLanes(8, right)
  s.padAndPermute(N + AdrsLen + 2*N)
  s.squeezeTruncated()

func expand(sk: LeanSphincsSecretKey): ExpandedKey =
  ## `slh_keygen_internal`'s derivation of PK.seed and SK.prf from SK.seed
  result.skSeed = sk.seed
  for domain in 0'u8 .. 1'u8:
    var ctx {.noInit.}: keccak256
    ctx.init()
    ctx.update(SeedTag)
    ctx.update(sk.seed)
    ctx.update([domain])
    var digest {.noInit.}: array[32, byte]
    ctx.finish(digest)
    ctx.wipe() # It absorbed SK.seed
    if domain == 0:
      for i in 0 ..< N:
        result.pkSeed[i] = digest[i]
    else:
      result.skPrf = digest
    digest.wipe() # SK.prf, or the rest of PK.seed's hash

func prfMsg(skPrf: array[32, byte], optRand: Digest, message: array[LeanSphincsMessageSize, byte]): Digest =
  ## PRF_msg(SK.prf, opt_rand, M') = Trunc_n(Keccak-256(SK.prf | opt_rand | M'))
  ## with M' = 0x00 | len(ctx) | ctx | M, pure SLH-DSA's framing (FIPS 205 Algorithms 22 and 24),
  ## under the scheme's tag as the context.
  var ctx {.noInit.}: keccak256
  ctx.init()
  ctx.update(skPrf)
  ctx.update(optRand)
  ctx.update([0'u8, byte(SeedTag.len)])
  ctx.update(SeedTag)
  ctx.update(message)
  result = ctx.finishTruncated()
  ctx.wipe() # It absorbed SK.prf

func hMsg(r, pkSeed, pkRoot: Digest,
          message: array[LeanSphincsMessageSize, byte]): array[32*DigestCalls, byte] =
  ## H_msg(R, PK.seed, PK.root, M) in counter mode:
  ## the calls Keccak-256(Z | BE_32(i)) with Z = R | PK.seed | PK.root | M,
  ## of which the first `DigestBytes` are H_msg. The message is not framed.
  var z {.noInit.}: keccak256
  z.init()
  z.update(r)
  z.update(pkSeed)
  z.update(pkRoot)
  z.update(message)
  for i in 0 ..< DigestCalls:
    var call = z
    call.update(toBytes(uint32 i, bigEndian))
    var digest {.noInit.}: array[32, byte]
    call.finish(digest)
    for j in 0 ..< 32:
      result[32*i + j] = digest[j]

func digestFields(digest: array[32*DigestCalls, byte], idx: var uint64, leaves: var array[ForsTrees, int]) =
  ## The index and the FORS leaves a message digest spells (FIPS 205 Algorithm 19):
  ## the first `MdBytes` give each FORS tree's leaf, `a` bits per tree, most significant first,
  ## the next `TreeIndexBytes` the tree and the last `LeafIndexBytes` its leaf,
  ## each a big-endian integer cut to its bits. The index is the tree then the leaf.
  for c in 0 ..< ForsTrees:
    var leaf = 0
    for j in 0 ..< ForsHeight:
      let p = ForsHeight*c + j
      leaf = (leaf shl 1) or int((digest[p div 8] shr (7 - p mod 8)) and 1)
    leaves[c] = leaf

  var tree = 0'u64
  for i in MdBytes ..< MdBytes + TreeIndexBytes:
    tree = (tree shl 8) or uint64(digest[i])
  tree = tree and ((1'u64 shl (H - LayerHeights[0])) - 1)

  var leaf = 0'u64
  for i in MdBytes + TreeIndexBytes ..< DigestBytes:
    leaf = (leaf shl 8) or uint64(digest[i])
  leaf = leaf and ((1'u64 shl LayerHeights[0]) - 1)

  idx = (tree shl LayerHeights[0]) or leaf

# Merkle trees
# ------------------------------------------------------------

func levelStart(height, z: int): int {.inline.} =
  ## Where level `z` of a tree of height `height` starts in `TreeNodes`:
  ## the 2^height leaves at 0, the 2^(height-1) nodes of level 1 after them, …, the root last.
  (2 shl height) - (2 shl (height - z))

func root(nodes: TreeNodes, height: int): Digest {.inline.} =
  nodes[levelStart(height, height)]

func copyPath(dst: var openArray[byte], nodes: TreeNodes, height, leaf: int) =
  ## The authentication path of `leaf`, from the leaf up
  for z in 0 ..< height:
    dst.writeDigest(z*N, nodes[levelStart(height, z) + ((leaf shr z) xor 1)])

# WOTS+C, the one-time signature
# ------------------------------------------------------------
#
# A codeword is `v` chunks of `w` bits summing to `T`.
# Two distinct words of equal sum cannot be ordered componentwise,
# so revealing chain position x_i on every chain gives a forger nothing.
# Most messages do not encode into the code, hence the counter
# the signer searches for and the signature carries.

func otsKey(layer: int, idx: uint64): OtsKey =
  ## The key of `layer` on the way from bottom leaf `idx` up:
  ## the bits below the layer dropped, the rest split into a tree and a leaf.
  var below = 0
  for l in 0 ..< layer:
    below += LayerHeights[l]
  let height = LayerHeights[layer]
  let e = idx shr below
  OtsKey(layer: layer, tree: e shr height, leaf: uint32(e and ((1'u64 shl height) - 1)))

func treeAdrs(key: OtsKey): Adrs {.inline.} =
  ## The address of the key's tree, type WOTS_HASH
  initAdrs(uint32 key.layer, key.tree)

func adrs(key: OtsKey, t: uint32): Adrs {.inline.} =
  ## The key's address of type `t`: its tree's, with its leaf as the key pair.
  key.treeAdrs().withType(t).withKeyPair(key.leaf)

func chain(pkSeed: Digest, key: OtsKey, i, start, steps: int, value: Digest): Digest =
  ## `steps` steps of chain `i` from position `start`.
  ## A step's hash address is the position it leaves.
  let adrs = key.adrs(WotsHash).withChain(uint32 i)
  result = value
  for pos in start ..< start + steps:
    let next = th(pkSeed, adrs.withHash(uint32 pos), result)
    result = next

func encoder(pkSeed: Digest, key: OtsKey, message: Digest): array[25, uint64] =
  ## The lanes of Enc(K, M, c) before its counter: PK.seed | ADRS_enc(K) | M
  result.xorLanes(0, pkSeed)
  result.xorLanes(2, key.adrs(WotsEnc).raw)
  result.xorLanes(6, message)

func encode(encoder: array[25, uint64], c: uint32): Digest =
  ## Trunc_n(Keccak-256(PK.seed | ADRS_enc(K) | M | BE_32(c))): the counter is bytes 64..68, lane 8
  var s = encoder
  let be = toBytes(c, bigEndian)
  s[8] = s[8] xor (uint64(be[0]) or (uint64(be[1]) shl 8) or (uint64(be[2]) shl 16) or (uint64(be[3]) shl 24))
  s.padAndPermute(N + AdrsLen + N + CounterLen)
  s.squeezeTruncated()

func chunkSum(d: Digest): int =
  ## The sum of the digest's `w`-bit chunks
  for b in d:
    result += int(b shr 6) + int((b shr 4) and 3) + int((b shr 2) and 3) + int(b and 3)

func chunk(d: Digest, i: int): int {.inline.} =
  ## `base_2b(D, w, v)[i]` (FIPS 205 Algorithm 4): chunk `i`, most significant first
  int((d[i div 4] shr (6 - 2*(i mod 4))) and 3)

func wotsSearch(encoder: array[25, uint64], first, last: uint32,
                counter: var uint32, codeword: var Digest): bool =
  ## The least admissible counter in `first .. last`, and its codeword,
  ## or false if there is none.
  var c = first
  while true:
    let d = encode(encoder, c)
    if d.chunkSum() == TargetSum:
      counter = c
      codeword = d
      return true
    if c == last:
      return false
    c += 1

func wotsChains(dst: var openArray[byte], sk: ExpandedKey, key: OtsKey, counter: uint32, codeword: Digest) =
  ## Writes the counter and the 64 chain values that the codeword opens into `dst`
  dst.dumpRawInt(counter, 0, bigEndian)
  let prfAdrs = key.adrs(WotsPrf)
  for i in 0 ..< V:
    let secret = th(sk.pkSeed, prfAdrs.withChain(uint32 i), sk.skSeed)
    dst.writeDigest(CounterLen + i*N, chain(sk.pkSeed, key, i, 0, codeword.chunk(i), secret))

func wotsSign(dst: var openArray[byte], sk: ExpandedKey, key: OtsKey, message: Digest): bool =
  ## Writes the counter and the 64 chain values of `message`'s one-time signature into `dst`.
  ## The counter is the LEAST admissible one: a resumed or randomized search
  ## would sign two incomparable codewords with one key.
  ## Returns false only if no counter of the 2^32 is admissible,
  ## which happens with probability below 2^-378193.
  var counter: uint32
  var codeword {.noInit.}: Digest
  if not wotsSearch(encoder(sk.pkSeed, key, message), 0, high(uint32), counter, codeword):
    return false
  dst.wotsChains(sk, key, counter, codeword)
  return true

func wotsLeaf(leaf: var Digest, pkSeed: Digest, key: OtsKey, message: Digest,
              c: uint32, chainValues: openArray[byte]): bool =
  ## The leaf a claimed one-time signature recovers,
  ## or false if its counter is not admissible for the message.
  let codeword = encode(encoder(pkSeed, key, message), c)
  if codeword.chunkSum() != TargetSum:
    return false
  var ends {.noInit.}: array[V*N, byte]
  for i in 0 ..< V:
    let start = codeword.chunk(i)
    ends.writeDigest(i*N, chain(pkSeed, key, i, start, ChainLen - 1 - start, chainValues.readDigest(i*N)))
  leaf = th(pkSeed, key.adrs(WotsPk), ends)
  return true

func wotsPublicLeaf(sk: ExpandedKey, key: OtsKey): Digest =
  ## The Merkle leaf of a one-time key, its public key: T_v over its chain ends
  var ends {.noInit.}: array[V*N, byte]
  let prfAdrs = key.adrs(WotsPrf)
  for i in 0 ..< V:
    let secret = th(sk.pkSeed, prfAdrs.withChain(uint32 i), sk.skSeed)
    ends.writeDigest(i*N, chain(sk.pkSeed, key, i, 0, ChainLen - 1, secret))
  th(sk.pkSeed, key.adrs(WotsPk), ends)

# The hypertree
# ------------------------------------------------------------

func treeNode(pkSeed: Digest, key: OtsKey, z, j: int, left, right: Digest): Digest =
  ## Node `j` at height `z` of the tree holding `key`, from its two children
  let adrs = key.treeAdrs().withType(Tree).withTreeHeight(uint32 z).withTreeIndex(uint32 j)
  th(pkSeed, adrs, left, right)

func treeLevels(nodes: var TreeNodes, pkSeed: Digest, key: OtsKey) =
  ## The levels above the leaves of the tree holding `key`, its root last
  let height = LayerHeights[key.layer]
  for z in 1 .. height:
    let below = levelStart(height, z-1)
    let here = levelStart(height, z)
    for j in 0 ..< (1 shl (height - z)):
      nodes[here + j] = treeNode(pkSeed, key, z, j, nodes[below + 2*j], nodes[below + 2*j + 1])

func buildTree(nodes: var TreeNodes, sk: ExpandedKey, key: OtsKey) =
  ## Every level of the tree holding `key`, its leaves first and its root last.
  ## The leaves, one-time public keys, are 99.6% of the hashes.
  for leaf in 0 ..< (1 shl LayerHeights[key.layer]):
    nodes[leaf] = wotsPublicLeaf(sk, OtsKey(layer: key.layer, tree: key.tree, leaf: uint32 leaf))
  nodes.treeLevels(sk.pkSeed, key)

func treeFold(pkSeed: Digest, key: OtsKey, leaf: Digest, path: openArray[byte]): Digest =
  ## The root that the key's leaf and its authentication path reach
  let e = int key.leaf
  result = leaf
  for z in 0 ..< LayerHeights[key.layer]:
    let sibling = path.readDigest(z*N)
    let j = (e shr z) shr 1
    let next =
      if ((e shr z) and 1) == 0: treeNode(pkSeed, key, z+1, j, result, sibling)
      else: treeNode(pkSeed, key, z+1, j, sibling, result)
    result = next

# FORS, the few-time signature
# ------------------------------------------------------------
#
# The instance of bottom leaf `idx` has 24 trees of height 10,
# whose leaves hash secrets derived from SK.seed.
# The message digest picks a leaf in every tree,
# and the signature reveals its secret and its path.
# The FORS public key is T_k over the trees' roots,
# which the bottom one-time key signs.

func forsAdrs(idx: uint64, t: uint32): Adrs {.inline.} =
  ## Instance `idx`'s address of type `t`: the bottom key's tree, and its leaf as the key pair
  otsKey(0, idx).adrs(t)

func forsNodeAdrs(base: Adrs, c, z, j: int): Adrs {.inline.} =
  ## Node `j` at height `z` of tree `c`: its tree index counts across the trees.
  ## `base` is the instance's FORS_TREE address.
  base.withTreeHeight(uint32 z).withTreeIndex(uint32((c shl (ForsHeight - z)) + j))

func forsSecret(sk: ExpandedKey, idx: uint64, c, leaf: int): Digest {.inline.} =
  ## `fors_skGen`: the secret of leaf `leaf` of tree `c`
  th(sk.pkSeed, forsAdrs(idx, ForsPrf).withTreeIndex(uint32((c shl ForsHeight) + leaf)), sk.skSeed)

func forsLeaf(sk: ExpandedKey, idx: uint64, c, leaf: int): Digest {.inline.} =
  ## Leaf `leaf` of tree `c`: F of its secret
  th(sk.pkSeed, forsNodeAdrs(forsAdrs(idx, ForsTree), c, 0, leaf), forsSecret(sk, idx, c, leaf))

func forsLevels(nodes: var TreeNodes, pkSeed: Digest, idx: uint64, c: int,
                firstLevel = 1, lastLevel = ForsHeight,
                firstLeaf = 0, numLeaves = 1 shl ForsHeight) =
  ## Levels `firstLevel .. lastLevel` of tree `c`, above leaves `firstLeaf ..< firstLeaf + numLeaves`.
  ## By default, every level above the leaves, the root last.
  let treeBase = forsAdrs(idx, ForsTree)
  for z in firstLevel .. lastLevel:
    let below = levelStart(ForsHeight, z-1)
    let here = levelStart(ForsHeight, z)
    for j in (firstLeaf shr z) ..< ((firstLeaf + numLeaves) shr z):
      nodes[here + j] = th(pkSeed, forsNodeAdrs(treeBase, c, z, j), nodes[below + 2*j], nodes[below + 2*j + 1])

func forsOpen(opening: var openArray[byte], nodes: TreeNodes, sk: ExpandedKey, idx: uint64, c, s: int) =
  ## The opening of leaf `s` of tree `c`, built in `nodes`: the leaf's secret, then its path
  opening.writeDigest(0, forsSecret(sk, idx, c, s))
  opening.toOpenArray(N, ForsOpeningSize - 1).copyPath(nodes, ForsHeight, s)

func forsTree(nodes: var TreeNodes, opening: var openArray[byte],
              sk: ExpandedKey, idx: uint64, c, s: int): Digest =
  ## Builds tree `c` of FORS instance `idx` in `nodes`,
  ## writes the opening of its leaf `s` (the secret, then the path) into `opening`,
  ## and returns the tree's root.
  for leaf in 0 ..< (1 shl ForsHeight):
    nodes[leaf] = forsLeaf(sk, idx, c, leaf)
  nodes.forsLevels(sk.pkSeed, idx, c)
  opening.forsOpen(nodes, sk, idx, c, s)
  nodes.root(ForsHeight)

func forsKey(pkSeed: Digest, idx: uint64, roots: array[ForsTrees*N, byte]): Digest {.inline.} =
  ## T_k over the trees' roots: the FORS public key
  th(pkSeed, forsAdrs(idx, ForsRoots), roots)

func forsSign(dst: var openArray[byte], sk: ExpandedKey, idx: uint64, leaves: array[ForsTrees, int]): Digest =
  ## Writes instance `idx`'s openings at `leaves` into `dst`
  ## and returns its public key, building each tree once.
  var nodes {.noInit.}: TreeNodes
  var roots {.noInit.}: array[ForsTrees*N, byte]
  for c in 0 ..< ForsTrees:
    let opening = c*ForsOpeningSize
    roots.writeDigest(c*N, nodes.forsTree(dst.toOpenArray(opening, opening + ForsOpeningSize - 1), sk, idx, c, leaves[c]))
  forsKey(sk.pkSeed, idx, roots)

func forsRecover(pkSeed: Digest, idx: uint64, leaves: array[ForsTrees, int], openings: openArray[byte]): Digest =
  ## The FORS public key that the openings reach at `leaves`
  var roots {.noInit.}: array[ForsTrees*N, byte]
  let treeBase = forsAdrs(idx, ForsTree)

  for c in 0 ..< ForsTrees:
    let s = leaves[c]
    let opening = c*ForsOpeningSize
    var node = th(pkSeed, forsNodeAdrs(treeBase, c, 0, s), openings.toOpenArray(opening, opening + N - 1))
    for z in 0 ..< ForsHeight:
      let sibling = openings.readDigest(opening + N + z*N)
      let adrs = forsNodeAdrs(treeBase, c, z+1, (s shr z) shr 1)
      let next =
        if ((s shr z) and 1) == 0: th(pkSeed, adrs, node, sibling)
        else: th(pkSeed, adrs, sibling, node)
      node = next
    roots.writeDigest(c*N, node)

  forsKey(pkSeed, idx, roots)

# Public API
# ------------------------------------------------------------

type
  LeanSphincsSigningKey* = object
    ## A secret key with the top tree of its hypertree.
    ##
    ## Every signature needs the top tree, for PK.root and the top layer's path,
    ## and building it (1024 one-time keys) is about half of signing.
    ## A signing key builds it once: keep one to sign several messages.
    ## The tree is public, but the object holds the secret key. Size: about 32 KiB.
    sk: ExpandedKey
    top: TreeNodes

func init*(signingKey: var LeanSphincsSigningKey, secretKey: LeanSphincsSecretKey) =
  ## Prepare a secret key for signing: as costly as key generation.
  signingKey.sk = secretKey.expand()
  signingKey.top.buildTree(signingKey.sk, otsKey(Layers-1, 0))

func publicKey*(publicKey: var LeanSphincsPublicKey, signingKey: LeanSphincsSigningKey) =
  ## The public key of a signing key: PK.seed and the top tree's root
  publicKey.raw.writeDigest(0, signingKey.sk.pkSeed)
  publicKey.raw.writeDigest(N, signingKey.top.root(LayerHeights[Layers-1]))

func keyGen*(publicKey: var LeanSphincsPublicKey, secretKey: LeanSphincsSecretKey) =
  ## Compute the public key of a secret key.
  ## This builds the top tree: 1024 one-time keys.
  var signingKey {.noInit.}: LeanSphincsSigningKey
  signingKey.init(secretKey)
  publicKey.publicKey(signingKey)

func sign*(signature: var LeanSphincsSignature,
           signingKey: LeanSphincsSigningKey,
           message: array[LeanSphincsMessageSize, byte]): bool =
  ## Sign a 32-byte message. Deterministic and stateless:
  ## opt_rand is PK.seed (`slh_sign_internal`, deterministic variant).
  ## A key signs at most 2^30 messages.
  ##
  ## This builds the FORS instance and the two trees below the top one.
  ## About 70 KiB of stack is used for them.
  ##
  ## Returns false only if a one-time signature finds no admissible counter
  ## among 2^32, with probability below 2^-378193.
  ## The signature is then incomplete and does not verify.
  template sk: untyped = signingKey.sk
  let pkRoot = signingKey.top.root(LayerHeights[Layers-1])

  let r = prfMsg(sk.skPrf, sk.pkSeed, message)
  signature.raw.writeDigest(0, r)
  var idx: uint64
  var leaves: array[ForsTrees, int]
  digestFields(hMsg(r, sk.pkSeed, pkRoot, message), idx, leaves)

  var signed = signature.raw.toOpenArray(N, N + ForsTrees*ForsOpeningSize - 1).forsSign(sk, idx, leaves)

  var nodes {.noInit.}: TreeNodes
  for layer in 0 ..< Layers:
    let key = otsKey(layer, idx)
    let height = LayerHeights[layer]
    let wots = layerOffset(layer)
    let path = wots + CounterLen + V*N
    if not signature.raw.toOpenArray(wots, path - 1).wotsSign(sk, key, signed):
      return false
    if layer == Layers-1:
      signature.raw.toOpenArray(path, path + height*N - 1).copyPath(signingKey.top, height, int key.leaf)
    else:
      nodes.buildTree(sk, key)
      signature.raw.toOpenArray(path, path + height*N - 1).copyPath(nodes, height, int key.leaf)
      signed = nodes.root(height)
  return true

func sign*(signature: var LeanSphincsSignature,
           secretKey: LeanSphincsSecretKey,
           message: array[LeanSphincsMessageSize, byte]): bool =
  ## Sign a 32-byte message from the secret key alone.
  ## This builds the top tree first, about half of the time:
  ## to sign several messages, sign with a `LeanSphincsSigningKey`.
  ## See `sign` with a signing key.
  var signingKey {.noInit.}: LeanSphincsSigningKey
  signingKey.init(secretKey)
  signature.sign(signingKey, message)

func verify*(publicKey: LeanSphincsPublicKey,
             message: array[LeanSphincsMessageSize, byte],
             signature: LeanSphincsSignature): bool =
  ## Verify a signature of a 32-byte message under a public key.
  ## Variable-time: everything it computes is public.
  let pkSeed = publicKey.raw.readDigest(0)
  let pkRoot = publicKey.raw.readDigest(N)

  var idx: uint64
  var leaves: array[ForsTrees, int]
  digestFields(hMsg(signature.raw.readDigest(0), pkSeed, pkRoot, message), idx, leaves)

  var signed = forsRecover(pkSeed, idx, leaves, signature.raw.toOpenArray(N, N + ForsTrees*ForsOpeningSize - 1))

  for layer in 0 ..< Layers:
    let key = otsKey(layer, idx)
    let wots = layerOffset(layer)
    let path = wots + CounterLen + V*N
    var leaf {.noInit.}: Digest
    let counter = signature.raw.readBE32(wots)
    if not leaf.wotsLeaf(pkSeed, key, signed, counter, signature.raw.toOpenArray(wots + CounterLen, path - 1)):
      return false
    signed = treeFold(pkSeed, key, leaf, signature.raw.toOpenArray(path, path + LayerHeights[layer]*N - 1))

  return signed == pkRoot

{.pop.} # raises: [], checks: off
