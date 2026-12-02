; RUN: split-file %s %t
; RUN: cat %t/ordinary.ll %t/fast.ll %t/attrs.ll > %t/rising.ll
; RUN: cat %t/fast.ll %t/ordinary.ll %t/attrs.ll > %t/falling.ll
; RUN: llc -mtriple=mipsel -filetype=obj %t/rising.ll -o %t/rising.o
; RUN: llc -mtriple=mipsel -filetype=obj %t/falling.ll -o %t/falling.o
; RUN: llvm-readobj -h -A %t/rising.o | FileCheck %s
; RUN: llvm-readobj -h -A %t/falling.o | FileCheck %s
; RUN: llvm-objdump -d --mcpu=mips32r2 %t/rising.o | FileCheck %s --check-prefix=TEXT
; RUN: sed s/mips32r2/mips32r6/g %t/rising.ll > %t/incompatible.ll
; RUN: not llc -mtriple=mipsel -filetype=obj %t/incompatible.ll -o %t/mixed.o 2>&1 | FileCheck %s --check-prefix=ERROR
; RUN: llc -filetype=obj %t/o32.ll -o %t/o32.o
; RUN: llvm-readobj -A %t/o32.o | FileCheck %s --check-prefix=O32
;
; Full LTO can place functions from separate translation units into one object.
; The minimum ISA must cover the rotate even when the older function is first.
; CHECK: EF_MIPS_ARCH_32R2
; CHECK: ISA: MIPS32r2
; TEXT-LABEL: <rotate>:
; TEXT: rotr
; ERROR: incompatible MIPS ISA for function 'rotate'
; O32: ISA: MIPS64r2
; O32: GPR size: 64
; O32: CPR1 size: 32

;--- ordinary.ll
define i32 @ordinary(i32 %x) #0 {
  %result = call i32 @rotate(i32 %x)
  ret i32 %result
}
;--- fast.ll
define i32 @rotate(i32 %x) #1 {
  %lo = lshr i32 %x, 5
  %hi = shl i32 %x, 27
  %result = or i32 %lo, %hi
  ret i32 %result
}
;--- attrs.ll
attributes #0 = { "target-cpu"="mips32" }
attributes #1 = { noinline "target-cpu"="mips32r2" }
;--- o32.ll
target triple = "mips-unknown-none-elf"
module asm ".globl table_lma"
module asm ".set table_lma, 0x480000"

define i64 @calc(i64 %x) #0 {
  %next = add i64 %x, 73
  ret i64 %next
}
attributes #0 = { "target-cpu"="mips64r2" "target-features"="+fpxx,+mips64r2,+noabicalls,+nooddspreg" }
