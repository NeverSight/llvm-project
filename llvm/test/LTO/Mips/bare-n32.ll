; REQUIRES: mips-registered-target
; RUN: llvm-as %s -o %t.full.bc
; RUN: llvm-lto2 run %t.full.bc -r %t.full.bc,entry,plx -o %t.full
; RUN: llvm-readobj -h %t.full.0 | FileCheck %s --check-prefixes=N32,BE
; RUN: sed -e s/mips64-/mips64el-/ -e s/E-m:e/e-m:e/ %s | opt -module-summary -o %t.thin.bc
; RUN: llvm-lto2 run %t.thin.bc -r %t.thin.bc,entry,plx -o %t.thin
; RUN: llvm-readobj -h %t.thin.1 | FileCheck %s --check-prefixes=N32,LE

; This is the IR target emitted by Clang for a freestanding n32 program.
; llvm-lto2 negotiates the ABI without an ELF linker emulation.
; N32: Class: 32-bit
; BE: DataEncoding: BigEndian
; LE: DataEncoding: LittleEndian
; N32: Machine: EM_MIPS
; N32: EF_MIPS_ABI2
target datalayout = "E-m:e-p:32:32-Fi8-i8:8:32-i16:16:32-i64:64-i128:128-n32:64-S128"
target triple = "mips64-unknown-none-elf"

define i32 @entry(ptr %p) {
  %word = load i32, ptr %p, align 4
  ret i32 %word
}
