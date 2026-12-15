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

  # Addition chain for (p - 1 - 2^46) / 2^47: 359 operations (327 squarings, 32 multiplications)
  # Source: https://github.com/verifyhash/addition-chains (v1.0.0, doi:10.5281/zenodo.25173360, MIT)
  var
    t1 {.noInit.}: Fp[BLS12_377]
    t2 {.noInit.}: Fp[BLS12_377]
    t3 {.noInit.}: Fp[BLS12_377]
    t4 {.noInit.}: Fp[BLS12_377]
    t5 {.noInit.}: Fp[BLS12_377]

  t1.square_repeated(a, 2)
  t1 *= a
  t1.square()
  t1 *= a
  t2.square_repeated(t1, 7)
  t1 *= t2
  t1.square_repeated(4)
  t2.square(t1)
  t2 *= a
  t1 *= t2
  t3.square(t2)
  t2 *= t3
  t3.square_repeated(t2, 2)
  t3 *= t2
  t3.square()
  t3 *= t2
  t4.square_repeated(t3, 7)
  t3 *= t4
  t3.square_repeated(5)
  t2 *= t3
  t3.square_repeated(t2, 2)
  t3 *= t2
  t3.square()
  t3 *= t2
  t4.square_repeated(t3, 7)
  t3 *= t4
  t3.square_repeated(5)
  t3 *= t2
  t4.square(t3)
  t3 *= t4
  t4.square_repeated(t3, 7)
  t4 *= t3
  t5.square_repeated(t4, 5)
  t4 *= t5
  t4.square_repeated(4)
  t4 *= t3
  t4.square()
  t4 *= t3
  t4.square_repeated(45)
  t3 *= t4
  t3.square()
  t4.square_repeated(t3, 7)
  t4 *= t3
  t5.square_repeated(t4, 5)
  t4 *= t5
  t4.square_repeated(4)
  t4 *= t3
  t4.square()
  t4 *= t3
  t4.square_repeated(46)
  t3 *= t4
  t4.square_repeated(t3, 7)
  t4 *= t3
  t5.square_repeated(t4, 5)
  t4 *= t5
  t4.square_repeated(4)
  t4 *= t3
  t4.square()
  t4 *= t3
  t4.square_repeated(46)
  t3 *= t4
  t3.square_repeated(46)
  t2 *= t3
  t2.square_repeated(45)
  r.prod(t1, t2)
