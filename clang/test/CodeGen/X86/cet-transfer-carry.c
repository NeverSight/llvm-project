// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -target-feature +shstk -emit-llvm -o - %s | FileCheck %s

unsigned char restore(void *token) {
  // CHECK: call i8 @llvm.x86.rstorssp.cf(ptr
  return __builtin_ia32_rstorssp_cf(token);
}

unsigned char clear_busy(void *token) {
  // CHECK: call i8 @llvm.x86.clrssbsy.cf(ptr
  return __builtin_ia32_clrssbsy_cf(token);
}

void save(unsigned carry) {
  // CHECK: call void @llvm.x86.saveprevssp.cf(i32
  __builtin_ia32_saveprevssp_cf(carry);
}
