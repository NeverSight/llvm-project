//===- MipsELFFlags.h - MIPS ELF architecture requirements -------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_BINARYFORMAT_MIPSELFFLAGS_H
#define LLVM_BINARYFORMAT_MIPSELFFLAGS_H

#include "llvm/ADT/StringRef.h"
#include "llvm/Support/Compiler.h"
#include <cstdint>

namespace llvm::ELF {

/// Check EF_MIPS_ARCH and EF_MIPS_MACH requirements against an output ISA.
LLVM_ABI bool mipsArchSupports(uint32_t Available, uint32_t Required);

/// Return whether an ELF floating-point ABI satisfies another input's ABI.
LLVM_ABI bool mipsFpAbiSupports(uint8_t Available, uint8_t Required);
LLVM_ABI StringRef getMipsFpAbiName(uint8_t FpAbi);

} // namespace llvm::ELF

#endif
