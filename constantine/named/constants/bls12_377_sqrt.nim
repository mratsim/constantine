# Constantine
# Copyright (c) 2018-2019    Status Research & Development GmbH
# Copyright (c) 2020-Present Mamy André-Ratsimbazafy
# Licensed and distributed under either of
#   * MIT license (license terms in the root directory or at http://opensource.org/licenses/MIT).
#   * Apache v2 license (license terms in the root directory or at http://www.apache.org/licenses/LICENSE-2.0).
# at your option. This file may not be copied, modified, or distributed except according to those terms.

import
  constantine/named/algebras,
  constantine/math/io/[io_bigints, io_fields],
  constantine/math/arithmetic/finite_fields

const
  # with e = 2adicity
  # p == s * 2^e + 1
  # root_of_unity = smallest_quadratic_nonresidue^s
  # exponent = (p-1-2^e)/2^e / 2
  BLS12_377_TonelliShanks_exponent* = BigInt[330].fromHex"0x35c748c2f8a21d58c760b80d94292763445b3e601ea271e3de6c45f741290002e16ba88600000010a11"
  BLS12_377_TonelliShanks_twoAdicity* = 46
  BLS12_377_TonelliShanks_root_of_unity* = Fp[BLS12_377].fromHex"0x382d3d99cdbc5d8fe9dee6aa914b0ad14fcaca7022110ec6eaa2bc56228ac41ea03d28cc795186ba6b5ef26b00bbe8"

# ############################################################
#
#       Specialized Tonelli-Shanks for BLS12-377
#
# ############################################################

func precompute_tonelli_shanks_addchain*(
       r: var Fp[BLS12_377],
       a: Fp[BLS12_377]) {.addchain.} =
  ## Does a^BLS12_377_TonelliShanks_exponent
  ## via an addition-chain

  # Addition chain for (p - 1 - 2^46) / 2^47: 377 operations (328 squarings, 49 multiplications)
  # Source: https://github.com/verifyhash/bls12-377-addition-chains (doi:10.5281/zenodo.25050178)
  var
    t1  {.noInit.}: Fp[BLS12_377]
    t2  {.noInit.}: Fp[BLS12_377]
    t3  {.noInit.}: Fp[BLS12_377]
    t4  {.noInit.}: Fp[BLS12_377]
    t5  {.noInit.}: Fp[BLS12_377]
    t6  {.noInit.}: Fp[BLS12_377]
    t7  {.noInit.}: Fp[BLS12_377]
    t8  {.noInit.}: Fp[BLS12_377]
    t9  {.noInit.}: Fp[BLS12_377]
    t10 {.noInit.}: Fp[BLS12_377]
    t11 {.noInit.}: Fp[BLS12_377]
    t12 {.noInit.}: Fp[BLS12_377]
    t13 {.noInit.}: Fp[BLS12_377]
    t14 {.noInit.}: Fp[BLS12_377]

  t1.square(a)
  t2.square_repeated(t1, 2)
  t2 *= t1
  t3.prod(a, t2)
  t4.prod(t3, a)
  t5.prod(t4, t3)
  t6.prod(t4, t5)
  t7.square(t6)
  t8.prod(t7, t5)
  t9.square(t8)
  t9 *= t5
  t10.square_repeated(t9, 2)
  t10 *= t5
  t11.prod(t10, t2)
  t12.prod(t7, t10)
  t13.prod(t12, t2)
  t14.square(t11)
  t14 *= t11
  # Precomputation: 8 squarings, 12 multiplications (20 operations)

  let a = a # Allow aliasing between r and a

  r.square_repeated(t10, 6)
  r *= t8
  r.square_repeated(8)
  r *= t6
  r.square_repeated(9)
  r *= t5
  r.square_repeated(5)
  r *= t5
  r.square_repeated(7)
  r *= t9
  r.square_repeated(14)
  r *= t13
  r.square_repeated(9)
  r *= t5
  r.square_repeated(5)
  r *= t10
  r.square_repeated(10)
  r *= t5
  r.square_repeated(17)
  r *= t11
  r.square_repeated(16)
  r *= t14
  r.square_repeated(5)
  r *= t10
  r.square_repeated(11)
  r *= t9
  r.square_repeated(5)
  r *= a
  r.square_repeated(9)
  r *= t13
  r.square_repeated(4)
  r *= t6
  r.square_repeated(3)
  r *= t10
  r.square_repeated(9)
  r *= a
  r.square_repeated(4)
  r *= t3
  r.square_repeated(8)
  r *= t12
  r.square_repeated(6)
  r *= t3
  r.square_repeated(5)
  r *= t14
  r.square_repeated(13)
  r *= t12
  r.square_repeated(4)
  r *= t12
  r.square_repeated(4)
  r *= t10
  r.square_repeated(11)
  r *= t14
  r.square_repeated(7)
  r *= t8
  r.square_repeated(11)
  r *= t3
  r.square_repeated(3)
  r *= t9
  r.square_repeated(19)
  r *= t5
  r.square_repeated(6)
  r *= a
  r.square_repeated(9)
  r *= t13
  r.square_repeated(8)
  r *= t12
  r.square_repeated(5)
  r *= t6
  r.square_repeated(29)
  r *= a
  r.square_repeated(15)
  r *= t10
  r.square()
  r *= t10
