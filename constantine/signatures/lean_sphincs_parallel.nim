# Constantine
# Copyright (c) 2018-2019    Status Research & Development GmbH
# Copyright (c) 2020-Present Mamy André-Ratsimbazafy
# Licensed and distributed under either of
#   * MIT license (license terms in the root directory or at http://opensource.org/licenses/MIT).
#   * Apache v2 license (license terms in the root directory or at http://www.apache.org/licenses/LICENSE-2.0).
# at your option. This file may not be copied, modified, or distributed except according to those terms.

when not compileOption("threads"):
  {.error: "This requires --threads:on compilation flag".}

# Import all of lean_sphincs, including private symbols, and reexport
import ./lean_sphincs {.all.}
export lean_sphincs

import
  std/[atomics, importutils],
  constantine/threadpool/threadpool,
  constantine/platforms/allocs

privateAccess(ExpandedKey)
privateAccess(OtsKey)
privateAccess(LeanSphincsSigningKey)

# No exceptions allowed in core cryptographic operations
{.push raises: [].}
{.push checks: off.}

# ############################################################
#
#               leanSPHINCS on a threadpool
#
# ############################################################
#
# Key generation and signing build Merkle trees whose leaves are independent:
# - a hypertree leaf is a one-time public key, 264 Keccak permutations,
#   and a hypertree's tree has 256 or 1024 of them: 99.6% of its hashes;
# - a FORS leaf is 2 permutations, and an instance has 24 trees of 1024 leaves.
# The trees a signature opens depend on the message digest only, not on each other:
# the FORS trees, the bottom and the middle tree are built together.
# Each layer's one-time signature signs the root of the layer below,
# so once the trees are built, the 3 one-time signatures are independent too.
#
# The WOTS+C counter searches, about 13 600 tries per layer, run in batches of small chunks
# searched in parallel, and keep the least admissible counter:
# signatures are the same as the serial `sign`'s.
#
# Verification, 515 permutations (75 µs), is too small to split.

proc spawnTreeLeaves(tp: Threadpool, nodes: ptr TreeNodes, sk: ptr ExpandedKey, key: OtsKey) =
  ## The leaves of the tree holding `key`, one-time public keys, in parallel.
  ## Must be called in a `syncScope`, and the tree's levels computed after it.
  let layer = key.layer
  let tree = key.tree
  tp.parallelFor leaf in 0 ..< (1 shl LayerHeights[layer]):
    captures: {nodes, sk, layer, tree}
    nodes[][leaf] = wotsPublicLeaf(sk[], OtsKey(layer: layer, tree: tree, leaf: uint32 leaf))

const ForsSubtreeHeight = 6
  # FORS trees are built by subtrees of 64 leaves and the 6 levels above them, 191 permutations a task.
  # Only the top 15 nodes of each tree are left for after.

proc spawnForsSubtrees(tp: Threadpool, trees: ptr UncheckedArray[TreeNodes], sk: ptr ExpandedKey, idx: uint64) =
  ## The 24 trees of FORS instance `idx` up to height `ForsSubtreeHeight`, by subtrees in parallel.
  ## Must be called in a `syncScope`, and the levels above computed after it.
  const SubtreesPerTree = 1 shl (ForsHeight - ForsSubtreeHeight)
  tp.parallelFor i in 0 ..< ForsTrees * SubtreesPerTree:
    captures: {trees, sk, idx}
    let c = i div SubtreesPerTree
    let firstLeaf = (i mod SubtreesPerTree) shl ForsSubtreeHeight
    for leaf in firstLeaf ..< firstLeaf + (1 shl ForsSubtreeHeight):
      trees[c][leaf] = forsLeaf(sk[], idx, c, leaf)
    trees[c].forsLevels(sk.pkSeed, idx, c, lastLevel = ForsSubtreeHeight,
                        firstLeaf = firstLeaf, numLeaves = 1 shl ForsSubtreeHeight)

