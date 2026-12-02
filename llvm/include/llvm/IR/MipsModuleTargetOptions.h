//===- MipsModuleTargetOptions.h - MIPS translation unit options -*- C++
//-*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_IR_MIPSMODULETARGETOPTIONS_H
#define LLVM_IR_MIPSMODULETARGETOPTIONS_H

#include "llvm/ADT/StringRef.h"
#include "llvm/IR/Constants.h"
#include "llvm/IR/Function.h"
#include "llvm/IR/Metadata.h"
#include "llvm/IR/Module.h"
#include <optional>

namespace llvm {

/// Options used by the MIPS assembly printer for one separately compiled
/// module. Keep each distinct input's options until regular LTO emits ELF.
/// Individual functions may legitimately use different instruction features.
struct MipsModuleTargetOptions {
  static constexpr StringLiteral Flag = "mips-elf-input-options";

  StringRef CPU;
  StringRef Features;
  bool SoftFloat = false;

  static MipsModuleTargetOptions get(const Module &M) {
    if (M.empty())
      return {};
    const Function &F = *M.begin();
    MipsModuleTargetOptions Options;
    if (F.hasFnAttribute("target-features")) {
      Options.Features = F.getFnAttribute("target-features").getValueAsString();
      if (F.hasFnAttribute("target-cpu"))
        Options.CPU = F.getFnAttribute("target-cpu").getValueAsString();
    }
    Options.SoftFloat = F.getFnAttribute("use-soft-float").getValueAsBool();
    return Options;
  }

  MDNode *asMetadata(LLVMContext &Ctx) const {
    return MDTuple::get(
        Ctx, {MDString::get(Ctx, CPU), MDString::get(Ctx, Features),
              ConstantAsMetadata::get(ConstantInt::getBool(Ctx, SoftFloat))});
  }

  static std::optional<MipsModuleTargetOptions> fromMetadata(Metadata *MD) {
    auto *Node = dyn_cast_or_null<MDNode>(MD);
    if (!Node || Node->getNumOperands() != 3)
      return std::nullopt;
    auto *CPU = dyn_cast_or_null<MDString>(Node->getOperand(0));
    auto *FS = dyn_cast_or_null<MDString>(Node->getOperand(1));
    auto *Soft = mdconst::dyn_extract_or_null<ConstantInt>(Node->getOperand(2));
    if (!CPU || !FS || !Soft || !Soft->getType()->isIntegerTy(1))
      return std::nullopt;
    return MipsModuleTargetOptions{CPU->getString(), FS->getString(),
                                   Soft->isOne()};
  }
};

} // namespace llvm

#endif
