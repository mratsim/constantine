# Constantine
# Copyright (c) 2018-2019    Status Research & Development GmbH
# Copyright (c) 2020-Present Mamy André-Ratsimbazafy
# Licensed and distributed under either of
#   * MIT license (license terms in the root directory or at http://opensource.org/licenses/MIT).
#   * Apache v2 license (license terms in the root directory or at http://www.apache.org/licenses/LICENSE-2.0).
# at your option. This file may not be copied, modified, or distributed except according to those terms.

import
  # Standard library
  std/[os, strutils, unittest],
  # Internals
  constantine/hashes,
  constantine/serialization/codecs,
  constantine/ethereum_eip4844_kzg {.all.},
  constantine/named/algebras,
  constantine/math/arithmetic,
  constantine/math/io/[io_bigints, io_fields],
  # Test utilities
  ./testutils/eth_consensus_utils

# Organization
#
# We choose not to use a type schema here, unlike with the other json-based tests
# like:
# - t_ethereum_bls_signatures
# - t_ethereum_evm_precompiles
#
# They'll add a lot of verbosity due to all the KZG types
# and failure modes (subgroups, ...)
# https://nimyaml.org/serialization.html

const
  TestVectorsDir =
    currentSourcePath.rsplit(DirSep, 1)[0] / "protocol_ethereum_eip4844_deneb_kzg"

TestVectorsDir.testGen(blob_to_kzg_commitment, "kzg-mainnet", testVector):
  parseAssign(testVector, blob, BYTES_PER_BLOB, testVector["input"]["blob"].content)

  var commitment: array[BYTES_PER_COMMITMENT, byte]

  let status = blob_to_kzg_commitment(ctx, commitment, blob[])
  stdout.write "[" & $status & "]\n"

  if status == cttEthKzg_Success:
    parseAssign(testVector, expectedCommit, BYTES_PER_COMMITMENT, testVector["output"].content)
    doAssert bool(commitment == expectedCommit[]), block:
      "\ncommitment: " & commitment.toHex() &
      "\nexpected:   " & expectedCommit[].toHex() & "\n"
  else:
    doAssert testVector["output"].content == "null"

TestVectorsDir.testGen(compute_kzg_proof, "kzg-mainnet", testVector):
  parseAssign(testVector, blob, BYTES_PER_BLOB, testVector["input"]["blob"].content)
  parseAssign(testVector, z, BYTES_PER_FIELD_ELEMENT, testVector["input"]["z"].content)

  var proof: array[BYTES_PER_PROOF, byte]
  var y: array[BYTES_PER_FIELD_ELEMENT, byte]

  let status = compute_kzg_proof(ctx, proof, y, blob[], z[])
  stdout.write "[" & $status & "]\n"

  if status == cttEthKzg_Success:
    parseAssign(testVector, expectedProof, BYTES_PER_PROOF, testVector["output"][0].content)
    parseAssign(testVector, expectedEvalAtChallenge, BYTES_PER_FIELD_ELEMENT, testVector["output"][1].content)

    doAssert bool(proof == expectedProof[]), block:
      "\nproof:    " & proof.toHex() &
      "\nexpected: " & expectedProof[].toHex() & "\n"
    doAssert bool(y == expectedEvalAtChallenge[]), block:
      "\ny (= p(z)): " & y.toHex() &
      "\nexpected:   " & expectedEvalAtChallenge[].toHex() & "\n"
  else:
    doAssert testVector["output"].content == "null"

TestVectorsDir.testGen(verify_kzg_proof, "kzg-mainnet", testVector):
  parseAssign(testVector, commitment, BYTES_PER_COMMITMENT, testVector["input"]["commitment"].content)
  parseAssign(testVector, z,          BYTES_PER_FIELD_ELEMENT, testVector["input"]["z"].content)
  parseAssign(testVector, y,          BYTES_PER_FIELD_ELEMENT, testVector["input"]["y"].content)
  parseAssign(testVector, proof,      BYTES_PER_PROOF, testVector["input"]["proof"].content)

  let status = verify_kzg_proof(ctx, commitment[], z[], y[], proof[])
  stdout.write "[" & $status & "]\n"

  if status == cttEthKzg_Success:
    doAssert testVector["output"].content == "true"
  elif status == cttEthKzg_VerificationFailure:
    doAssert testVector["output"].content == "false"
  else:
    doAssert testVector["output"].content == "null"

