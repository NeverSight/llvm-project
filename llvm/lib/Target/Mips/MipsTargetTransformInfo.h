//===-- MipsTargetTransformInfo.h - Mips specific TTI -----------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_LIB_TARGET_MIPS_MIPSTARGETTRANSFORMINFO_H
#define LLVM_LIB_TARGET_MIPS_MIPSTARGETTRANSFORMINFO_H

#include "MipsTargetMachine.h"
#include "llvm/Analysis/TargetTransformInfo.h"
#include "llvm/CodeGen/BasicTTIImpl.h"

namespace llvm {

// Retain the default cost model used by mixed-mode compilation. The o32
// calling-convention decision also applies when these costs are in use.
class MipsMixedModeTTIImpl final
    : public TargetTransformInfoImplCRTPBase<MipsMixedModeTTIImpl> {
  const MipsTargetMachine &TM;

public:
  MipsMixedModeTTIImpl(const MipsTargetMachine &TM, const Function &F)
      : TargetTransformInfoImplCRTPBase(F.getDataLayout()), TM(TM) {}

  bool useFastCCForInternalCall(Function &F) const override {
    return TM.canUseFastCCForInternalCall(F);
  }
};

class MipsTTIImpl final : public BasicTTIImplBase<MipsTTIImpl> {
  using BaseT = BasicTTIImplBase<MipsTTIImpl>;
  using TTI = TargetTransformInfo;

  friend BaseT;

  const MipsSubtarget *ST;
  const MipsTargetLowering *TLI;

  const MipsSubtarget *getST() const { return ST; }
  const MipsTargetLowering *getTLI() const { return TLI; }

public:
  MipsTTIImpl(const MipsTargetMachine *TM, const Function &F,
              const MipsSubtarget *ST)
      : BaseT(TM, F.getDataLayout()), ST(ST),
        TLI(ST->getTargetLowering()) {}

  bool useFastCCForInternalCall(Function &F) const override {
    const auto &TM =
        static_cast<const MipsTargetMachine &>(TLI->getTargetMachine());
    return TM.canUseFastCCForInternalCall(F);
  }

  bool hasDivRemOp(Type *DataType, bool IsSigned) const override;

  bool isLSRCostLess(const TargetTransformInfo::LSRCost &C1,
                     const TargetTransformInfo::LSRCost &C2) const override;

  InstructionCost getPartialReductionCost(
      unsigned Opcode, Type *InputTypeA, Type *InputTypeB, Type *AccumType,
      ElementCount VF, TTI::PartialReductionExtendKind OpAExtend,
      TTI::PartialReductionExtendKind OpBExtend, std::optional<unsigned> BinOp,
      TTI::TargetCostKind CostKind,
      std::optional<FastMathFlags> FMF) const override {
    return InstructionCost::getInvalid();
  }
};

} // end namespace llvm

#endif
