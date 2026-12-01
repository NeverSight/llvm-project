; RUN: not llvm-as -disable-output %s 2>&1 | FileCheck %s
target triple = "x86_64-unknown-linux-gnu"
declare void @llvm.x86.ud0(i32 immarg, i64 immarg, i64 immarg)

; CHECK: invalid x86-64 UD0 encoding
; CHECK-NEXT: call void @llvm.x86.ud0(i32 4
define void @trailing_byte() {
  call void @llvm.x86.ud0(i32 4, i64 2428567311, i64 0)
  unreachable
}

; CHECK: invalid x86-64 UD0 encoding
; CHECK-NEXT: call void @llvm.x86.ud0(i32 2
define void @nonzero_padding() {
  call void @llvm.x86.ud0(i32 2, i64 65295, i64 1)
  unreachable
}
