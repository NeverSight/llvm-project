//===- main.cpp - Installed x64 intrinsic code generation test ------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "llvm/ADT/SmallString.h"
#include "llvm/ADT/StringExtras.h"
#include "llvm/AsmParser/Parser.h"
#include "llvm/IR/Intrinsics.h"
#include "llvm/IR/LLVMContext.h"
#include "llvm/IR/LegacyPassManager.h"
#include "llvm/IR/Module.h"
#include "llvm/IR/Verifier.h"
#include "llvm/MC/TargetRegistry.h"
#include "llvm/Object/ObjectFile.h"
#include "llvm/Support/SourceMgr.h"
#include "llvm/Support/TargetSelect.h"
#include "llvm/Target/TargetMachine.h"
#include <memory>
#include <utility>

using namespace llvm;

static bool emit(TargetMachine &TM, StringRef Path, CodeGenFileType Type,
                 SmallVectorImpl<char> &Output) {
  LLVMContext Context;
  SMDiagnostic Diagnostic;
  auto M = parseAssemblyFile(Path, Diagnostic, Context);
  if (!M) {
    Diagnostic.print("neverd-x86-smoke", errs());
    return false;
  }
  M->setTargetTriple(TM.getTargetTriple());
  M->setDataLayout(TM.createDataLayout());
  if (verifyModule(*M, &errs()))
    return false;
  raw_svector_ostream Stream(Output);
  legacy::PassManager Passes;
  if (TM.addPassesToEmitFile(Passes, Stream, nullptr, Type))
    return false;
  Passes.run(*M);
  return true;
}

static bool checkUD0(StringRef Bytes) {
  ExitOnError Check("neverd-x86-smoke: ");
  auto Object = Check(object::ObjectFile::createObjectFile(
      MemoryBufferRef(Bytes, "x64 UD0 object")));
  static constexpr std::pair<StringLiteral, StringLiteral> Sections[] = {
      {".ud0", "67480FFF8425010280FF"},
      {".partial", "0FFF84254433"},
      {".entry", "666666666666666666666666660FFF"}};
  for (auto [Name, Hex] : Sections) {
    bool Found = false;
    for (const auto &Section : Object->sections()) {
      if (Check(Section.getName()) != Name)
        continue;
      const auto Actual = toHex(Check(Section.getContents()));
      if (Found || Actual != Hex) {
        errs() << Name << ": expected " << Hex << ", found " << Actual << '\n';
        return false;
      }
      Found = true;
    }
    if (!Found) {
      errs() << "Missing UD0 section " << Name << '\n';
      return false;
    }
  }
  return true;
}

int main(int Argc, char **Argv) {
  if (Argc != 4 || (StringRef(Argv[1]) != "O0" && StringRef(Argv[1]) != "O2"))
    return 2;
  for (StringRef Name : {"llvm.x86.ud0", "llvm.x86.rstorssp.cf",
                         "llvm.x86.clrssbsy.cf", "llvm.x86.saveprevssp.cf"}) {
    if (Intrinsic::lookupIntrinsicID(Name) == Intrinsic::not_intrinsic) {
      errs() << "Installed SDK does not register " << Name << '\n';
      return 1;
    }
  }
  LLVMInitializeX86TargetInfo();
  LLVMInitializeX86Target();
  LLVMInitializeX86TargetMC();
  LLVMInitializeX86AsmPrinter();
  const Triple TT("x86_64-unknown-linux-gnu");
  std::string Error;
  const Target *T = TargetRegistry::lookupTarget(TT, Error);
  if (!T) {
    errs() << Error << '\n';
    return 1;
  }
  const auto Level = StringRef(Argv[1]) == "O0" ? CodeGenOptLevel::None
                                                : CodeGenOptLevel::Default;
  std::unique_ptr<TargetMachine> TM(
      T->createTargetMachine(TT, "generic", "+shstk", TargetOptions(),
                             Reloc::Static, std::nullopt, Level));
  SmallString<1024> Object, Assembly;
  if (!TM || !emit(*TM, Argv[2], CodeGenFileType::ObjectFile, Object) ||
      !checkUD0(Object) ||
      !emit(*TM, Argv[3], CodeGenFileType::AssemblyFile, Assembly))
    return 1;
  // RSTORSSP and CLRSSBSY produce CF. SAVEPREVSSP consumes the supplied CF.
  for (StringRef Pair :
       {"rstorssp\t(%rdi)\n\tsetb\t%al", "clrssbsy\t(%rdi)\n\tsetb\t%al",
        "btl\t$0, %edi\n\tsaveprevssp"}) {
    if (!Assembly.str().contains(Pair)) {
      errs() << "Missing CET carry transfer: " << Pair << '\n' << Assembly;
      return 1;
    }
  }
  return 0;
}