proc spawnForsTops(tp: Threadpool, trees: ptr UncheckedArray[TreeNodes], roots: ptr array[ForsTrees*N, byte],
                   openings: ptr UncheckedArray[byte], sk: ptr ExpandedKey,
                   idx: uint64, leaves: ptr array[ForsTrees, int]) =
  ## The levels above the subtrees of FORS instance `idx`'s 24 trees,
  ## their roots and their openings at `leaves`, a tree per task.
  ## Must be called in a `syncScope`, after `spawnForsSubtrees`.
  tp.parallelFor c in 0 ..< ForsTrees:
    captures: {trees, roots, openings, sk, idx, leaves}
    trees[c].forsLevels(sk.pkSeed, idx, c, firstLevel = ForsSubtreeHeight + 1)
    let opening = c*ForsOpeningSize
    openings.toOpenArray(opening, opening + ForsOpeningSize - 1).forsOpen(trees[c], sk[], idx, c, leaves[c])
    roots[].writeDigest(c*N, trees[c].root(ForsHeight))

proc wotsSearchLayers_parallel(tp: Threadpool, encoders: ptr array[Layers, array[25, uint64]],
                               counters: var array[Layers, uint32], codewords: var array[Layers, Digest]): bool =
  ## `wotsSearch` of every layer's one-time signature at once, over all 2^32 counters.
  ##
  ## Tasks take chunks of counters from a shared count per layer, in increasing order,
  ## and stop taking a layer's chunks once a chunk would start past the least admissible counter found.
  ## The chunk holding the least admissible counter L is always searched:
  ## the least found is never below L. So the least found is L, as in the serial search.
  ## At most one chunk per task is searched past it.
  ## Returns false if a layer has no admissible counter.
  const ChunkSize = 64
  const NumChunks = (1'i64 shl 32) div ChunkSize
  const NotFound = high(int64)
  var next: array[Layers, Atomic[int64]]     # per layer: the next chunk to take
  var least: array[Layers, Atomic[int64]]    # per layer: the least admissible counter found, or NotFound
  for layer in 0 ..< Layers:
    next[layer].store(0, moRelaxed)
    least[layer].store(NotFound, moRelaxed)
  let nextPtr = next.addr
  let leastPtr = least.addr

  syncScope:
    tp.parallelFor task in 0 ..< Layers * tp.numThreads.int:
      captures: {encoders, nextPtr, leastPtr}
      let layer = task mod Layers
      while true:
        let k = nextPtr[layer].fetchAdd(1, moRelaxed)
        if k >= NumChunks or k*ChunkSize > leastPtr[layer].load(moRelaxed):
          break
        var c: uint32
        var d {.noInit.}: Digest
        if wotsSearch(encoders[layer], uint32(k*ChunkSize), uint32(k*ChunkSize + ChunkSize - 1), c, d):
          # Keep the least: a task that took an earlier chunk may find a smaller counter later
          var current = leastPtr[layer].load(moRelaxed)
          while int64(c) < current and
                not leastPtr[layer].compareExchangeWeak(current, int64(c), moRelaxed, moRelaxed):
            discard
          break

  for layer in 0 ..< Layers:
    let c = least[layer].load(moRelaxed)
    if c == NotFound:
      return false
    counters[layer] = uint32 c
    codewords[layer] = encode(encoders[layer], counters[layer])
  return true

# Public API
# ------------------------------------------------------------

proc init_parallel*(tp: Threadpool, signingKey: var LeanSphincsSigningKey, secretKey: LeanSphincsSecretKey) =
  ## `init` with the top tree built on the threadpool
  signingKey.sk = secretKey.expand()
  let key = otsKey(Layers-1, 0)
  syncScope:
    tp.spawnTreeLeaves(signingKey.top.addr, signingKey.sk.addr, key)
  signingKey.top.treeLevels(signingKey.sk.pkSeed, key)

proc keyGen_parallel*(tp: Threadpool, publicKey: var LeanSphincsPublicKey, secretKey: LeanSphincsSecretKey) =
  ## `keyGen` with the top tree built on the threadpool
  var signingKey {.noInit.}: LeanSphincsSigningKey
  tp.init_parallel(signingKey, secretKey)
  publicKey.publicKey(signingKey)

proc sign_parallel*(tp: Threadpool, signature: var LeanSphincsSignature,
                    signingKey: LeanSphincsSigningKey,
                    message: array[LeanSphincsMessageSize, byte]): bool =
  ## `sign` on the threadpool: the same signature.
  ## Returns false only where `sign` does.
  let sk = signingKey.sk.unsafeAddr
  let raw = cast[ptr UncheckedArray[byte]](signature.raw.addr)
  let pkRoot = signingKey.top.root(LayerHeights[Layers-1])

  let r = prfMsg(sk.skPrf, sk.pkSeed, message)
  signature.raw.writeDigest(0, r)
  var idx: uint64
  var leaves: array[ForsTrees, int]
  digestFields(hMsg(r, sk.pkSeed, pkRoot, message), idx, leaves)

  # Every tree the signature opens below the top one, together: the leaves, then the levels
  var trees {.noInit.}: array[Layers-1, TreeNodes]
  let forsTrees = allocHeapArrayAligned(TreeNodes, ForsTrees, alignment = 64)
  var roots {.noInit.}: array[ForsTrees*N, byte]
  syncScope:
    for layer in 0 ..< Layers-1:
      tp.spawnTreeLeaves(trees[layer].addr, sk, otsKey(layer, idx))
    tp.spawnForsSubtrees(forsTrees, sk, idx)
  syncScope:
    tp.spawnForsTops(forsTrees, roots.addr, cast[ptr UncheckedArray[byte]](raw[N].addr), sk, idx, leaves.addr)
    for layer in 0 ..< Layers-1:
      trees[layer].treeLevels(sk.pkSeed, otsKey(layer, idx))
  freeHeapAligned(forsTrees)

  # The one-time signatures, each of the root below: the counters, then the chains
  var encoders {.noInit.}: array[Layers, array[25, uint64]]
  encoders[0] = encoder(sk.pkSeed, otsKey(0, idx), forsKey(sk.pkSeed, idx, roots))
  for layer in 1 ..< Layers:
    encoders[layer] = encoder(sk.pkSeed, otsKey(layer, idx), trees[layer-1].root(LayerHeights[layer-1]))
  var counters: array[Layers, uint32]
  var codewords {.noInit.}: array[Layers, Digest]
  if not tp.wotsSearchLayers_parallel(encoders.addr, counters, codewords):
    return false

  let countersPtr = counters.addr
  let codewordsPtr = codewords.addr
  syncScope:
    tp.parallelFor layer in 0 ..< Layers:
      captures: {raw, sk, idx, countersPtr, codewordsPtr}
      let wots = layerOffset(layer)
      raw.toOpenArray(wots, wots + CounterLen + V*N - 1).wotsChains(
        sk[], otsKey(layer, idx), countersPtr[layer], codewordsPtr[layer])

  # The paths
  for layer in 0 ..< Layers:
    let height = LayerHeights[layer]
    let path = layerOffset(layer) + CounterLen + V*N
    let leaf = int otsKey(layer, idx).leaf
    if layer == Layers-1:
      signature.raw.toOpenArray(path, path + height*N - 1).copyPath(signingKey.top, height, leaf)
    else:
      signature.raw.toOpenArray(path, path + height*N - 1).copyPath(trees[layer], height, leaf)
  return true

proc sign_parallel*(tp: Threadpool, signature: var LeanSphincsSignature,
                    secretKey: LeanSphincsSecretKey,
                    message: array[LeanSphincsMessageSize, byte]): bool =
  ## `sign` from the secret key alone, on the threadpool.
  ## To sign several messages, sign with a `LeanSphincsSigningKey`.
  var signingKey {.noInit.}: LeanSphincsSigningKey
  tp.init_parallel(signingKey, secretKey)
  tp.sign_parallel(signature, signingKey, message)

{.pop.} # checks: off
{.pop.} # raises: []
