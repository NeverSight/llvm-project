; RUN: llc -mtriple=x86_64-unknown-linux -O0 -verify-machineinstrs -filetype=obj %s -o %t.o
; RUN: llvm-objdump -s -j .ud0 %t.o | FileCheck %s
; RUN: llvm-objdump -s -j .entry %t.o | FileCheck %s --check-prefix=ENTRY
; RUN: llc -mtriple=x86_64-unknown-linux -O2 -verify-machineinstrs -filetype=obj %s -o %t.o
; RUN: llvm-objdump -s -j .ud0 %t.o | FileCheck %s
; RUN: llvm-objdump -s -j .entry %t.o | FileCheck %s --check-prefix=ENTRY
; RUN: llvm-objdump -s -j .partial %t.o | FileCheck %s --check-prefix=PARTIAL
; RUN: not llc -mtriple=i386-unknown-linux -filetype=null %s 2>&1 | FileCheck %s --check-prefix=ARCH
; ARCH: llvm.x86.ud0 requires 64-bit x86
; PARTIAL: 0fff8425 4433
; CHECK: 67480fff 84250102 80ff

declare void @llvm.x86.ud0(i32 immarg, i64 immarg, i64 immarg)

define void @fault() section ".ud0" {
  call void @llvm.x86.ud0(i32 10, i64 144437916197668967, i64 65408)
  unreachable
}

define void @partial_image() section ".partial" {
  call void @llvm.x86.ud0(i32 6, i64 56367780265743, i64 0)
  unreachable
}

; ENTRY: 0000 66666666 66666666 66666666 660fff
define void @fault_at_entry() naked section ".entry" {
  call void @llvm.x86.ud0(i32 15, i64 7378697629483820646, i64 71793051540285030)
  unreachable
}
