; RUN: llc -mtriple=x86_64 -mattr=+shstk -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -O0 -mtriple=x86_64 -mattr=+shstk -verify-machineinstrs < %s | FileCheck %s

declare i8 @llvm.x86.rstorssp.cf(ptr)
declare i8 @llvm.x86.clrssbsy.cf(ptr)
declare void @llvm.x86.saveprevssp.cf(i32)

define i8 @restore(ptr %address) {
; CHECK-LABEL: restore:
; CHECK: rstorssp (%rdi)
; CHECK-NEXT: setb %al
  %carry = call i8 @llvm.x86.rstorssp.cf(ptr %address)
  ret i8 %carry
}

define void @save(i32 %carry) {
; CHECK-LABEL: save:
; CHECK: btl $0, %edi
; CHECK-NEXT: saveprevssp
  call void @llvm.x86.saveprevssp.cf(i32 %carry)
  ret void
}

define i8 @clear_busy(ptr %address) {
; CHECK-LABEL: clear_busy:
; CHECK: clrssbsy (%rdi)
; CHECK-NEXT: setb %al
  %carry = call i8 @llvm.x86.clrssbsy.cf(ptr %address)
  ret i8 %carry
}

; The conventional intrinsic takes no flags argument and may start a block.
declare void @llvm.x86.saveprevssp()

define void @ambient() {
; CHECK-LABEL: ambient:
; CHECK: saveprevssp
  call void @llvm.x86.saveprevssp()
  ret void
}
