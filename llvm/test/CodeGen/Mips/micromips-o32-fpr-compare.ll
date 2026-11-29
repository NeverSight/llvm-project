; RUN: llc -mtriple=mips-linux-gnu -target-abi=o32 -mcpu=mips32r2 -mattr=+micromips,+fp64 -verify-machineinstrs -filetype=obj < %s | llvm-objdump -d --mcpu=mips32r2 --mattr=+micromips,+fp64 - | FileCheck %s
; RUN: llc -mtriple=mipsel-linux-gnu -target-abi=o32 -mcpu=mips32r2 -mattr=+micromips,+fp64,+nooddspreg -verify-machineinstrs -filetype=obj < %s | llvm-objdump -d --mcpu=mips32r2 --mattr=+micromips,+fp64,+nooddspreg - | FileCheck %s
; RUN: llc -mtriple=mipsel-linux-gnu -target-abi=o32 -mcpu=mips32r2 -mattr=+micromips,+fpxx,+nooddspreg -verify-machineinstrs -filetype=obj < %s | llvm-objdump -d --mcpu=mips32r2 --mattr=+micromips,+fpxx,+nooddspreg - | FileCheck %s

; o32 can use either paired 32-bit or native 64-bit floating-point registers.
define double @ordered_choice(float %a, float %b, double %yes, double %no) {
; CHECK-LABEL: <ordered_choice>:
; CHECK: c.olt.s
; CHECK: movt.d
  %c = fcmp olt float %a, %b
  %x = select i1 %c, double %yes, double %no
  ret double %x
}

define double @unordered_choice(float %a, float %b, double %yes, double %no) {
; CHECK-LABEL: <unordered_choice>:
; CHECK: c.olt.s
; CHECK: movf.d
  %c = fcmp uge float %a, %b
  %x = select i1 %c, double %yes, double %no
  ret double %x
}

define i32 @equal_memory(ptr %pa, ptr %pb, i32 %yes, i32 %no) {
; CHECK-LABEL: <equal_memory>:
; CHECK: ldc1
; CHECK: ldc1
; CHECK: c.eq.d
  %a = load volatile double, ptr %pa, align 8
  %b = load volatile double, ptr %pb, align 8
  %c = fcmp oeq double %a, %b
  %x = select i1 %c, i32 %yes, i32 %no
  ret i32 %x
}
