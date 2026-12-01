// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -emit-llvm -o - %s | FileCheck %s
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -O2 -emit-llvm -o - %s | FileCheck %s
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -DBAD -fsyntax-only -verify %s
// RUN: %clang_cc1 -triple i386-unknown-linux-gnu -fsyntax-only %s

#ifdef __x86_64__
#if !defined(__X86_NAKED_UD0__) || !__has_builtin(__builtin_ia32_ud0)
#error missing x64 UD0 builtin
#endif
void fault(void) {
  // CHECK: call void @llvm.x86.ud0(i32 10, i64 144437916197668967, i64 65408)
  // CHECK-NEXT: unreachable
  __builtin_ia32_ud0(10, 0x02012584ff0f4867ULL, 0xff80);
}
__attribute__((naked)) void entry_fault(void) {
  // CHECK-LABEL: define {{.*}}@entry_fault(
  // CHECK: call void @llvm.x86.ud0(i32 3, i64 12648207, i64 0)
  // CHECK-NEXT: unreachable
  __builtin_ia32_ud0(3, 0xc0ff0f, 0);
}
#ifdef BAD
__attribute__((naked)) void other_builtin(void) { // expected-note {{attribute is here}}
  __builtin_trap(); // expected-error {{non-ASM statement in naked function}}
}
void invalid(int n) {
  __builtin_ia32_ud0(3, n, 0); // expected-error {{must be a constant integer}}
  __builtin_ia32_ud0(3, 0xc00b0f, 0); // expected-error {{invalid argument 'UD0 encoding'}}
}
#endif
#elif defined(__X86_NAKED_UD0__) || __has_builtin(__builtin_ia32_ud0)
#error UD0 encoding builtin requires an x64 target
#endif
