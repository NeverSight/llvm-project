# RUN: llvm-mc -triple=mips -mcpu=mips32r2 -filetype=obj %s -o %t.be
# RUN: llvm-mc -triple=mipsel -mcpu=mips32r2 -filetype=obj %s -o %t.le
# RUN: llvm-objdump -s -j .samples %t.be | FileCheck %s --check-prefix=BE
# RUN: llvm-objdump -s -j .samples %t.le | FileCheck %s --check-prefix=LE
# RUN: llvm-readelf -s %t.be | FileCheck %s --check-prefix=SYM
# RUN: not llvm-mc -triple=mips -mcpu=mips32r2 -filetype=obj --defsym ERR=1 %s -o /dev/null 2>&1 | FileCheck %s --check-prefix=ERR

## o32 stores the signed addend in the instruction field for all four
## relocations, including DTPREL_HI16.
# BE:      Contents of section .samples:
# BE-NEXT: 0000 f7ef4c1f f0104c00 f0006b08 f7ff4b18
# LE:      Contents of section .samples:
# LE-NEXT: 0000 eff71f4c 10f0004c 00f0086b fff7184b
# SYM-DAG: TLS GLOBAL DEFAULT UND imported
# SYM-DAG: TLS LOCAL DEFAULT {{[0-9]+}} local
# ERR-COUNT-2: error: MIPS16 TLS relocation addend out of range

.set mips16
.section .samples,"ax",@progbits
  addiu $4, %tlsgd(imported+32767)
  addiu $4, %tlsldm(local-32768)
  li $3, %dtprel_hi(local+8)
  addiu $3, %dtprel_lo(local-8)
.ifdef ERR
  li $3, %dtprel_hi(local+32768)
  addiu $3, %dtprel_lo(local-32769)
.endif

.section .tdata,"awT",@progbits
local:
  .word 0
