; RUN: llc  -mtriple=mipsel-- -mattr=mips16 -relocation-model=pic -O3 < %s | FileCheck %s -check-prefix=PIC16
; RUN: llc -mtriple=mips -mcpu=mips32r2 -mattr=+mips16 -relocation-model=pic -filetype=obj < %s | llvm-readobj -r - | FileCheck %s --check-prefix=OBJ
; RUN: llc -mtriple=mipsel -mcpu=mips32r2 -mattr=+mips16 -relocation-model=pic -filetype=obj < %s | llvm-readobj -r - | FileCheck %s --check-prefix=OBJ

; OBJ-DAG: R_MIPS16_TLS_LDM f.i
; OBJ-DAG: R_MIPS16_TLS_DTPREL_HI16 f.i
; OBJ-DAG: R_MIPS16_TLS_DTPREL_LO16 f.i

@f.i = internal thread_local unnamed_addr global i32 1, align 4

define ptr @f(ptr nocapture %a) nounwind {
entry:
  %0 = load i32, ptr @f.i, align 4
  %inc = add nsw i32 %0, 1
  store i32 %inc, ptr @f.i, align 4
  %1 = inttoptr i32 %inc to ptr
; PIC16: addiu	${{[0-9]+}}, %tlsldm(f.i)
  ret ptr %1
}


