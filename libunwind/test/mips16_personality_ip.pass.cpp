//===----------------------------------------------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

// REQUIRES: target={{mips(el)?-.*linux.*}}
// UNSUPPORTED: no-exceptions
// ADDITIONAL_COMPILE_FLAGS: -march=mips32r2 -mlong-calls -fno-optimize-sibling-calls

#undef NDEBUG
#include <assert.h>
#include <stdint.h>
#include <unwind.h>

static int frames, cleanups;

__attribute__((mips16, noinline)) static int compressed();

static _Unwind_Reason_Code inspect(_Unwind_Context *context, void *) {
  uintptr_t function = reinterpret_cast<uintptr_t>(&compressed);
  if (_Unwind_GetRegionStart(context) != (function & ~uintptr_t(1)))
    return _URC_NO_REASON;
  assert(function & 1);
  int before = -1;
  uintptr_t ip = _Unwind_GetIPInfo(context, &before);
  assert(ip == _Unwind_GetIP(context) && !(ip & 1) && before == 0);
  ++frames;
  return _URC_END_OF_STACK;
}

__attribute__((nomips16, noinline)) static void raise() {
  _Unwind_Backtrace(inspect, nullptr);
  throw 37;
}

struct Guard {
  ~Guard() { ++cleanups; }
};

__attribute__((mips16, noinline)) static int compressed() {
  try {
    Guard guard;
    raise();
  } catch (int value) {
    return value;
  }
  return 0;
}

int main(int, char **) {
  assert(compressed() == 37);
  assert(frames == 1 && cleanups == 1);
  return 0;
}
