; RUN: llc -mtriple=mips -mcpu=mips64r2 -target-abi=o32 -filetype=obj %s -o %t.be
; RUN: llvm-objdump --mcpu=mips64r2 -d %t.be | FileCheck %s --check-prefixes=CHECK,BE
; RUN: llc -mtriple=mipsel -mcpu=mips64r2 -target-abi=o32 -filetype=obj %s -o %t.le
; RUN: llvm-objdump --mcpu=mips64r2 -d %t.le | FileCheck %s --check-prefixes=CHECK,LE
; RUN: llc -mtriple=mipsel -target-abi=o32 -relocation-model=static -filetype=obj %s -o %t.attrs
; RUN: llvm-readobj --file-headers --arch-specific %t.attrs | FileCheck %s --check-prefix=ATTRS --implicit-check-not=EF_MIPS_CPIC --implicit-check-not=EF_MIPS_PIC

; During LTO the IR can supply the CPU and ABICALLS policy while the
; target machine starts with the generic MIPS32 CPU.
; ATTRS: EF_MIPS_32BITMODE
; ATTRS: EF_MIPS_ARCH_64R2
; ATTRS: ISA: MIPS64r2
; ATTRS: GPR size: 64

; The pointer occupies $4. The aligned i64 occupies $6/$7 and returns in
; $2/$3. The high and low words switch positions with the byte order.
; CHECK-LABEL: <add_word>:
; BE-DAG: dsll32 {{\$[0-9]+}}, $6, 0x0
; BE-DAG: dext {{\$[0-9]+}}, $7, 0x0, 0x20
; LE-DAG: dsll32 {{\$[0-9]+}}, $7, 0x0
; LE-DAG: dext {{\$[0-9]+}}, $6, 0x0, 0x20
; CHECK: daddu
; BE: sll $3,
; LE: sll $2,
; CHECK: dsrl32
; BE: sll $2,
; LE: sll $3,
define i64 @add_word(ptr %p, i64 %x) #0 {
  %word = load i32, ptr %p, align 4
  %unsigned = zext i32 %word to i64
  %sum = add i64 %x, %unsigned
  ret i64 %sum
}

attributes #0 = { "target-cpu"="mips64r2" "target-features"="+mips64r2,+noabicalls" }
