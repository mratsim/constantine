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
#           Specialized invsqrt for BW6-761
#
# ############################################################

func invsqrt_addchain*(r: var Fp[BW6_761], a: Fp[BW6_761]) {.addchain.} =
  # Addition chain for (p - 3) / 4: 865 operations (756 squarings, 109 multiplications)
  # Source: https://github.com/verifyhash/bw6-761-addition-chains (doi:10.5281/zenodo.25050180)
  var
    t1  {.noInit.}: Fp[BW6_761]
    t2  {.noInit.}: Fp[BW6_761]
    t3  {.noInit.}: Fp[BW6_761]
    t4  {.noInit.}: Fp[BW6_761]
    t5  {.noInit.}: Fp[BW6_761]
    t6  {.noInit.}: Fp[BW6_761]
    t7  {.noInit.}: Fp[BW6_761]
    t8  {.noInit.}: Fp[BW6_761]
    t9  {.noInit.}: Fp[BW6_761]
    t10 {.noInit.}: Fp[BW6_761]
    t11 {.noInit.}: Fp[BW6_761]
    t12 {.noInit.}: Fp[BW6_761]
    t13 {.noInit.}: Fp[BW6_761]
    t14 {.noInit.}: Fp[BW6_761]
    t15 {.noInit.}: Fp[BW6_761]
    t16 {.noInit.}: Fp[BW6_761]
    t17 {.noInit.}: Fp[BW6_761]
    t18 {.noInit.}: Fp[BW6_761]
    t19 {.noInit.}: Fp[BW6_761]
    t20 {.noInit.}: Fp[BW6_761]
    t21 {.noInit.}: Fp[BW6_761]
    t22 {.noInit.}: Fp[BW6_761]
    t23 {.noInit.}: Fp[BW6_761]

  t1.square(a)
  t2.prod(a, t1)
  t3.square(t1)
  t4.square(t3)
  t5.prod(t4, t2)
  t6.prod(t4, t5)
  t7.square(t6)
  t8.prod(t6, t7)
  t9.prod(t3, t8)
  t10.prod(t4, t8)
  t11.prod(t10, t4)
  t12.square(t11)
  t13.prod(t5, t12)
  t14.prod(t4, t13)
  t15.square(t14)
  t15 *= t13
  t16.prod(t1, t15)
  t17.square(t16)
  t17 *= t14
  t18.prod(t16, t12)
  t19.prod(t13, t1)
  t20.prod(t14, t4)
  t21.square(t17)
  t22.prod(t9, t21)
  t23.square(t8)
  t23 *= a
  # Precomputation: 9 squarings, 17 multiplications (26 operations)

  let a = a # Allow aliasing between r and a

  r.square_repeated(t21, 2)
  r *= t14
  r.square_repeated(17)
  r *= t22
  r.square_repeated(3)
  r *= t19
  r.square_repeated(14)
  r *= t15
  r.square_repeated(13)
  r *= t20
  r.square_repeated(5)
  r *= t2
  r.square_repeated(10)
  r *= t9
  r.square_repeated(7)
  r *= t14
  r.square_repeated(21)
  r *= t18
  r.square_repeated(6)
  r *= t19
  r.square_repeated(6)
  r *= t8
  r.square_repeated(9)
  r *= t15
  r.square_repeated(4)
  r *= t11
  r.square_repeated(10)
  r *= t11
  r.square_repeated(3)
  r *= t18
  r.square_repeated(9)
  r *= t6
  r.square_repeated(3)
  r *= t9
  r.square_repeated(13)
  r *= t23
  r.square_repeated(7)
  r *= t19
  r.square_repeated(4)
  r *= t13
  r.square_repeated(4)
  r *= a
  r.square_repeated(12)
  r *= t14
  r.square_repeated(10)
  r *= t6
  r.square_repeated(8)
  r *= t20
  r.square_repeated(6)
  r *= t19
  r.square_repeated(10)
  r *= t2
  r.square_repeated(9)
  r *= t18
  r.square_repeated(6)
  r *= t8
  r.square_repeated(9)
  r *= t5
  r.square_repeated(7)
  r *= t8
  r.square_repeated(7)
  r *= t17
  r.square_repeated(8)
  r *= t11
  r.square_repeated(6)
  r *= t19
  r.square_repeated(3)
  r *= t15
  r.square_repeated(9)
  r *= t22
  r.square_repeated(11)
  r *= t22
  r.square_repeated(5)
  r *= t15
  r.square_repeated(5)
  r *= t8
  r.square_repeated(15)
  r *= t15
  r.square_repeated(9)
  r *= t13
  r.square_repeated(2)
  r *= t23
  r.square_repeated(5)
  r *= t19
  r.square_repeated(12)
  r *= t22
  r.square_repeated(6)
  r *= t19
  r.square_repeated(3)
  r *= t11
  r.square_repeated(4)
  r *= t6
  r.square_repeated(12)
  r *= t8
  r.square_repeated(5)
  r *= t16
  r.square_repeated(4)
  r *= t10
  r.square_repeated(8)
  r *= t8
  r.square_repeated(5)
  r *= a
  r.square_repeated(6)
  r *= t20
  r.square_repeated(14)
  r *= t17
  r.square_repeated(4)
  r *= t17
  r.square_repeated(6)
  r *= t8
  r.square_repeated(4)
  r *= t11
  r.square_repeated(7)
  r *= t2
  r.square_repeated(11)
  r *= t17
  r.square_repeated(10)
  r *= t14
  r.square_repeated(2)
  r *= t13
  r.square_repeated(4)
  r *= t15
  r.square_repeated(9)
  r *= t8
  r.square_repeated(9)
  r *= t15
  r.square_repeated(7)
  r *= t18
  r.square_repeated(9)
  r *= t22
  r.square_repeated(5)
  r *= t23
  r.square_repeated(13)
  r *= t18
  r.square_repeated(4)
  r *= t2
  r.square_repeated(4)
  r *= t22
  r.square_repeated(11)
  r *= t11
  r.square_repeated(6)
  r *= t23
  r.square_repeated(11)
  r *= t16
  r.square_repeated(7)
  r *= t19
  r.square_repeated(10)
  r *= t5
  r.square_repeated(6)
  r *= a
  r.square_repeated(8)
  r *= t19
  r.square_repeated(11)
  r *= t20
  r.square_repeated(8)
  r *= t16
  r.square_repeated(8)
  r *= t16
  r.square_repeated(6)
  r *= t16
  r.square_repeated(9)
  r *= t6
  r.square_repeated(7)
  r *= t17
  r.square_repeated(8)
  r *= t18
  r.square_repeated(2)
  r *= t14
  r.square_repeated(8)
  r *= t9
  r.square_repeated(7)
  r *= t14
  r.square_repeated(5)
  r *= t15
  r.square_repeated(27)
  r *= t10
  r.square_repeated(7)
  r *= t9
  r.square_repeated(10)
  r *= t13
  r.square_repeated(41)
  r *= a
  r.square_repeated(4)
  r *= a
  r.square()
