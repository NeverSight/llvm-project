; RUN: llc -mtriple=mips64-linux-gnuabin32 -target-abi=n32 -mcpu=mips64r2 -mattr=+micromips -relocation-model=pic -verify-machineinstrs -filetype=obj %s -o %t.be
; RUN: llc -mtriple=mips64el-linux-gnuabin32 -target-abi=n32 -mcpu=mips64r2 -mattr=+micromips -relocation-model=pic -verify-machineinstrs -filetype=obj %s -o %t.le
; RUN: llc -mtriple=mips64-linux-gnuabin32 -target-abi=n32 -mcpu=mips64r6 -mattr=+micromips -relocation-model=pic -verify-machineinstrs -filetype=obj %s -o %t.r6be
; RUN: llc -mtriple=mips64el-linux-gnuabin32 -target-abi=n32 -mcpu=mips64r6 -mattr=+micromips -relocation-model=pic -verify-machineinstrs -filetype=obj %s -o %t.r6le
; RUN: llvm-objdump -dr --no-print-imm-hex --mcpu=mips64r2 --mattr=+micromips %t.be | FileCheck %s --check-prefixes=CHECK,N32
; RUN: llvm-objdump -dr --no-print-imm-hex --mcpu=mips64r2 --mattr=+micromips %t.le | FileCheck %s --check-prefixes=CHECK,N32
; RUN: llvm-objdump -dr --no-print-imm-hex --mcpu=mips64r6 --mattr=+micromips %t.r6be | FileCheck %s --check-prefixes=CHECK,N32
; RUN: llvm-objdump -dr --no-print-imm-hex --mcpu=mips64r6 --mattr=+micromips %t.r6le | FileCheck %s --check-prefixes=CHECK,N32
; RUN: llc -mtriple=mips64-linux-gnuabi64 -target-abi=n64 -mcpu=mips64r2 -mattr=+micromips -relocation-model=pic -verify-machineinstrs -filetype=obj %s -o %t.n64-be
; RUN: llc -mtriple=mips64el-linux-gnuabi64 -target-abi=n64 -mcpu=mips64r2 -mattr=+micromips -relocation-model=pic -verify-machineinstrs -filetype=obj %s -o %t.n64-le
; RUN: llc -mtriple=mips64-linux-gnuabi64 -target-abi=n64 -mcpu=mips64r6 -mattr=+micromips -relocation-model=pic -verify-machineinstrs -filetype=obj %s -o %t.n64-r6be
; RUN: llc -mtriple=mips64el-linux-gnuabi64 -target-abi=n64 -mcpu=mips64r6 -mattr=+micromips -relocation-model=pic -verify-machineinstrs -filetype=obj %s -o %t.n64-r6le
; RUN: llvm-objdump -dr --no-print-imm-hex --mcpu=mips64r2 --mattr=+micromips %t.n64-be | FileCheck %s --check-prefixes=CHECK,N64
; RUN: llvm-objdump -dr --no-print-imm-hex --mcpu=mips64r2 --mattr=+micromips %t.n64-le | FileCheck %s --check-prefixes=CHECK,N64
; RUN: llvm-objdump -dr --no-print-imm-hex --mcpu=mips64r6 --mattr=+micromips %t.n64-r6be | FileCheck %s --check-prefixes=CHECK,N64
; RUN: llvm-objdump -dr --no-print-imm-hex --mcpu=mips64r6 --mattr=+micromips %t.n64-r6le | FileCheck %s --check-prefixes=CHECK,N64

@object = external global i8
declare void @arguments(ptr, ptr, ptr)

; An n32 GOT entry occupies four bytes even when passed in a GP64 register.
; CHECK-LABEL: <pass_global>:
; N32: lw $5, 0(
; N64: ld $5, 0(
; CHECK-NEXT: {{.*}}R_MICROMIPS_GOT_DISP{{.*}}object
define void @pass_global(ptr %x) {
  call void @arguments(ptr %x, ptr @object, ptr null)
  ret void
}

; Shifting out all the extended bits allows an any-extending load.
; CHECK-LABEL: <upper_byte>:
; CHECK: lb {{.*}}, 0(
define i64 @upper_byte(ptr %p) {
  %value = load i8, ptr %p
  %wide = zext i8 %value to i64
  %upper = shl i64 %wide, 56
  ret i64 %upper
}

; CHECK-LABEL: <upper_half>:
; CHECK: lh {{.*}}, 0(
define i64 @upper_half(ptr %p) {
  %value = load i16, ptr %p
  %wide = zext i16 %value to i64
  %upper = shl i64 %wide, 48
  ret i64 %upper
}

; CHECK-LABEL: <upper_word>:
; CHECK: lw {{.*}}, 0(
define i64 @upper_word(ptr %p) {
  %value = load i32, ptr %p
  %wide = zext i32 %value to i64
  %upper = shl i64 %wide, 32
  ret i64 %upper
}
