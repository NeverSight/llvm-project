; RUN: llc -mtriple=mips-linux-gnu -target-abi=o32 -mcpu=mips32r2 -mattr=+micromips,+fp64 -verify-machineinstrs -filetype=obj < %s | llvm-objdump -d --mcpu=mips32r2 --mattr=+micromips,+fp64 - | FileCheck %s
; RUN: llc -mtriple=mipsel-linux-gnu -target-abi=o32 -mcpu=mips32r2 -mattr=+micromips,+fp64 -verify-machineinstrs -filetype=obj < %s | llvm-objdump -d --mcpu=mips32r2 --mattr=+micromips,+fp64 - | FileCheck %s
; RUN: llc -mtriple=mips-linux-gnu -target-abi=o32 -mcpu=mips32r2 -mattr=+micromips,+fp64,+nooddspreg -verify-machineinstrs -filetype=obj < %s | llvm-objdump -d --mcpu=mips32r2 --mattr=+micromips,+fp64,+nooddspreg - | FileCheck %s --check-prefixes=CHECK,FP64A
; RUN: llc -mtriple=mipsel-linux-gnu -target-abi=o32 -mcpu=mips32r2 -mattr=+micromips,+fp64,+nooddspreg -verify-machineinstrs -filetype=obj < %s | llvm-objdump -d --mcpu=mips32r2 --mattr=+micromips,+fp64,+nooddspreg - | FileCheck %s --check-prefixes=CHECK,FP64A
; RUN: llc -mtriple=mips-linux-gnu -target-abi=o32 -mcpu=mips32r2 -mattr=+micromips,+fpxx,+nooddspreg -verify-machineinstrs -filetype=obj < %s | llvm-objdump -d --mcpu=mips32r2 --mattr=+micromips,+fpxx,+nooddspreg - | FileCheck %s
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

declare void @external_call()

define double @across_call(double %x) {
; CHECK-LABEL: <across_call>:
; CHECK: sdc1 [[SAVED:\$f(2[02468]|30)]], [[SLOT:0x[0-9a-f]+]]($sp)
; CHECK: jal
; CHECK: ldc1 [[SAVED]], [[SLOT]]($sp)
  call void @external_call()
  ret double %x
}

define i64 @to_words(double %x) {
; FP64A-LABEL: <to_words>:
; FP64A: sdc1 $f12, 0x0($sp)
  %bits = bitcast double %x to i64
  ret i64 %bits
}

define double @from_words(i64 %x) {
; FP64A-LABEL: <from_words>:
; FP64A: ldc1 $f0, 0x0($sp)
  %value = bitcast i64 %x to double
  ret double %value
}
