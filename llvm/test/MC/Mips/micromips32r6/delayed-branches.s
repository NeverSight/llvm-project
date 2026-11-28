# RUN: not llvm-mc %s -triple=mips -mcpu=mips32r6 -mattr=+micromips 2>&1 | FileCheck %s --check-prefix=ERR
# RUN: not llvm-mc %s -triple=mips64el -mcpu=mips64r6 -mattr=+micromips 2>&1 | FileCheck %s --check-prefix=ERR
# RUN: llvm-mc %s -triple=mips -mcpu=mips32r2 -mattr=+micromips -show-encoding | FileCheck %s --check-prefix=R2
# RUN: llvm-mc %s -triple=mips64el -mcpu=mips64r2 -mattr=+micromips -filetype=obj -o %t.o
# RUN: llvm-mc %s -triple=mips -mcpu=mips32r6 -filetype=obj -o %t.o
# RUN: llvm-mc %s -triple=mips64el -mcpu=mips64r6 -filetype=obj -o %t.o

    .set noreorder
    beqz $2, 4         # ERR: :[[@LINE]]:5: error: instruction requires a CPU feature
    nop                # R2: beqz $2, 4 {{.*}}encoding: [0x94,0x02,0x00,0x02]
    bnez $2, 4         # ERR: :[[@LINE]]:5: error: instruction requires a CPU feature
    nop                # R2: bnez $2, 4 {{.*}}encoding: [0xb4,0x02,0x00,0x02]
    bal label          # ERR: :[[@LINE]]:5: error: instruction requires a CPU feature
    nop
    beq $4, 0, label   # ERR: :[[@LINE]]:5: error: instruction requires a CPU feature
    nop
    bne $5, 23, label  # ERR: :[[@LINE]]:5: error: instruction requires a CPU feature
    nop
    bge $6, $7, label  # ERR: :[[@LINE]]:5: error: instruction requires a CPU feature
    nop
    bltu $7, 42, label # ERR: :[[@LINE]]:5: error: instruction requires a CPU feature
    nop
label:
