; RUN: llc -mtriple=mips64-linux-gnuabin32 -target-abi=n32 -mcpu=mips64r2 -mattr=+micromips -verify-machineinstrs -filetype=obj < %s | llvm-objdump -d --mcpu=mips64r2 --mattr=+micromips - | FileCheck %s --check-prefixes=CHECK,R2
; RUN: llc -mtriple=mips64el-linux-gnuabi64 -target-abi=n64 -mcpu=mips64r2 -mattr=+micromips -verify-machineinstrs -filetype=obj < %s | llvm-objdump -d --mcpu=mips64r2 --mattr=+micromips - | FileCheck %s --check-prefixes=CHECK,R2
; RUN: llc -mtriple=mips64el-linux-gnuabin32 -target-abi=n32 -mcpu=mips64r6 -mattr=+micromips -verify-machineinstrs -filetype=obj < %s | llvm-objdump -d --mcpu=mips64r6 --mattr=+micromips - | FileCheck %s --check-prefixes=CHECK,R6
; RUN: llc -mtriple=mips64-linux-gnuabi64 -target-abi=n64 -mcpu=mips64r6 -mattr=+micromips -verify-machineinstrs -filetype=obj < %s | llvm-objdump -d --mcpu=mips64r6 --mattr=+micromips - | FileCheck %s --check-prefixes=CHECK,R6
; RUN: llc -mtriple=mips-linux-gnu -target-abi=o32 -mcpu=mips32r6 -mattr=+micromips -verify-machineinstrs -filetype=obj < %s | llvm-objdump -d --mcpu=mips32r6 --mattr=+micromips - | FileCheck %s --check-prefixes=CHECK,R6
; RUN: llc -mtriple=mipsel-linux-gnu -target-abi=o32 -mcpu=mips32r6 -mattr=+micromips -verify-machineinstrs -filetype=obj < %s | llvm-objdump -d --mcpu=mips32r6 --mattr=+micromips - | FileCheck %s --check-prefixes=CHECK,R6

; Check the emitted object: an unmapped standard COP1 transfer can print as
; mtc1 or mfc1 in assembly but decode as a different microMIPS instruction.
define double @choose(i32 signext %enabled, double %on, double %off) {
; CHECK-LABEL: <choose>:
; R2:       mov{{[nz]}}.d
; R6:       mtc1 {{\$[0-9]+}}, $f0
; R6:       sel.d $f0,
  %nonzero = icmp ne i32 %enabled, 0
  %result = select i1 %nonzero, double %on, double %off
  ret double %result
}

define i32 @less_single(float %lhs, float %rhs, i32 %yes, i32 %no) {
; CHECK-LABEL: <less_single>:
; R2:       c.olt.s
; R6:       cmp.lt.s
  %cond = fcmp olt float %lhs, %rhs
  %result = select i1 %cond, i32 %yes, i32 %no
  ret i32 %result
}

define i32 @equal_memory(ptr %pa, ptr %pb, i32 %yes, i32 %no) {
; CHECK-LABEL: <equal_memory>:
; CHECK:    ldc1
; CHECK:    ldc1
; R2:       c.eq.d
; R6:       cmp.eq.d [[CMP:\$f[0-9]+]],
; R6:       mfc1 {{\$[0-9]+}}, [[CMP]]
  %a = load volatile double, ptr %pa, align 8
  %b = load volatile double, ptr %pb, align 8
  %cond = fcmp oeq double %a, %b
  %result = select i1 %cond, i32 %yes, i32 %no
  ret i32 %result
}

define void @store_double(ptr %address, double %x) {
; CHECK-LABEL: <store_double>:
; CHECK:    sdc1
  store volatile double %x, ptr %address, align 8
  ret void
}
