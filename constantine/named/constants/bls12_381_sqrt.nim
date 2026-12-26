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
  # Addition chain for (p - 3) / 4: 415 operations (368 squarings, 47 multiplications)
  # Source: https://github.com/verifyhash/addition-chains (v1.0.0, doi:10.5281/zenodo.25173360, MIT)
  var
    t1 {.noInit.}: Fp[BLS12_381]
    t2 {.noInit.}: Fp[BLS12_381]
    t3 {.noInit.}: Fp[BLS12_381]
    t4 {.noInit.}: Fp[BLS12_381]
    t5 {.noInit.}: Fp[BLS12_381]
    t6 {.noInit.}: Fp[BLS12_381]

  t1.square_repeated(a, 2)
  t2.square(t1)
  t2 *= a
  t1 *= t2
  t3.square_repeated(t1, 2)
  t3 *= t2
  t2 *= t3
  t2.square_repeated(2)
  t3 *= t2
  t2.square_repeated(16)
  t2 *= t3
  t2.square_repeated(10)
  t2 *= t3
  t2.square_repeated(10)
  t2 *= t3
  t2.square_repeated(5)
  t1 *= t2
  t1.square_repeated(10)
  t3 *= t1
  t3.square()
  t1.square(t3)
  t1 *= a
  t2.square(t1)
  t2 *= a
  t4.square_repeated(t2, 10)
  t5.square_repeated(t4, 2)
  t4 *= t5
  t5 *= t4
  t5.square()
  t4 *= t5
  t5 *= t4
  t2 *= t5
  t4 *= t2
  t2 *= t4
  t2.square_repeated(47)
  t4 *= t2
  t2.square_repeated(t4, 2)
  t2 *= t4
  t5.square_repeated(t2, 3)
  t6.square(t5)
  t2 *= t6
  t6.square(t2)
  t5 *= t6
  t2 *= t6
  t5.square_repeated(8)
  t4 *= t5
  t4.square_repeated(40)
  t4 *= t2
  t4.square_repeated(8)
  t2 *= t4
  t4.square_repeated(t2, 10)
  t5.square_repeated(t4, 2)
  t4 *= t5
  t5 *= t4
  t5.square()
  t4 *= t5
  t5 *= t4
  t2 *= t5
  t4 *= t2
  t2 *= t4
  t2.square_repeated(47)
  t4 *= t2
  t2.square_repeated(t4, 2)
  t2 *= t4
  t2.square_repeated(2)
  t2 *= t4
  t5.square_repeated(t2, 2)
  t2 *= t5
  t2.square_repeated(9)
  t2 *= t4
  t2.square_repeated(32)
  t4 *= t2
  t4.square_repeated(15)
  t1 *= t4
  t2.square_repeated(t1, 2)
  t2 *= t1
  t2.square_repeated(2)
  t2 *= t1
  t4.square_repeated(t2, 2)
  t2 *= t4
  t2.square_repeated(9)
  t2 *= t1
  t2.square_repeated(32)
  t1 *= t2
  t1.square_repeated(15)
  r.prod(t3, t1)
