; REQUIRES: mips
; RUN: split-file %s %t
; RUN: llvm-as %t/fpxx.ll -o %t/xx.bc
; RUN: llvm-as %t/fp64.ll -o %t/64.bc
; RUN: llvm-as %t/fp64a.ll -o %t/64a.bc
; RUN: llvm-as %t/fpxxodd.ll -o %t/xxodd.bc
; RUN: llvm-as %t/soft.ll -o %t/soft.bc
; RUN: llvm-as %t/nan.ll -o %t/nan.bc
; RUN: llvm-as %t/mixed-functions.ll -o %t/mixed.bc
; RUN: llc -filetype=obj %t/fp64.ll -o %t/single-64.o
; RUN: llvm-readobj -A %t/single-64.o | FileCheck %s --check-prefix=FP64
; RUN: ld.lld -r %t/xx.bc %t/64.bc -o %t/xx-64.o
; RUN: llvm-readobj -A %t/xx-64.o | FileCheck %s --check-prefix=FP64
; RUN: ld.lld -r %t/64.bc %t/xx.bc -o %t/64-xx.o
; RUN: llvm-readobj -A %t/64-xx.o | FileCheck %s --check-prefix=FP64
; RUN: ld.lld -r %t/64a.bc %t/xxodd.bc -o %t/64a-xxodd.o
; RUN: llvm-readobj -A %t/64a-xxodd.o | FileCheck %s --check-prefix=FP64A
; RUN: ld.lld -r %t/xxodd.bc %t/64a.bc -o %t/xxodd-64a.o
; RUN: llvm-readobj -A %t/xxodd-64a.o | FileCheck %s --check-prefix=FP64A
; RUN: not ld.lld -r %t/xx.bc %t/soft.bc -o /dev/null 2>&1 | FileCheck %s --check-prefix=SOFT
; RUN: not ld.lld -r %t/soft.bc %t/xx.bc -o /dev/null 2>&1 | FileCheck %s --check-prefix=HARD
; RUN: not ld.lld -r %t/xx.bc %t/nan.bc -o /dev/null 2>&1 | FileCheck %s --check-prefix=NAN
; RUN: llvm-ar rcs %t/libunused.a %t/soft.bc
; RUN: ld.lld -r %t/xx.bc %t/libunused.a -o %t/unused.o
; RUN: llvm-readobj -A %t/unused.o | FileCheck %s --check-prefix=FPXX
; RUN: not ld.lld -r -u soft %t/xx.bc %t/libunused.a -o /dev/null 2>&1 | FileCheck %s --check-prefix=SOFT
; RUN: ld.lld -r %t/mixed.bc %t/xx.bc -o %t/mixed.o
; RUN: llvm-readobj -A %t/mixed.o | FileCheck %s --check-prefix=FPXX

; Each translation unit contributes its ELF calling convention. Within one
; translation unit a function can have its own soft-float instruction policy.
; FP64: FP ABI: Hard float (32-bit CPU, 64-bit FPU)
; FP64: CPR1 size: 64
; FP64A: FP ABI: Hard float compat (32-bit CPU, 64-bit FPU)
; FP64A: CPR1 size: 64
; FP64A: ODDSPREG
; FPXX: FP ABI: Hard float (32-bit CPU, Any FPU)
; FPXX: CPR1 size: 32
; SOFT: floating point ABI '-msoft-float' is incompatible with target floating point ABI '-mfpxx'
; HARD: floating point ABI '-mfpxx' is incompatible with target floating point ABI '-msoft-float'
; NAN: incompatible MIPS NaN encoding

;--- fpxx.ll
target datalayout = "e-m:m-p:32:32-Fi8-i8:8:32-i16:16:32-i64:64-n32-S64"
target triple = "mipsel-unknown-linux-gnu"
define double @xx(double %a, double %b) #0 {
  ret double %a
}
attributes #0 = { "target-cpu"="mips32r2" "target-features"="+fpxx,+mips32r2,+noabicalls,+nooddspreg" }

;--- fp64.ll
target datalayout = "e-m:m-p:32:32-Fi8-i8:8:32-i16:16:32-i64:64-n32-S64"
target triple = "mipsel-unknown-linux-gnu"
module asm ".globl fp_marker"
module asm ".set fp_marker, 41"
define double @wide(double %a, double %b) #0 {
  ret double %b
}
attributes #0 = { "target-cpu"="mips32r2" "target-features"="+fp64,+mips32r2,+noabicalls" }

;--- fp64a.ll
target datalayout = "e-m:m-p:32:32-Fi8-i8:8:32-i16:16:32-i64:64-n32-S64"
target triple = "mipsel-unknown-linux-gnu"
define double @fp64a(double %a) #0 {
  ret double %a
}
attributes #0 = { "target-cpu"="mips32r2" "target-features"="+fp64,+mips32r2,+noabicalls,+nooddspreg" }

;--- fpxxodd.ll
target datalayout = "e-m:m-p:32:32-Fi8-i8:8:32-i16:16:32-i64:64-n32-S64"
target triple = "mipsel-unknown-linux-gnu"
define double @fpxxodd(double %a) #0 {
  ret double %a
}
attributes #0 = { "target-cpu"="mips32r2" "target-features"="+fpxx,+mips32r2,+noabicalls,-nooddspreg" }

;--- soft.ll
target datalayout = "e-m:m-p:32:32-Fi8-i8:8:32-i16:16:32-i64:64-n32-S64"
target triple = "mipsel-unknown-linux-gnu"
define double @soft(double %a, double %b) #0 {
  ret double %b
}
attributes #0 = { "target-cpu"="mips32r2" "target-features"="+mips32r2,+noabicalls,+soft-float" "use-soft-float"="true" }

;--- nan.ll
target datalayout = "e-m:m-p:32:32-Fi8-i8:8:32-i16:16:32-i64:64-n32-S64"
target triple = "mipsel-unknown-linux-gnu"
define double @nan2008(double %a) #0 {
  ret double %a
}
attributes #0 = { "target-cpu"="mips32r2" "target-features"="+fpxx,+mips32r2,+nan2008,+noabicalls,+nooddspreg" }

;--- mixed-functions.ll
target datalayout = "e-m:m-p:32:32-Fi8-i8:8:32-i16:16:32-i64:64-n32-S64"
target triple = "mipsel-unknown-linux-gnu"
define double @ordinary(double %a) #0 {
  ret double %a
}
define i32 @local_soft(i32 %a) #1 {
  ret i32 %a
}
attributes #0 = { "target-cpu"="mips32r2" "target-features"="+fpxx,+mips32r2,+noabicalls,+nooddspreg" }
attributes #1 = { "target-cpu"="mips32r2" "target-features"="+mips32r2,+noabicalls,+soft-float" "use-soft-float"="true" }
