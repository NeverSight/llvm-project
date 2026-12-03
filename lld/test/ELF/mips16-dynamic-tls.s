# REQUIRES: mips
# RUN: llvm-mc -triple=mips -mcpu=mips32r2 -filetype=obj %s -o %t.be.o
# RUN: llvm-mc -triple=mipsel -mcpu=mips32r2 -filetype=obj %s -o %t.le.o
# RUN: ld.lld -shared --section-start=.got=0x30000 %t.be.o -o %t.be
# RUN: ld.lld -r %t.le.o -o %t.partial.o
# RUN: ld.lld -shared --section-start=.got=0x30000 %t.partial.o -o %t.le
# RUN: llvm-readobj -r %t.be | FileCheck %s --check-prefix=REL
# RUN: llvm-readobj -r %t.le | FileCheck %s --check-prefix=REL
# RUN: llvm-objdump -s -j .samples %t.be | FileCheck %s --check-prefix=BE
# RUN: llvm-objdump -s -j .samples %t.le | FileCheck %s --check-prefix=LE

## The first TLS descriptor names the imported variable. The second needs
## just the current module ID. Each descriptor occupies two o32 GOT slots.
# REL-DAG: 0x30008 R_MIPS_TLS_DTPMOD32 imported
# REL-DAG: 0x3000C R_MIPS_TLS_DTPREL32 imported
# REL-DAG: 0x30010 R_MIPS_TLS_DTPMOD32 -

## The GOT starts 0x7ff0 bytes below gp. local is at TLS offset 0xfffc,
## so local+8 and local-8 fall on opposite sides of the HI16 carry after
## subtracting the dynamic thread-pointer bias of 0x8000.
# BE:      Contents of section .samples:
# BE-NEXT: {{[0-9a-f]+}} f0104c18 f0304c00 f0006b01 f0104b04
# BE-NEXT: {{[0-9a-f]+}} f0006b00 f7ef4b14
# LE:      Contents of section .samples:
# LE-NEXT: {{[0-9a-f]+}} 10f0184c 30f0004c 00f0016b 10f0044b
# LE-NEXT: {{[0-9a-f]+}} 00f0006b eff7144b

.set mips16
.section .samples,"ax",@progbits
  addiu $4, %tlsgd(imported)
  addiu $4, %tlsldm(local)
  li $3, %dtprel_hi(local+8)
  addiu $3, %dtprel_lo(local+8)
  li $3, %dtprel_hi(local-8)
  addiu $3, %dtprel_lo(local-8)

.section .tbss,"awT",@nobits
  .space 0xfffc
local:
  .space 16
