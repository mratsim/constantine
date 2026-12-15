# Constantine
# Copyright (c) 2018-2019    Status Research & Development GmbH
# Copyright (c) 2020-Present Mamy André-Ratsimbazafy
# Licensed and distributed under either of
#   * MIT license (license terms in the root directory or at http://opensource.org/licenses/MIT).
#   * Apache v2 license (license terms in the root directory or at http://www.apache.org/licenses/LICENSE-2.0).
# at your option. This file may not be copied, modified, or distributed except according to those terms.

import
  constantine/named/algebras,
  constantine/math/arithmetic/finite_fields

# ############################################################
#
#           Specialized inversion for BN254-Snarks
#
# ############################################################

func invsqrt_addchain*(r: var Fp[BN254_Snarks], a: Fp[BN254_Snarks]) {.addchain.} =
  # Addition chain for (p - 3) / 4: 291 operations (250 squarings, 41 multiplications)
  # Source: https://github.com/verifyhash/bn254-addition-chains (doi:10.5281/zenodo.25039920)
  var
    t1  {.noInit.}: Fp[BN254_Snarks]
    t2  {.noInit.}: Fp[BN254_Snarks]
    t3  {.noInit.}: Fp[BN254_Snarks]
    t4  {.noInit.}: Fp[BN254_Snarks]
    t5  {.noInit.}: Fp[BN254_Snarks]
    t6  {.noInit.}: Fp[BN254_Snarks]
    t7  {.noInit.}: Fp[BN254_Snarks]
    t8  {.noInit.}: Fp[BN254_Snarks]
    t9  {.noInit.}: Fp[BN254_Snarks]
    t10 {.noInit.}: Fp[BN254_Snarks]
    t11 {.noInit.}: Fp[BN254_Snarks]
    t12 {.noInit.}: Fp[BN254_Snarks]
    t13 {.noInit.}: Fp[BN254_Snarks]

  t1.square(a)
  t2.square(t1)
  t3.prod(a, t1)
  t4.prod(t3, t2)
  t5.prod(t1, t4)
  t6.square(t5)
  t7.square(t6)
  t8.prod(t7, t5)
  t9.square_repeated(t8, 6)
  t9 *= a
  t10.prod(t7, t9)
  t11.prod(t10, t2)
  t12.prod(t2, t11)
  t13.prod(t7, t11)
  # Precomputation: 10 squarings, 9 multiplications (19 operations)

  let a = a # Allow aliasing between r and a

  r.square_repeated(t10, 4)
  r *= t9
  r.square_repeated(5)
  r *= t4
  r.square_repeated(5)
  r *= t4
  r.square_repeated(13)
  r *= t5
  r.square()
  r *= t12
  r.square_repeated(9)
  r *= t13
  r.square_repeated(11)
  r *= t5
  r.square_repeated(10)
  r *= a
  r.square()
  r *= t11
  r.square_repeated(9)
  r *= t9
  r.square_repeated(15)
  r *= t12
  r.square_repeated(8)
  r *= t3
  r.square_repeated(10)
  r *= t5
  r.square_repeated(2)
  r *= t4
  r.square_repeated(7)
  r *= t3
  r.square_repeated(10)
  r *= t10
  r.square_repeated(3)
  r *= t4
  r.square_repeated(13)
  r *= t8
  r.square_repeated(6)
  r *= t11
  r.square_repeated(9)
  r *= t8
  r.square_repeated(12)
  r *= t8
  r.square_repeated(4)
  r *= t11
  r.square_repeated(6)
  r *= t5
  r.square_repeated(8)
  r *= t11
  r.square_repeated(6)
  r *= t8
  r.square_repeated(8)
  r *= t9
  r.square_repeated(5)
  r *= t3
  r.square_repeated(17)
  r *= t11
  r.square_repeated(10)
  r *= t13
  r.square_repeated(3)
  r *= t10
  r.square_repeated(6)
  r *= a
  r.square_repeated(4)
  r *= t9
