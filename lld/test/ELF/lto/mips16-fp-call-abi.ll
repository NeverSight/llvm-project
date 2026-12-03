; REQUIRES: mips
; RUN: llvm-as %s -o %t.bc
; RUN: echo 'SECTIONS { .compact 0x28000 : { *(.text.compact) } .outgoing 0x31000 : { *(.mips16.call.fp.sink32) } } INSERT AFTER .text;' > %t.lds
; RUN: ld.lld --gc-sections -e classic -u compact -T %t.lds --save-temps %t.bc -o %t
; RUN: opt -S %t.0.5.precodegen.bc -o - | FileCheck %s --check-prefix=IR
; RUN: llvm-readobj -r %t.lto.o | FileCheck %s --check-prefix=REL
; RUN: llvm-objdump -d --mattr=-mips16 --disassemble-symbols=classic %t | FileCheck %s --check-prefix=CALL
; RUN: llvm-objdump -s -j .compact -j .outgoing %t | FileCheck %s --check-prefix=STUB

; Full LTO makes the callees local. Calls between instruction modes need
; the o32 C register assignments. A homogeneous edge may still use fastcc.
; IR-DAG: define internal void @sink16(
; IR-DAG: define internal void @sink32(
; IR-DAG: define internal fastcc void @same(
; REL: R_MIPS_26 sink16
; REL: R_MIPS16_26 sink32
; CALL-LABEL: <classic>:
; CALL: jal {{.*}}<__fn_stub_sink16>
; The MIPS16 jalx has halfwords 0x1c00, 0xc400 for address 0x31000.
; STUB-LABEL: Contents of section .compact:
; STUB: 001c{{ *}}00c4
; STUB-LABEL: Contents of section .outgoing:
; STUB-NEXT: 31000

target datalayout = "e-m:m-p:32:32-Fi8-i8:8:32-i16:16:32-i64:64-n32-S64"
target triple = "mipsel-unknown-linux-gnu"
@state = internal global double 0.0
@control = internal global double 0.0

define void @classic(double %x) #0 {
  call void @sink16(double %x)
  call void @same(double %x)
  ret void
}
define void @compact(double %x) #1 {
  call void @sink32(double %x)
  ret void
}
define internal void @sink16(double %x) #1 {
  store volatile double %x, ptr @state
  ret void
}
define internal void @sink32(double %x) #0 {
  store volatile double %x, ptr @state
  ret void
}
define internal void @same(double %x) #0 {
  store volatile double %x, ptr @control
  ret void
}
attributes #0 = { noinline "target-cpu"="mips32r2" "target-features"="+fpxx,+nooddspreg,+noabicalls" }
attributes #1 = { noinline "mips16" "target-cpu"="mips32r2" "target-features"="+mips16,+fpxx,+nooddspreg,+noabicalls" }
