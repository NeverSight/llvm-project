//===---- Mips16HardFloatInfo.h for Mips16 Hard Float              --------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// This file defines some data structures relevant to the implementation of
// Mips16 hard float.
//
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_LIB_TARGET_MIPS_MIPS16HARDFLOATINFO_H
#define LLVM_LIB_TARGET_MIPS_MIPS16HARDFLOATINFO_H

#include "llvm/ADT/SmallVector.h"

namespace llvm {

class Function;
class MipsSubtarget;

namespace Mips16HardFloatInfo {

// Return types that matter for hard float are:
// float, double, complex float, and complex double
//
enum FPReturnVariant { FRet, DRet, CFRet, CDRet, NoFPRet };

//
// Parameter type that matter are float, (float, float), (float, double),
// double, (double, double), (double, float)
//
enum FPParamVariant { FSig, FFSig, FDSig, DSig, DDSig, DFSig, NoSig };

// Architectural register numbers, shared by the IR stub pass and MC printer.
// A stack transfer moves both consecutive GPRs through one aligned double.
struct FPIntRegMove {
  enum Kind { Word, HighWord, StackDouble };
  unsigned GPR;
  unsigned FPR;
  Kind Transfer = Word;
};

using FPIntRegMoves = SmallVector<FPIntRegMove, 4>;
FPIntRegMoves getFPParamMoves(FPParamVariant PV, const MipsSubtarget &ST);
FPIntRegMoves getFPReturnMoves(FPReturnVariant RV, const MipsSubtarget &ST);

bool needsFPHelperFromSig(const Function &F);

struct FuncSignature {
  FPParamVariant ParamSig;
  FPReturnVariant RetSig;
};

struct FuncNameSignature {
  const char *Name;
  FuncSignature Signature;
};

extern const FuncNameSignature PredefinedFuncs[];

extern FuncSignature const *findFuncSignature(const char *name);
}
}

#endif
