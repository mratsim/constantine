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
#           Specialized invsqrt for BLS12-381
#
# ############################################################

func invsqrt_addchain*(r: var Fp[BLS12_381], a: Fp[BLS12_381]) {.addchain.} =
  # Addition chain for (p - 3) / 4: 437 operations (375 squarings, 62 multiplications)
  # Source: https://github.com/verifyhash/bls12-381-addition-chains (doi:10.5281/zenodo.25039706)
  var
    t1  {.noInit.}: Fp[BLS12_381]
    t2  {.noInit.}: Fp[BLS12_381]
    t3  {.noInit.}: Fp[BLS12_381]
    t4  {.noInit.}: Fp[BLS12_381]
    t5  {.noInit.}: Fp[BLS12_381]
    t6  {.noInit.}: Fp[BLS12_381]
    t7  {.noInit.}: Fp[BLS12_381]
    t8  {.noInit.}: Fp[BLS12_381]
    t14 {.noInit.}: Fp[BLS12_381]
    t9  {.noInit.}: Fp[BLS12_381]
    t10 {.noInit.}: Fp[BLS12_381]
    t11 {.noInit.}: Fp[BLS12_381]
    t12 {.noInit.}: Fp[BLS12_381]
    t13 {.noInit.}: Fp[BLS12_381]
    t15 {.noInit.}: Fp[BLS12_381]
    t16 {.noInit.}: Fp[BLS12_381]
    t17 {.noInit.}: Fp[BLS12_381]
    t18 {.noInit.}: Fp[BLS12_381]

  t1.square(a)
  t1 *= a
  t2.square(t1)
  t3.prod(a, t2)
  t4.square(t3)
  t5.prod(t3, t4)
  t6.square(t5)
  t7.prod(a, t6)
  t8.prod(t6, t7)
  t14.square(t8)
  t9.prod(t14, t8)
  t10.prod(t2, t9)
  t11.square(t10)
  t11 *= t10
  t12.square(t11)
  t13.square(t12)
  t13 *= t5
  t15.prod(t13, t14)
  t16.prod(t6, t11)
  t17.prod(t1, t14)
  t18.prod(t12, t10)
  # Precomputation: 8 squarings, 13 multiplications (21 operations)

  r.square_repeated(t15, 5)
  r *= t17
  r.square_repeated(6)
  r *= t10
  r.square_repeated(5)
  r *= t8
  r.square_repeated(14)
  r *= t18
  r.square_repeated(6)
  r *= t16
  r.square_repeated(9)
  r *= t13
  r.square_repeated(7)
  r *= t13
  r.square_repeated(4)
  r *= t5
  r.square_repeated(9)
  r *= t9
  r.square_repeated(6)
  r *= t18
  r.square_repeated(9)
  r *= t13
  r.square_repeated(3)
  r *= t13
  r.square_repeated(16)
  r *= t13
  r.square_repeated(4)
  r *= t13
  r.square_repeated(3)
  r *= t13
  r.square_repeated(8)
  r *= t17
  r.square_repeated(10)
  r *= t18
  r.square_repeated(7)
  r *= t8
  r.square_repeated(5)
  r *= t10
  r.square_repeated(7)
  r *= t8
  r.square_repeated(6)
  r *= t11
  r.square_repeated(8)
  r *= t3
  r.square_repeated(6)
  r *= t13
  r.square_repeated(10)
  r *= t15
  r.square_repeated(4)
  r *= t11
  r.square_repeated(11)
  r *= t16
  r.square_repeated(9)
  r *= t10
  r.square_repeated(5)
  r *= t10
  r.square_repeated(10)
  r *= t10
  r.square_repeated(6)
  r *= t17
  r.square_repeated(11)
  r *= t11
  r.square_repeated(11)
  r *= t11
  r.square_repeated(8)
  r *= t11
  r.square_repeated(6)
  r *= t5
  r.square_repeated(9)
  r *= t9
  r.square_repeated(8)
  r *= t9
  r.square_repeated(6)
  r *= t7
  r.square_repeated(8)
  r *= t5
  r.square_repeated(10)
  r *= t9
  r.square_repeated(3)
  r *= t3
  r.square_repeated(8)
  r *= t9
  r.square_repeated(4)
  r *= t3
  r.square_repeated(10)
  r *= t9
  r.square_repeated(9)
  r *= t9
  r.square_repeated(8)
  r *= t9
  r.square_repeated(8)
  r *= t9
  r.square_repeated(8)
  r *= t9
  r.square_repeated(5)
  r *= t5
  r.square_repeated(8)
  r *= t8
  r.square()