TestVectorsDir.testGen(compute_blob_kzg_proof, "kzg-mainnet", testVector):
  parseAssign(testVector, blob,  BYTES_PER_BLOB, testVector["input"]["blob"].content)
  parseAssign(testVector, commitment, BYTES_PER_COMMITMENT, testVector["input"]["commitment"].content)

  var proof: array[BYTES_PER_PROOF, byte]

  let status = compute_blob_kzg_proof(ctx, proof, blob[], commitment[])
  stdout.write "[" & $status & "]\n"

  if status == cttEthKzg_Success:
    parseAssign(testVector, expectedProof, BYTES_PER_PROOF, testVector["output"].content)

    doAssert bool(proof == expectedProof[]), block:
      "\nproof:    " & proof.toHex() &
      "\nexpected: " & expectedProof[].toHex() & "\n"
  else:
    doAssert testVector["output"].content == "null"

TestVectorsDir.testGen(verify_blob_kzg_proof, "kzg-mainnet", testVector):
  parseAssign(testVector, blob,  BYTES_PER_BLOB, testVector["input"]["blob"].content)
  parseAssign(testVector, commitment, BYTES_PER_COMMITMENT, testVector["input"]["commitment"].content)
  parseAssign(testVector, proof,      BYTES_PER_PROOF, testVector["input"]["proof"].content)

  let status = verify_blob_kzg_proof(ctx, blob[], commitment[], proof[])
  stdout.write "[" & $status & "]\n"

  if status == cttEthKzg_Success:
    doAssert testVector["output"].content == "true"
  elif status == cttEthKzg_VerificationFailure:
    doAssert testVector["output"].content == "false"
  else:
    doAssert testVector["output"].content == "null"

TestVectorsDir.testGen(verify_blob_kzg_proof_batch, "kzg-mainnet", testVector):
  parseAssignList(testVector, blobs,  BYTES_PER_BLOB, testVector["input"]["blobs"])
  parseAssignList(testVector, commitments, BYTES_PER_COMMITMENT, testVector["input"]["commitments"])
  parseAssignList(testVector, proofs,      BYTES_PER_PROOF, testVector["input"]["proofs"])

  if blobs.len != commitments.len:
    stdout.write "[ Length mismatch between blobs and commitments ]\n"
    doAssert testVector["output"].content == "null"
    return
  if blobs.len != proofs.len:
    stdout.write "[ Length mismatch between blobs and proofs ]\n"
    doAssert testVector["output"].content == "null"
    return

  # For reproducibility/debugging we don't use the CSPRNG here
  var randomBlinding {.noInit.}: array[32, byte]
  sha256.hash(randomBlinding, "The wizard quickly jinxed the gnomes before they vaporized.")

  template asUnchecked[T](a: openArray[T]): ptr UncheckedArray[T] =
    if a.len > 0:
      cast[ptr UncheckedArray[T]](a[0].unsafeAddr)
    else:
      nil

  # All-zero bytes select the Fiat-Shamir fallback for the blinding factor
  let noRandomness = default(array[32, byte])

  for secureRandomBytes in [randomBlinding, noRandomness]:
    let status = verify_blob_kzg_proof_batch(
                   ctx,
                   blobs.asUnchecked(),
                   commitments.asUnchecked(),
                   proofs.asUnchecked(),
                   blobs.len,
                   secureRandomBytes)
    stdout.write "[" & $status & "]\n"

    if status == cttEthKzg_Success:
      doAssert testVector["output"].content == "true"
    elif status == cttEthKzg_VerificationFailure:
      doAssert testVector["output"].content == "false"
    else:
      doAssert testVector["output"].content == "null"

