# Constantine
# Copyright (c) 2018-2019    Status Research & Development GmbH
# Copyright (c) 2020-Present Mamy André-Ratsimbazafy
# Licensed and distributed under either of
#   * MIT license (license terms in the root directory or at http://opensource.org/licenses/MIT).
#   * Apache v2 license (license terms in the root directory or at http://www.apache.org/licenses/LICENSE-2.0).
# at your option. This file may not be copied, modified, or distributed except according to those terms.

# ############################################################
#
#                    ARM64 CPU detection
#
# ############################################################

# ARM64 has no equivalent of x86's CPUID brand string:
# the CPU name comes from the operating system.

when defined(macosx):
  # Apple silicon
  # ----------------------------------------------------------------------
  #
  # macOS names the chip, for example "Apple M4 Pro", whatever its generation,
  # and, since macOS 12, describes each kind of core as a "performance level":
  # level 0 for the performance cores, level 1 for the efficiency cores.

  proc sysctlbyname(name: cstring, oldp: pointer, oldlenp: var csize_t,
                    newp: pointer, newlen: csize_t): cint {.sideeffect, importc, header: "<sys/sysctl.h>", noconv.}

  proc sysctlString(name: string): string =
    ## The string `sysctl` entry `name`, or "" if there is none
    var size: csize_t
    if sysctlbyname(name, nil, size, nil, 0) != 0 or size == 0:
      return ""
    result = newString(int size)
    if sysctlbyname(name, result[0].addr, size, nil, 0) != 0:
      return ""
    result.setLen(int(size) - 1) # `size` counts the terminator

  proc sysctlInt(name: string): int =
    ## The integer `sysctl` entry `name`, or -1 if there is none
    var r: cint
    var size = csize_t sizeof(r)
    if sysctlbyname(name, r.addr, size, nil, 0) != 0:
      return -1
    return int r

  proc cpuName_arm64*(): string =
    ## The chip and its cores, for example
    ## "Apple M4 Pro (10 Performance + 4 Efficiency cores)"
    result = sysctlString("machdep.cpu.brand_string")
    if result.len == 0:
      result = "(unknown Apple CPU)"

    var cores = ""
    for level in 0 ..< sysctlInt("hw.nperflevels"):
      let count = sysctlInt("hw.perflevel" & $level & ".physicalcpu")
      let kind = sysctlString("hw.perflevel" & $level & ".name")
      if count <= 0 or kind.len == 0:
        return # Incomplete: the name alone
      if cores.len > 0:
        cores.add " + "
      cores.add $count & " " & kind
    if cores.len > 0:
      result.add " (" & cores & " cores)"
