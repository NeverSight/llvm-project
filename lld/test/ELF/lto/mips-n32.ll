; REQUIRES: mips
; RUN: split-file %s %t
; RUN: llvm-as %t/be.ll -o %t/be.bc
; RUN: opt -module-summary %t/le.ll -o %t/le.bc
;
;; Infer the ELF class and ABI from bitcode alone, including ThinLTO and musl.
; RUN: ld.lld -e entry %t/be.bc -o %t/be
; RUN: llvm-readobj -h %t/be | FileCheck %s --check-prefixes=CHECK,BE
; RUN: ld.lld -e entry %t/le.bc -o %t/le
; RUN: llvm-readobj -h %t/le | FileCheck %s --check-prefixes=CHECK,LE
;
;; A native n32 object may precede a lazy bitcode definition.
; RUN: echo ".word entry" | llvm-mc -triple=mips64el -mcpu=mips64r2 -target-abi=n32 -filetype=obj -o %t/ref.o
; RUN: ld.lld -m elf32ltsmipn32 -e entry %t/ref.o --start-lib %t/le.bc --end-lib -o %t/mixed
; RUN: llvm-readobj -h %t/mixed | FileCheck %s --check-prefixes=CHECK,LE
;
;; o32 shares the ELF class and n64 shares the register width with n32.
; RUN: not ld.lld -m elf32btsmip -e entry %t/be.bc -o %t/bad 2>&1 | FileCheck %s --check-prefix=O32
; RUN: not ld.lld -m elf64ltsmip -e entry %t/le.bc -o %t/bad 2>&1 | FileCheck %s --check-prefix=N64
; O32: be.bc is incompatible with elf32btsmip
; N64: le.bc is incompatible with elf64ltsmip
;
; CHECK: Class: 32-bit
; BE:    DataEncoding: BigEndian
; LE:    DataEncoding: LittleEndian
; CHECK: Machine: EM_MIPS
; CHECK: EF_MIPS_ABI2

;--- be.ll
target datalayout = "E-m:e-p:32:32-Fi8-i8:8:32-i16:16:32-i64:64-i128:128-n32:64-S128"
target triple = "mips64-unknown-linux-gnuabin32"

define i32 @entry(i32 %x) {
  ret i32 %x
}

;--- le.ll
target datalayout = "e-m:e-p:32:32-Fi8-i8:8:32-i16:16:32-i64:64-i128:128-n32:64-S128"
target triple = "mips64el-unknown-linux-muslabin32"

define i32 @entry(i32 %x) {
  ret i32 %x
}