proc test_batch_blinding_factor_fiat_shamir() =
  ## The fallback blinding factor must follow the transcript of verify_kzg_proof_batch:
  ## RANDOM_CHALLENGE_KZG_BATCH_DOMAIN || degree || n || (commitment || z || y || proof)*
  ## https://github.com/ethereum/consensus-specs/blob/v1.6.1/specs/deneb/polynomial-commitments.md#verify_kzg_proof_batch
  ## The expected value is computed independently with Python's hashlib.
  const n = 2
  var commitments: array[n, array[BYTES_PER_COMMITMENT, byte]]
  var proofs: array[n, array[BYTES_PER_PROOF, byte]]
  var zs: array[n, Fr[BLS12_381]]
  var ys: array[n, Fr[BLS12_381].getBigInt()]
  for i in 0 ..< n:
    for j in 0 ..< BYTES_PER_COMMITMENT:
      commitments[i][j] = byte(0x10 + i)
    for j in 0 ..< BYTES_PER_PROOF:
      proofs[i][j] = byte(0x20 + i)
    zs[i].fromUint(uint64(i + 1))
    ys[i].fromUint(uint64(100 + i))

  var r {.noInit.}: Fr[BLS12_381]
  r.batchBlindingFactorFiatShamir(
    cast[ptr UncheckedArray[array[BYTES_PER_COMMITMENT, byte]]](commitments[0].addr),
    cast[ptr UncheckedArray[Fr[BLS12_381]]](zs[0].addr),
    cast[ptr UncheckedArray[Fr[BLS12_381].getBigInt()]](ys[0].addr),
    cast[ptr UncheckedArray[array[BYTES_PER_PROOF, byte]]](proofs[0].addr),
    n)

  let expected = Fr[BLS12_381].fromHex("0x2553bbfb4cc0b55a9ab92c50970c656b54c13a2b61980f7365f7e153e8f5637f")
  doAssert bool(r == expected), block:
    "\nr:        " & r.toHex() &
    "\nexpected: " & expected.toHex() & "\n"

block:
  suite "Ethereum Deneb Hardfork / EIP-4844 / Proto-Danksharding / KZG Polynomial Commitments":
    let ctx = getTrustedSetup()

    test "blob_to_kzg_commitment(dst: var array[BYTES_PER_COMMITMENT, byte], blob: ptr array[4096, byte])":
      ctx.test_blob_to_kzg_commitment()

    test "compute_kzg_proof(proof: var array[BYTES_PER_PROOF, byte], y: var array[32, byte], blob: ptr array[4096, byte], z: array[32, byte])":
      ctx.test_compute_kzg_proof()

    test "verify_kzg_proof(commitment: array[BYTES_PER_COMMITMENT, byte], z, y: array[32, byte], proof: array[BYTES_PER_PROOF, byte]) -> bool":
      ctx.test_verify_kzg_proof()

    test "compute_blob_kzg_proof(proof: var array[BYTES_PER_PROOF, byte], blob: ptr array[4096, byte], commitment: array[BYTES_PER_COMMITMENT, byte])":
      ctx.test_compute_blob_kzg_proof()

    test "verify_blob_kzg_proof(blob: ptr array[4096, byte], commitment: array[BYTES_PER_COMMITMENT, byte], proof: array[BYTES_PER_PROOF, byte])":
      ctx.test_verify_blob_kzg_proof()

    test "verify_blob_kzg_proof_batch(blobs: ptr UncheckedArray[array[4096, byte]], commitments: ptr UncheckedArray[array[BYTES_PER_COMMITMENT, byte]], proofs: ptr UncheckedArray[array[BYTES_PER_PROOF, byte]], n: int, secureRandomBytes: array[32, byte])":
      ctx.test_verify_blob_kzg_proof_batch()

    test "verify_blob_kzg_proof_batch: the Fiat-Shamir fallback blinding factor binds the whole batch":
      test_batch_blinding_factor_fiat_shamir()

    ctx.delete()
