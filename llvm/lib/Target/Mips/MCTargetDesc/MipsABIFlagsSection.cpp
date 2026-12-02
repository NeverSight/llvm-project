//===- MipsABIFlagsSection.cpp - Mips ELF ABI Flags Section ---------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "MCTargetDesc/MipsABIFlagsSection.h"
#include "llvm/ADT/StringRef.h"
#include "llvm/BinaryFormat/MipsELFFlags.h"
#include "llvm/MC/MCStreamer.h"
#include "llvm/Support/ErrorHandling.h"
#include "llvm/Support/MipsABIFlags.h"
#include <algorithm>

using namespace llvm;

void MipsABIFlagsSection::mergeISARequirements(const MipsABIFlagsSection &Other) {
  ISALevel = std::max(ISALevel, Other.ISALevel);
  ISARevision = std::max(ISARevision, Other.ISARevision);
  ISAExtension = std::max(ISAExtension, Other.ISAExtension);
  GPRSize = std::max(GPRSize, Other.GPRSize);
  // FPXX advertises 32-bit CPR1 even when the subtarget supports 64-bit FPRs.
  CPR1Size = static_cast<Mips::AFL_REG>(
      std::max(getCPR1SizeValue(), Other.getCPR1SizeValue()));
  CPR2Size = std::max(CPR2Size, Other.CPR2Size);
  ASESet |= Other.ASESet;
  OddSPReg |= Other.OddSPReg;
}

bool MipsABIFlagsSection::mergeFpABI(const MipsABIFlagsSection &Other) {
  uint8_t Current = getFpABIValue();
  uint8_t Incoming = Other.getFpABIValue();
  Mips::AFL_REG Width = static_cast<Mips::AFL_REG>(
      std::max(getCPR1SizeValue(), Other.getCPR1SizeValue()));
  if (ELF::mipsFpAbiSupports(Incoming, Current)) {
    FpABI = Other.FpABI;
    Current = Incoming;
  } else if (!ELF::mipsFpAbiSupports(Current, Incoming)) {
    return false;
  }
  // FPXX may contribute ODDSPREG while the merged ABI remains FP64A.
  if (Current == Mips::Val_GNU_MIPS_ABI_FP_64A)
    FpABI = FpABIKind::S64A;
  CPR1Size = Width;
  OddSPReg |= Other.OddSPReg;
  return true;
}

uint8_t MipsABIFlagsSection::getFpABIValue() const {
  switch (FpABI) {
  case FpABIKind::ANY:
    return Mips::Val_GNU_MIPS_ABI_FP_ANY;
  case FpABIKind::SOFT:
    return Mips::Val_GNU_MIPS_ABI_FP_SOFT;
  case FpABIKind::XX:
    return Mips::Val_GNU_MIPS_ABI_FP_XX;
  case FpABIKind::S64A:
    return Mips::Val_GNU_MIPS_ABI_FP_64A;
  case FpABIKind::S32:
    return Mips::Val_GNU_MIPS_ABI_FP_DOUBLE;
  case FpABIKind::S64:
    if (Is32BitABI)
      return OddSPReg ? Mips::Val_GNU_MIPS_ABI_FP_64
                      : Mips::Val_GNU_MIPS_ABI_FP_64A;
    return Mips::Val_GNU_MIPS_ABI_FP_DOUBLE;
  case FpABIKind::SINGLE:
    return Mips::Val_GNU_MIPS_ABI_FP_SINGLE;
  }

  llvm_unreachable("unexpected fp abi value");
}

StringRef MipsABIFlagsSection::getFpABIString(FpABIKind Value) {
  switch (Value) {
  case FpABIKind::XX:
    return "xx";
  case FpABIKind::S32:
    return "32";
  case FpABIKind::S64:
  case FpABIKind::S64A:
    return "64";
  default:
    llvm_unreachable("unsupported fp abi value");
  }
}

uint8_t MipsABIFlagsSection::getCPR1SizeValue() const {
  if (FpABI == FpABIKind::XX)
    return (uint8_t)Mips::AFL_REG_32;
  return (uint8_t)CPR1Size;
}

namespace llvm {

MCStreamer &operator<<(MCStreamer &OS, MipsABIFlagsSection &ABIFlagsSection) {
  // Write out a Elf_Internal_ABIFlags_v0 struct
  OS.emitIntValue(ABIFlagsSection.getVersionValue(), 2);      // version
  OS.emitIntValue(ABIFlagsSection.getISALevelValue(), 1);     // isa_level
  OS.emitIntValue(ABIFlagsSection.getISARevisionValue(), 1);  // isa_rev
  OS.emitIntValue(ABIFlagsSection.getGPRSizeValue(), 1);      // gpr_size
  OS.emitIntValue(ABIFlagsSection.getCPR1SizeValue(), 1);     // cpr1_size
  OS.emitIntValue(ABIFlagsSection.getCPR2SizeValue(), 1);     // cpr2_size
  OS.emitIntValue(ABIFlagsSection.getFpABIValue(), 1);        // fp_abi
  OS.emitIntValue(ABIFlagsSection.getISAExtensionValue(), 4); // isa_ext
  OS.emitIntValue(ABIFlagsSection.getASESetValue(), 4);       // ases
  OS.emitIntValue(ABIFlagsSection.getFlags1Value(), 4);       // flags1
  OS.emitIntValue(ABIFlagsSection.getFlags2Value(), 4);       // flags2
  return OS;
}

} // end namespace llvm
