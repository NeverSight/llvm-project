; RUN: llc -mtriple=mips-linux-gnu -mcpu=mips32r2 -mattr=+micromips -O3 -filetype=obj < %s | llvm-objdump -s -j .gcc_except_table - | FileCheck %s --check-prefix=MICRO
; RUN: llc -mtriple=mipsel-linux-gnu -mcpu=mips32r2 -mattr=+mips16 -O3 -filetype=obj < %s | llvm-objdump -s -j .gcc_except_table - | FileCheck %s --check-prefix=MIPS16
; RUN: llc -mtriple=mipsel-linux-gnu -mcpu=mips32r2 -mattr=+mips16 -O3 < %s | llvm-mc -triple=mipsel-linux-gnu -mcpu=mips32r2 -mattr=+mips16 -filetype=obj | llvm-objdump -s -j .gcc_except_table - | FileCheck %s --check-prefix=MIPS16-ASM
; RUN: llc -mtriple=mips64-linux-gnuabin32 -mcpu=mips64r2 -target-abi=n32 -mattr=+micromips -O3 -filetype=obj < %s | llvm-objdump -s -j .gcc_except_table - | FileCheck %s --check-prefix=N32
; RUN: llc -mtriple=mips64el-linux-gnuabi64 -mcpu=mips64r2 -target-abi=n64 -mattr=+micromips -O3 -filetype=obj < %s | llvm-objdump -s -j .gcc_except_table - | FileCheck %s --check-prefix=N64
; RUN: llc -mtriple=mipsel-linux-gnu -mcpu=mips32r2 -O3 -filetype=obj < %s | llvm-objdump -s -j .gcc_except_table - | FileCheck %s --check-prefix=CLASSIC

; All call ranges are byte offsets. The protected microMIPS o32 call begins
; at byte 0x10 and has length 0x0e. The landing pad is at byte 0x1e and
; carries its ISA bit (0x1f). The next range still begins at byte 0x1e.
; MICRO:      Contents of section .gcc_except_table:
; MICRO-NEXT: 0000 ff9b1501 0c001000 00100e1f 011e1800
; MICRO-NEXT: 0010 00010000 00000000
; MIPS16:     0000 ff9b1501 0c001600 0016162d 012c1400
; The text assembler uses shorter forms. Its __cxa_begin_catch relocation
; is at byte 0x24, so the callable offset is 0x25.
; MIPS16-ASM: 0000 ff9b1501 0c001000 00101425 01241200
; N32:        0000 ff9b1501 0c001c00 001c0825 01241a00
; N64:        0000 ff9b1501 0c001800 00182039 01381e00
; CLASSIC:    0000 ff9b1501 0c001c00 001c102c 012c2000

@_ZTIi = external constant ptr

define dso_local i32 @main() local_unnamed_addr norecurse personality ptr @__gxx_personality_v0 {
entry:
  %exception.i = tail call ptr @__cxa_allocate_exception(i32 4) nounwind
  store i32 5, ptr %exception.i, align 16
  invoke void @__cxa_throw(ptr %exception.i, ptr @_ZTIi, ptr null) noreturn
          to label %.noexc unwind label %return

.noexc:
  unreachable

return:
  %0 = landingpad { ptr, i32 }
          catch ptr null
  %1 = extractvalue { ptr, i32 } %0, 0
  %2 = tail call ptr @__cxa_begin_catch(ptr %1) nounwind
  tail call void @__cxa_end_catch()
  ret i32 0
}

declare i32 @__gxx_personality_v0(...)

declare ptr @__cxa_begin_catch(ptr) local_unnamed_addr

declare void @__cxa_end_catch() local_unnamed_addr

declare ptr @__cxa_allocate_exception(i32) local_unnamed_addr

declare void @__cxa_throw(ptr, ptr, ptr) local_unnamed_addr
