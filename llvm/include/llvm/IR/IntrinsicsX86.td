//===- IntrinsicsX86.td - Defines X86 intrinsics -----------*- tablegen -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// This file defines all of the X86-specific intrinsics.
//
//===----------------------------------------------------------------------===//

//===----------------------------------------------------------------------===//
// Full double-width dividend, quotient and remainder with architectural #DE.
// Arguments are the low half, high half and divisor, all bit-pattern carriers.
// Conservative effects preserve traps, unused/repeated calls and memory order.
// Widths 8/16/32 also support protected code16 with the 32-bit stack ABI;
// width 64 requires long mode. MC selects the code-mode operand-size prefix.
let TargetPrefix = "x86" in {
  foreach Width = [8, 16, 32, 64] in {
    defvar Ty = !cast<LLVMType>("llvm_i" # Width # "_ty");
    foreach Name = ["udivrem", "sdivrem"] in
      def "int_x86_" # Name # Width : Intrinsic<[Ty, Ty], [Ty, Ty, Ty],
          [IntrConvergent, IntrNoDuplicate]>;
  }
}

//===----------------------------------------------------------------------===//
// Native zero-argument far calls, with the platform C register-preservation
// contract and an AX/EAX/RAX result. The far entry must restore CS/SS/SP with
// RETF before resuming the compiler. Far jumps abandon the compiler frame and
// install the supplied stack immediately before the native transfer.
let TargetPrefix = "x86" in {
  foreach Width = [16, 32, 64] in {
    defvar Ty = !cast<LLVMType>("llvm_i" # Width # "_ty");
    def "int_x86_lcall" # Width : Intrinsic<[Ty], [llvm_ptr_ty],
        [IntrConvergent, IntrNoDuplicate]>;
    def "int_x86_ljmp" # Width : Intrinsic<[], [llvm_ptr_ty, llvm_ptr_ty],
        [IntrNoReturn, IntrConvergent, IntrNoDuplicate]>;
  }
  foreach Width = [16, 32] in {
    defvar Ty = !cast<LLVMType>("llvm_i" # Width # "_ty");
    def "int_x86_lcall" # Width # "_imm" : Intrinsic<[Ty], [Ty, llvm_i16_ty],
        [IntrConvergent, IntrNoDuplicate, ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<1>>]>;
    def "int_x86_ljmp" # Width # "_imm" : Intrinsic<[],
        [Ty, llvm_i16_ty, llvm_ptr_ty],
        [IntrNoReturn, IntrConvergent, IntrNoDuplicate,
         ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<1>>]>;
  }
}

// Interrupt traps
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  // Preserve UD0's original fetch bytes, including any available ModR/M tail.
  def int_x86_ud0 : ClangBuiltin<"__builtin_ia32_ud0">,
      Intrinsic<[], [llvm_i32_ty, llvm_i64_ty, llvm_i64_ty],
                [IntrNoReturn, IntrConvergent, IntrNoDuplicate,
                 ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_int : Intrinsic<[], [llvm_i8_ty], [ImmArg<ArgIndex<0>>]>;
}

//===----------------------------------------------------------------------===//
// Native system-call returns. These abandon the compiler's frame and never
// resume its C ABI. SYSRET explicitly installs RSP before the instruction;
// SYSEXIT obtains its new stack from ECX/RCX in the instruction itself.
// The API guarantees these operands, not a complete saved GPR/vector context.
// STAR/SYSENTER MSRs, privilege, feature and segment state remain ambient.
// The suffix is operand size. SYSRET and every 64-bit form require long mode;
// SYSEXIT32 also permits protected 16/32-bit code and always uses ECX/EDX.
let TargetPrefix = "x86" in {
  def int_x86_sysret32 : Intrinsic<[],
      [llvm_i32_ty, llvm_i32_ty, llvm_i64_ty],
      [IntrNoReturn, IntrConvergent, IntrNoDuplicate]>;
  def int_x86_sysret64 : Intrinsic<[],
      [llvm_i64_ty, llvm_i64_ty, llvm_i64_ty],
      [IntrNoReturn, IntrConvergent, IntrNoDuplicate]>;
  def int_x86_sysexit32 : Intrinsic<[], [llvm_i32_ty, llvm_i32_ty],
      [IntrNoReturn, IntrConvergent, IntrNoDuplicate]>;
  def int_x86_sysexit64 : Intrinsic<[], [llvm_i64_ty, llvm_i64_ty],
      [IntrNoReturn, IntrConvergent, IntrNoDuplicate]>;
  def int_x86_sysenter : Intrinsic<[], [],
      [IntrNoReturn, IntrConvergent, IntrNoDuplicate]>;
  def int_x86_rsm : Intrinsic<[], [],
      [IntrNoReturn, IntrConvergent, IntrNoDuplicate]>;
  // Restore the software-owned SMM banks immediately before RSM. The five
  // u64 slots are XState (linear pointer), XStateMask, CR2, CR8, KernelGSBase.
  // RSM restores the other banks from the ambient processor save image.
  def int_x86_rsm_context : Intrinsic<[], [llvm_ptr_ty],
      [IntrNoReturn, IntrConvergent, IntrNoDuplicate]>;
  // Terminal ENCLU leaves 2..4. A natural-width GPR bank (AX,CX,DX,BX,SP,
  // BP,SI,DI,R8..R15), flags and standard XCR0=7 image address. Code32 has
  // only the first eight GPR slots. The native SGX environment owns EPC/SSA
  // and all continuation addresses; this is not an ordinary C enclave call.
  def int_x86_enclu_transfer_context : Intrinsic<[], [llvm_ptr_ty],
      [IntrNoReturn, IntrConvergent, IntrNoDuplicate]>;
  // A register-neutral jump to immutable original ENCLU bytes preserves the
  // instruction's observable next PC, unlike relocation into generated code.
  def int_x86_enclu_transfer_at_context : Intrinsic<[], [llvm_ptr_ty, llvm_i64_ty],
      [IntrNoReturn, IntrConvergent, IntrNoDuplicate, ImmArg<ArgIndex<1>>]>;
  // The supplied frame replaces the compiler stack immediately before the
  // native transfer. The CPU owns all frame reads, descriptor/CET state and
  // faults. The old C ABI continuation is abandoned. Protected code16/32 uses
  // an explicit ESP carrier and the 32-bit compiler stack ABI.
  foreach Name = ["iret16", "iret32", "iret64", "retf16", "retf32", "retf64",
                  "erets", "eretu", "uiret"] in
    def "int_x86_" # Name : Intrinsic<[], [llvm_ptr_ty],
        [IntrNoReturn, IntrConvergent, IntrNoDuplicate]>;
  foreach Name = ["retf16", "retf32", "retf64"] in
    def "int_x86_" # Name # "_imm" : Intrinsic<[], [llvm_ptr_ty, llvm_i16_ty],
        [IntrNoReturn, IntrConvergent, IntrNoDuplicate, ImmArg<ArgIndex<1>>]>;
}

//===----------------------------------------------------------------------===//
// Native SNP completion. The register bank and flags object use the contract
// in X86SnpState.h. Address/segment controls are immediate. RMP, paging,
// privilege, SNP and restart state are architectural, not emulated here.
let TargetPrefix = "x86" in {
  foreach Name = ["psmash", "pvalidate", "rmpadjust", "rmpupdate", "rmpquery",
                  "rmpread", "rmpopt", "rmpchkd"] in
    def "int_x86_" # Name # "_context" : Intrinsic<[],
        [llvm_ptr_ty, llvm_ptr_ty, llvm_i32_ty],
        [IntrConvergent, IntrNoDuplicate, ImmArg<ArgIndex<2>>]>;
  // Returning SEV-ES/GHCB contract. RAX supplies the optional VMGEXIT parameter;
  // private register state survives the exit. Non-SEV-ES VMMCALL semantics and
  // services which replace the caller environment are outside this interface.
  def int_x86_vmgexit_sev : Intrinsic<[], [llvm_i64_ty],
      [IntrConvergent, IntrNoDuplicate]>;
}

//===----------------------------------------------------------------------===//
// HLE hints belong to their memory operations. The explicit GPR and flags
// objects, operation controls and boundary-abort contract are in X86HleState.h.
let TargetPrefix = "x86" in {
  def int_x86_hle_context : Intrinsic<[],
      [llvm_ptr_ty, llvm_ptr_ty, llvm_ptr_ty, llvm_i32_ty, llvm_i32_ty],
      [IntrConvergent, IntrNoDuplicate, ImmArg<ArgIndex<3>>,
       ImmArg<ArgIndex<4>>]>;
}

//===----------------------------------------------------------------------===//
// SEH intrinsics for Windows
let TargetPrefix = "x86" in {
  def int_x86_seh_lsda : Intrinsic<[llvm_ptr_ty], [llvm_ptr_ty], [IntrNoMem]>;

  // Update the compiler-owned parent registration state from an outlined SEH
  // callback. The source scope token is resolved after parent state numbering.
  def int_x86_seh_setstate : Intrinsic<[],
      [llvm_ptr_ty, llvm_ptr_ty, llvm_i32_ty, llvm_i64_ty, llvm_i64_ty,
       llvm_i64_ty, llvm_i64_ty, llvm_i64_ty],
      [IntrHasSideEffects, IntrNoDuplicate, IntrNoMerge,
       ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>, ImmArg<ArgIndex<4>>,
       ImmArg<ArgIndex<5>>, ImmArg<ArgIndex<6>>, ImmArg<ArgIndex<7>>]>;

  // Marks the EH registration node created in LLVM IR prior to code generation.
  def int_x86_seh_ehregnode : Intrinsic<[], [llvm_ptr_ty], []>;

  // Marks the EH guard slot node created in LLVM IR prior to code generation.
  def int_x86_seh_ehguard : Intrinsic<[], [llvm_ptr_ty], []>;
}

//===----------------------------------------------------------------------===//
// VMCS access. The status is 0 on VMsucceed, 1 on VMfailValid (ZF), and
// 2 on VMfailInvalid (CF). The memory destination of VMREAD is written by
// the instruction itself, only on success; it must not become an eager store.
// The unsuffixed forms require 64-bit mode; the 32 forms require 32-bit mode.
let TargetPrefix = "x86" in {
  // Explicit Linux KVM hypercall ABI: rAX number, rBX/rCX/rDX/rSI arguments,
  // rAX result. Other registers are preserved by the bound hypervisor. These
  // returning calls may read/write arbitrary guest memory; calls that alter
  // additional register or execution state are outside this interface.
  foreach Name = ["vmcall", "vmmcall"] in {
    def "int_x86_" # Name # "_kvm" : Intrinsic<[llvm_i64_ty],
        [llvm_i64_ty, llvm_i64_ty, llvm_i64_ty, llvm_i64_ty, llvm_i64_ty],
        [IntrConvergent, IntrNoDuplicate]>;
    def "int_x86_" # Name # "_kvm32" : Intrinsic<[llvm_i32_ty],
        [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
        [IntrConvergent, IntrNoDuplicate]>;
  }
  // Returning Hyper-V page ABI. Arguments: registered executable entry,
  // sixteen-u64 GPR bank in encoding order, six XMM slots, byte stride.
  // RCX/RDX/R8 and XMM0..5 are inputs; RAX/RCX/RDX/R8 and XMM0..5 outputs.
  // Other state and the compiler execution environment must be preserved.
  def int_x86_hyperv_call : Intrinsic<[],
      [llvm_ptr_ty, llvm_ptr_ty, llvm_ptr_ty, llvm_i32_ty],
      [IntrConvergent, IntrNoDuplicate, ImmArg<ArgIndex<3>>]>;
  def int_x86_vmread : Intrinsic<[llvm_i8_ty],
                                [llvm_i64_ty, llvm_ptr_ty], []>;
  def int_x86_vmread32 : Intrinsic<[llvm_i8_ty],
                                  [llvm_i32_ty, llvm_ptr_ty], []>;
  def int_x86_vmwrite : Intrinsic<[llvm_i8_ty],
                                 [llvm_i64_ty, llvm_i64_ty], []>;
  def int_x86_vmwrite32 : Intrinsic<[llvm_i8_ty],
                                   [llvm_i32_ty, llvm_i32_ty], []>;

  // Register VMREAD returns {value, status}. On VMfail, value is the supplied
  // prior destination; no memory access or undefined SSA value is introduced.
  def int_x86_vmread_reg : Intrinsic<[llvm_i64_ty, llvm_i8_ty],
                                    [llvm_i64_ty, llvm_i64_ty], []>;
  def int_x86_vmread_reg32 : Intrinsic<[llvm_i32_ty, llvm_i8_ty],
                                      [llvm_i32_ty, llvm_i32_ty], []>;
  // VMWRITE owns the source read and its fault ordering. An ordinary load
  // followed by the register API is not equivalent to the memory instruction.
  def int_x86_vmwrite_mem : Intrinsic<[llvm_i8_ty],
                                     [llvm_i64_ty, llvm_ptr_ty], []>;
  def int_x86_vmwrite_mem32 : Intrinsic<[llvm_i8_ty],
                                       [llvm_i32_ty, llvm_ptr_ty], []>;

  // VMX management uses an m64 physical-address operand in either mode. Keep
  // that access in the instruction, rather than loading the address in IR.
  def int_x86_vmclear : Intrinsic<[llvm_i8_ty], [llvm_ptr_ty], []>;
  def int_x86_vmptrld : Intrinsic<[llvm_i8_ty], [llvm_ptr_ty], []>;
  def int_x86_vmptrst : Intrinsic<[], [llvm_ptr_ty], []>;
  def int_x86_vmxon : Intrinsic<[llvm_i8_ty], [llvm_ptr_ty], []>;
  def int_x86_vmxoff : Intrinsic<[], [], []>;
  // Unlike the compatibility void API, retain VMfail under SMM dual-monitor
  // treatment. Status uses the same 0 / ZF / CF encoding as other VMX calls.
  def int_x86_vmxoff_status : Intrinsic<[llvm_i8_ty], [], []>;
  // Successful VM entry transfers control through the VMCS. These return a
  // completion status only when the instruction falls through on VMfail.
  def int_x86_vmlaunch : Intrinsic<[llvm_i8_ty], [], []>;
  def int_x86_vmresume : Intrinsic<[llvm_i8_ty], [], []>;

  // Translation invalidation keeps the complete mode-sized type selector and
  // the instruction-owned m128 descriptor access. Status uses the VMX encoding
  // above; no part of the descriptor is speculatively loaded by the compiler.
  def int_x86_invept : Intrinsic<[llvm_i8_ty],
                                [llvm_i64_ty, llvm_ptr_ty], []>;
  def int_x86_invept32 : Intrinsic<[llvm_i8_ty],
                                  [llvm_i32_ty, llvm_ptr_ty], []>;
  def int_x86_invvpid : Intrinsic<[llvm_i8_ty],
                                 [llvm_i64_ty, llvm_ptr_ty], []>;
  def int_x86_invvpid32 : Intrinsic<[llvm_i8_ty],
                                   [llvm_i32_ty, llvm_ptr_ty], []>;
}


// Explicit VMX memory addressing. The integer offset is truncated to the
// constant address width before native segment-base addition. The final
// immediate is zero (DS default) or an architectural segment prefix byte.
// Memory access, privilege checks and VMfail ordering remain instruction-owned.
let TargetPrefix = "x86" in {
  def int_x86_vmread_address : Intrinsic<[llvm_i8_ty],
      [llvm_i64_ty, llvm_i64_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_vmwrite_mem_address : Intrinsic<[llvm_i8_ty],
      [llvm_i64_ty, llvm_i64_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_invept_address : Intrinsic<[llvm_i8_ty],
      [llvm_i64_ty, llvm_i64_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_invvpid_address : Intrinsic<[llvm_i8_ty],
      [llvm_i64_ty, llvm_i64_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_vmclear_address : Intrinsic<[llvm_i8_ty],
      [llvm_i64_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_vmptrld_address : Intrinsic<[llvm_i8_ty],
      [llvm_i64_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_vmptrst_address : Intrinsic<[],
      [llvm_i64_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_vmxon_address : Intrinsic<[llvm_i8_ty],
      [llvm_i64_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_vmread_address32 : Intrinsic<[llvm_i8_ty],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_vmwrite_mem_address32 : Intrinsic<[llvm_i8_ty],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_invept_address32 : Intrinsic<[llvm_i8_ty],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_invvpid_address32 : Intrinsic<[llvm_i8_ty],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_vmclear_address32 : Intrinsic<[llvm_i8_ty],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_vmptrld_address32 : Intrinsic<[llvm_i8_ty],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_vmptrst_address32 : Intrinsic<[],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_vmxon_address32 : Intrinsic<[llvm_i8_ty],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
}

//===----------------------------------------------------------------------===//
// Segment selector moves. The immediate register number is the architectural
// encoding: ES=0, CS=1, SS=2, DS=3, FS=4, GS=5. CS is read-only. Memory forms
// keep the exact two-byte access inside the MOV; writes also own descriptor
// reads, accessed-bit updates and installation of the hidden segment state.
// These are ordered ambient-state operations in 16/32/64-bit code. Protected
// code16 uses the 32-bit stack/pointer ABI and compiler-selected addressing.
// Callers must preserve their ABI's segment/TLS/stack invariants. MOV SS inhibits
// events at the next machine instruction boundary, whose instruction is
// compiler-chosen; this API does not promise a coupled stack switch.
let TargetPrefix = "x86" in {
  def int_x86_readseg : Intrinsic<[llvm_i16_ty], [llvm_i32_ty],
      [ImmArg<ArgIndex<0>>]>;
  def int_x86_readseg_mem : Intrinsic<[], [llvm_i32_ty, llvm_ptr_ty],
      [ImmArg<ArgIndex<0>>]>;
  def int_x86_writeseg : Intrinsic<[], [llvm_i32_ty, llvm_i16_ty],
      [ImmArg<ArgIndex<0>>]>;
  def int_x86_writeseg_mem : Intrinsic<[], [llvm_i32_ty, llvm_ptr_ty],
      [ImmArg<ArgIndex<0>>]>;
}

// Coupled far-pointer loads. The packed image holds a 16/32/64-bit offset
// followed immediately by a 16-bit selector. Hardware owns the descriptor
// validation, accessed-bit update and segment installation before returning
// the offset. These are ambient segment-state operations, not ordinary loads.
// LDS/LES require 16/32-bit code; 64-bit results require 64-bit code. Protected
// code16 uses the 32-bit stack/pointer ABI and compiler-selected addressing.
// The caller must preserve the compiler ABI's segment invariants;
// in particular this is not a stack-switch or a TLS-restoration interface.
// The pointer uses compiler-selected addressing; an original binary's source
// segment, address-size prefix and default-stack fault provenance are not inputs.
let TargetPrefix = "x86" in {
  def int_x86_lds16 : ClangBuiltin<"__builtin_ia32_lds16">,
      Intrinsic<[llvm_i16_ty], [llvm_ptr_ty], []>;
  def int_x86_lds32 : ClangBuiltin<"__builtin_ia32_lds32">,
      Intrinsic<[llvm_i32_ty], [llvm_ptr_ty], []>;
  def int_x86_les16 : ClangBuiltin<"__builtin_ia32_les16">,
      Intrinsic<[llvm_i16_ty], [llvm_ptr_ty], []>;
  def int_x86_les32 : ClangBuiltin<"__builtin_ia32_les32">,
      Intrinsic<[llvm_i32_ty], [llvm_ptr_ty], []>;
  def int_x86_lss16 : ClangBuiltin<"__builtin_ia32_lss16">,
      Intrinsic<[llvm_i16_ty], [llvm_ptr_ty], []>;
  def int_x86_lss32 : ClangBuiltin<"__builtin_ia32_lss32">,
      Intrinsic<[llvm_i32_ty], [llvm_ptr_ty], []>;
  def int_x86_lss64 : ClangBuiltin<"__builtin_ia32_lss64">,
      Intrinsic<[llvm_i64_ty], [llvm_ptr_ty], []>;
  def int_x86_lfs16 : ClangBuiltin<"__builtin_ia32_lfs16">,
      Intrinsic<[llvm_i16_ty], [llvm_ptr_ty], []>;
  def int_x86_lfs32 : ClangBuiltin<"__builtin_ia32_lfs32">,
      Intrinsic<[llvm_i32_ty], [llvm_ptr_ty], []>;
  def int_x86_lfs64 : ClangBuiltin<"__builtin_ia32_lfs64">,
      Intrinsic<[llvm_i64_ty], [llvm_ptr_ty], []>;
  def int_x86_lgs16 : ClangBuiltin<"__builtin_ia32_lgs16">,
      Intrinsic<[llvm_i16_ty], [llvm_ptr_ty], []>;
  def int_x86_lgs32 : ClangBuiltin<"__builtin_ia32_lgs32">,
      Intrinsic<[llvm_i32_ty], [llvm_ptr_ty], []>;
  def int_x86_lgs64 : ClangBuiltin<"__builtin_ia32_lgs64">,
      Intrinsic<[llvm_i64_ty], [llvm_ptr_ty], []>;
}

//===----------------------------------------------------------------------===//
// Descriptor queries return {value, ZF}. ZF=1 means the native LAR/LSL
// succeeded; ZF=0 returns the supplied prior destination. Memory forms own
// their m16 selector read, including fault ordering. Result width names the
// operand size, not the code mode; only 64-bit results require 64-bit mode.
// No descriptor, privilege or reserved-bit semantics are synthesized in IR.
let TargetPrefix = "x86" in {
  def int_x86_lar_reg16 : Intrinsic<[llvm_i16_ty, llvm_i8_ty],
      [llvm_i16_ty, llvm_i16_ty], []>;
  def int_x86_lar_mem16 : Intrinsic<[llvm_i16_ty, llvm_i8_ty],
      [llvm_ptr_ty, llvm_i16_ty], []>;
  def int_x86_lar_reg32 : Intrinsic<[llvm_i32_ty, llvm_i8_ty],
      [llvm_i16_ty, llvm_i32_ty], []>;
  def int_x86_lar_mem32 : Intrinsic<[llvm_i32_ty, llvm_i8_ty],
      [llvm_ptr_ty, llvm_i32_ty], []>;
  def int_x86_lar_reg64 : Intrinsic<[llvm_i64_ty, llvm_i8_ty],
      [llvm_i16_ty, llvm_i64_ty], []>;
  def int_x86_lar_mem64 : Intrinsic<[llvm_i64_ty, llvm_i8_ty],
      [llvm_ptr_ty, llvm_i64_ty], []>;
  def int_x86_lsl_reg16 : Intrinsic<[llvm_i16_ty, llvm_i8_ty],
      [llvm_i16_ty, llvm_i16_ty], []>;
  def int_x86_lsl_mem16 : Intrinsic<[llvm_i16_ty, llvm_i8_ty],
      [llvm_ptr_ty, llvm_i16_ty], []>;
  def int_x86_lsl_reg32 : Intrinsic<[llvm_i32_ty, llvm_i8_ty],
      [llvm_i16_ty, llvm_i32_ty], []>;
  def int_x86_lsl_mem32 : Intrinsic<[llvm_i32_ty, llvm_i8_ty],
      [llvm_ptr_ty, llvm_i32_ty], []>;
  def int_x86_lsl_reg64 : Intrinsic<[llvm_i64_ty, llvm_i8_ty],
      [llvm_i16_ty, llvm_i64_ty], []>;
  def int_x86_lsl_mem64 : Intrinsic<[llvm_i64_ty, llvm_i8_ty],
      [llvm_ptr_ty, llvm_i64_ty], []>;
  // Compatibility with NeverC's __segmentlimit: the result is unspecified
  // when the selector is inaccessible. Use lsl.reg32 for explicit failure
  // preservation and a success flag. The query remains ordered and observable.
  def int_x86_lsl : Intrinsic<[llvm_i32_ty], [llvm_i32_ty], []>;
  // BOUND is an ordered, potentially faulting native access. The lower check
  // can fault before the upper element is accessed; it is not a pair load.
  // The register is read-only and FLAGS are preserved. The CPU also owns MPX
  // status changes on #BR. No memory/speculation attributes weaken this boundary.
  def int_x86_bound16 : ClangBuiltin<"__builtin_ia32_bound16">,
      Intrinsic<[], [llvm_i16_ty, llvm_ptr_ty], []>;
  def int_x86_bound32 : ClangBuiltin<"__builtin_ia32_bound32">,
      Intrinsic<[], [llvm_i32_ty, llvm_ptr_ty], []>;
  // Explicit address width and segment prefix use the native address contract.
  // These APIs have a 32-bit offset/stack ABI in either code16 or code32.
  def int_x86_bound16_address32 :
      ClangBuiltin<"__builtin_ia32_bound16_address32">,
      Intrinsic<[], [llvm_i16_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
                [ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_bound32_address32 :
      ClangBuiltin<"__builtin_ia32_bound32_address32">,
      Intrinsic<[], [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
                [ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;

  // ARPL is available in protected 16/32-bit code, with a 32-bit pointer ABI.
  // Its register form returns the adjusted destination and ZF. Memory owns m16
  // read and conditional write; it must not become an ordinary load/store.
  def int_x86_arpl_reg : Intrinsic<[llvm_i16_ty, llvm_i8_ty],
      [llvm_i16_ty, llvm_i16_ty], []>;
  def int_x86_arpl_mem : ClangBuiltin<"__builtin_ia32_arpl_mem">,
      Intrinsic<[llvm_i8_ty], [llvm_ptr_ty, llvm_i16_ty], []>;
  def int_x86_arpl_mem_address32 :
      ClangBuiltin<"__builtin_ia32_arpl_mem_address32">,
      Intrinsic<[llvm_i8_ty],
                [llvm_i32_ty, llvm_i16_ty, llvm_i32_ty, llvm_i32_ty],
                [ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
}

//===----------------------------------------------------------------------===//
// Explicit descriptor-memory addressing uses the same offset, width and
// segment-prefix contract as VMX. The last query operand is the prior result;
// failed queries preserve it and still return the real ZF. The address32
// suffix selects the 32-bit stack/pointer ABI in protected code16/code32,
// independently of the result operand size or the explicit address width.
let TargetPrefix = "x86" in {
  def int_x86_lar_mem16_address :
      Intrinsic<[llvm_i16_ty, llvm_i8_ty],
                [llvm_i64_ty, llvm_i32_ty, llvm_i32_ty, llvm_i16_ty],
                [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_lar_mem16_address32 :
      Intrinsic<[llvm_i16_ty, llvm_i8_ty],
                [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i16_ty],
                [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_lar_mem32_address :
      Intrinsic<[llvm_i32_ty, llvm_i8_ty],
                [llvm_i64_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
                [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_lar_mem32_address32 :
      Intrinsic<[llvm_i32_ty, llvm_i8_ty],
                [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
                [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_lar_mem64_address :
      Intrinsic<[llvm_i64_ty, llvm_i8_ty],
                [llvm_i64_ty, llvm_i32_ty, llvm_i32_ty, llvm_i64_ty],
                [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_lsl_mem16_address :
      Intrinsic<[llvm_i16_ty, llvm_i8_ty],
                [llvm_i64_ty, llvm_i32_ty, llvm_i32_ty, llvm_i16_ty],
                [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_lsl_mem16_address32 :
      Intrinsic<[llvm_i16_ty, llvm_i8_ty],
                [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i16_ty],
                [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_lsl_mem32_address :
      Intrinsic<[llvm_i32_ty, llvm_i8_ty],
                [llvm_i64_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
                [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_lsl_mem32_address32 :
      Intrinsic<[llvm_i32_ty, llvm_i8_ty],
                [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
                [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_lsl_mem64_address :
      Intrinsic<[llvm_i64_ty, llvm_i8_ty],
                [llvm_i64_ty, llvm_i32_ty, llvm_i32_ty, llvm_i64_ty],
                [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_lkgs_address : Intrinsic<[],
      [llvm_i64_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
}

//===----------------------------------------------------------------------===//
// Bounded processor-state effects. These preserve native privilege, feature
// and descriptor validation. HRESET's ignored imm8 is emitted as zero.
// INVLPGB passes the complete rAX control/address, EDX identifiers and ECX
// count/page-size operands; its address is not an ordinary memory pointer.
let TargetPrefix = "x86" in {
  def int_x86_hreset : ClangBuiltin<"__builtin_ia32_hreset">,
      Intrinsic<[], [llvm_i32_ty], []>;
  def int_x86_invlpgb : Intrinsic<[],
      [llvm_i64_ty, llvm_i32_ty, llvm_i32_ty], []>;
  def int_x86_invlpgb32 : Intrinsic<[],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty], []>;
  // Long-mode address-size override: EAX carries address/control, while EDX
  // and ECX retain their complete 32-bit identifiers and count operands.
  def int_x86_invlpgb_addr32 : Intrinsic<[],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty], []>;
  // The compatibility interface selects CPU-only synchronization (rAX = 0).
  // EnhancedTlbi also consumes rAX: bit 0 requests IOMMU completion, while
  // reserved bits retain the processor's #GP behavior. Do not mask them.
  def int_x86_tlbsync : Intrinsic<[], [], []>;
  def int_x86_tlbsync_control32 : Intrinsic<[], [llvm_i32_ty], []>;
  def int_x86_tlbsync_control64 : Intrinsic<[], [llvm_i64_ty], []>;
  // LKGS is a long-mode operation. Its memory form owns the m16 selector read.
  def int_x86_lkgs_reg : Intrinsic<[], [llvm_i16_ty], []>;
  def int_x86_lkgs_mem : Intrinsic<[], [llvm_ptr_ty], []>;

  // Bounded SVM effects: physical VMCB addresses and linear INVLPGA addresses
  // are integers, never compiler-dereferenced pointers. These forms use the
  // code mode's default address size; the 32 forms require 32-bit mode.
  // Explicit software-managed state around one VMRUN. The 144-byte context
  // has {VMCB physical address, guest XSAVE address, host XSAVE scratch address,
  // XSAVE mask, RBX, RCX, RDX, RSI, RDI, RBP, R8..R15}, all u64 fields.
  // Address width is 32 or 64 in long mode. The mask must cover XCR0 and remain
  // enabled across the guest; both 64-byte-aligned buffers use standard XSAVE
  // format and have CPUID-sized storage. Supervisor state, VMLOAD/VMSAVE,
  // host HSAVE/GIF setup and intercept policy remain the VMM's responsibility.
  // The guest must retain the host's software-managed system ABI. This is a
  // returning transition, not a normal call to the guest entry point.
  def int_x86_vmrun_context : Intrinsic<[], [llvm_ptr_ty, llvm_i32_ty],
      [IntrConvergent, IntrNoDuplicate, ImmArg<ArgIndex<1>>]>;
  def int_x86_vmload : Intrinsic<[], [llvm_i64_ty], []>;
  def int_x86_vmload32 : Intrinsic<[], [llvm_i32_ty], []>;
  def int_x86_vmsave : Intrinsic<[], [llvm_i64_ty], []>;
  def int_x86_vmsave32 : Intrinsic<[], [llvm_i32_ty], []>;
  def int_x86_invlpga : Intrinsic<[], [llvm_i64_ty, llvm_i32_ty], []>;
  def int_x86_invlpga32 : Intrinsic<[], [llvm_i32_ty, llvm_i32_ty], []>;
  // Explicit address-size overrides: addr32 requires long mode; addr16
  // requires i386 mode. Only the addressed low bits are supplied to rAX.
  def int_x86_vmload_addr16 : Intrinsic<[], [llvm_i16_ty], []>;
  def int_x86_vmload_addr32 : Intrinsic<[], [llvm_i32_ty], []>;
  def int_x86_vmsave_addr16 : Intrinsic<[], [llvm_i16_ty], []>;
  def int_x86_vmsave_addr32 : Intrinsic<[], [llvm_i32_ty], []>;
  def int_x86_invlpga_addr16 : Intrinsic<[], [llvm_i16_ty, llvm_i32_ty], []>;
  def int_x86_invlpga_addr32 : Intrinsic<[], [llvm_i32_ty, llvm_i32_ty], []>;
  def int_x86_stgi : Intrinsic<[], [], []>;
  def int_x86_clgi : Intrinsic<[], [], []>;
  // EAX is a physical SLB address, not a compiler-dereferenced pointer.
  // SKINIT resets processor state and transfers into the secure loader; no
  // normal continuation in the calling function retains its old ABI state.
  def int_x86_skinit : Intrinsic<[], [llvm_i32_ty],
      [IntrNoReturn, IntrConvergent, IntrNoDuplicate]>;
  def int_x86_swapgs : Intrinsic<[], [], []>;
  def int_x86_clac : Intrinsic<[], [], []>;
  def int_x86_stac : Intrinsic<[], [], []>;
  // HLT resumes at the following instruction after a returning interrupt.
  def int_x86_hlt : Intrinsic<[], [], []>;
  // VMFUNC leaf 0 only: EAX=0, complete ECX EPTP-list index. No invented
  // VMfail status or contract for future leaves with other register effects.
  def int_x86_vmfunc_eptp_switch : Intrinsic<[], [llvm_i32_ty], []>;
}

//===----------------------------------------------------------------------===//
// MPX operations use the architectural bounds bank, never vector SSA bounds.
// Register indices and memory controls are constants. Memory/table accesses,
// enable checks, #BR and fault partial progress belong to the native operation.
// The address control selects the encoding (32/64 in long mode, 32 in i386).
// MPX ignores 67H in long mode: every supplied address bit remains significant.
// BNDMK takes the lower bound and inclusive upper address, not its complement.
// BNDLDX/STX take base+displacement and the unscaled pointer-comparison value.
// They access the bounds tables, not the supplied pointer address.
let TargetPrefix = "x86" in {
  // Original near-transfer bounds effect: 0 initializes only when MPX is
  // enabled and BNDPRESERVE=0; 1 preserves. Compiler-created transfers in
  // either function preserve bounds. These APIs support 32- and 64-bit mode.
  def int_x86_bnd_branch : Intrinsic<[], [llvm_i32_ty],
      [ImmArg<ArgIndex<0>>]>;
  def int_x86_bndmov_reg : Intrinsic<[], [llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<1>>]>;
  def int_x86_bndcl_reg : Intrinsic<[], [llvm_i32_ty, llvm_i64_ty],
      [ImmArg<ArgIndex<0>>]>;
  def int_x86_bndcu_reg : Intrinsic<[], [llvm_i32_ty, llvm_i64_ty],
      [ImmArg<ArgIndex<0>>]>;
  def int_x86_bndcn_reg : Intrinsic<[], [llvm_i32_ty, llvm_i64_ty],
      [ImmArg<ArgIndex<0>>]>;
  def int_x86_bndmov_load : Intrinsic<[],
      [llvm_i32_ty, llvm_i64_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_bndmov_store : Intrinsic<[],
      [llvm_i32_ty, llvm_i64_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_bndmov_store_lock : Intrinsic<[],
      [llvm_i32_ty, llvm_i64_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_bndcl_address : Intrinsic<[],
      [llvm_i32_ty, llvm_i64_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_bndcu_address : Intrinsic<[],
      [llvm_i32_ty, llvm_i64_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_bndcn_address : Intrinsic<[],
      [llvm_i32_ty, llvm_i64_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_bndmk : Intrinsic<[],
      [llvm_i32_ty, llvm_i64_ty, llvm_i64_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<3>>, ImmArg<ArgIndex<4>>]>;
  def int_x86_bndldx : Intrinsic<[],
      [llvm_i32_ty, llvm_i64_ty, llvm_i64_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<3>>, ImmArg<ArgIndex<4>>]>;
  def int_x86_bndstx : Intrinsic<[],
      [llvm_i32_ty, llvm_i64_ty, llvm_i64_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<3>>, ImmArg<ArgIndex<4>>]>;
  def int_x86_bndcl_reg32 : Intrinsic<[], [llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<0>>]>;
  def int_x86_bndcu_reg32 : Intrinsic<[], [llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<0>>]>;
  def int_x86_bndcn_reg32 : Intrinsic<[], [llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<0>>]>;
  def int_x86_bndmov_load32 : Intrinsic<[],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_bndmov_store32 : Intrinsic<[],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_bndmov_store_lock32 : Intrinsic<[],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_bndcl_address32 : Intrinsic<[],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_bndcu_address32 : Intrinsic<[],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_bndcn_address32 : Intrinsic<[],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_bndmk32 : Intrinsic<[],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<3>>, ImmArg<ArgIndex<4>>]>;
  def int_x86_bndldx32 : Intrinsic<[],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<3>>, ImmArg<ArgIndex<4>>]>;
  def int_x86_bndstx32 : Intrinsic<[],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<3>>, ImmArg<ArgIndex<4>>]>;
}

//===----------------------------------------------------------------------===//
// Descriptor and machine-state instructions. All operations are ordered
// ambient effects, including dead reads and failed VERR/VERW checks. Verify
// returns native ZF (1 = accessible). Register read widths are operand sizes;
// upper bits retain the processor's native behavior. Memory forms access
// exactly m16 and must not be rewritten as ordinary C/IR loads or stores.
let TargetPrefix = "x86" in {
  def int_x86_verr_reg : Intrinsic<[llvm_i8_ty], [llvm_i16_ty], []>;
  def int_x86_verr_mem : Intrinsic<[llvm_i8_ty], [llvm_ptr_ty], []>;
  def int_x86_verw_reg : Intrinsic<[llvm_i8_ty], [llvm_i16_ty], []>;
  def int_x86_verw_mem : Intrinsic<[llvm_i8_ty], [llvm_ptr_ty], []>;
  def int_x86_sldt_reg16 : Intrinsic<[llvm_i16_ty], [], []>;
  def int_x86_sldt_reg32 : Intrinsic<[llvm_i32_ty], [], []>;
  def int_x86_sldt_reg64 : Intrinsic<[llvm_i64_ty], [], []>;
  def int_x86_sldt_mem : Intrinsic<[], [llvm_ptr_ty], []>;
  def int_x86_str_reg16 : Intrinsic<[llvm_i16_ty], [], []>;
  def int_x86_str_reg32 : Intrinsic<[llvm_i32_ty], [], []>;
  def int_x86_str_reg64 : Intrinsic<[llvm_i64_ty], [], []>;
  def int_x86_str_mem : Intrinsic<[], [llvm_ptr_ty], []>;
  def int_x86_smsw_reg16 : Intrinsic<[llvm_i16_ty], [], []>;
  def int_x86_smsw_reg32 : Intrinsic<[llvm_i32_ty], [], []>;
  def int_x86_smsw_reg64 : Intrinsic<[llvm_i64_ty], [], []>;
  def int_x86_smsw_mem : Intrinsic<[], [llvm_ptr_ty], []>;
  def int_x86_lldt_reg : Intrinsic<[], [llvm_i16_ty], []>;
  def int_x86_lldt_mem : Intrinsic<[], [llvm_ptr_ty], []>;
  def int_x86_ltr_reg : Intrinsic<[], [llvm_i16_ty], []>;
  def int_x86_ltr_mem : Intrinsic<[], [llvm_ptr_ty], []>;
  def int_x86_lmsw_reg : Intrinsic<[], [llvm_i16_ty], []>;
  def int_x86_lmsw_mem : Intrinsic<[], [llvm_ptr_ty], []>;
  def int_x86_invd : Intrinsic<[], [], []>;
}

// Explicit descriptor-state addresses retain native fault ordering. The
// address32 suffix selects the 32-bit stack/pointer ABI in protected code16
// and code32; the separate address width and
// segment controls are architectural constants. The four *16.address32 APIs
// also retain the legacy 16-bit descriptor-table operand-size attribute.
let TargetPrefix = "x86" in {
  def int_x86_verr_mem_address : Intrinsic<[llvm_i8_ty],
      [llvm_i64_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_verr_mem_address32 : Intrinsic<[llvm_i8_ty],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_verw_mem_address : Intrinsic<[llvm_i8_ty],
      [llvm_i64_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_verw_mem_address32 : Intrinsic<[llvm_i8_ty],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_sldt_mem_address : Intrinsic<[],
      [llvm_i64_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_sldt_mem_address32 : Intrinsic<[],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_str_mem_address : Intrinsic<[],
      [llvm_i64_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_str_mem_address32 : Intrinsic<[],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_smsw_mem_address : Intrinsic<[],
      [llvm_i64_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_smsw_mem_address32 : Intrinsic<[],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_lldt_mem_address : Intrinsic<[],
      [llvm_i64_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_lldt_mem_address32 : Intrinsic<[],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_ltr_mem_address : Intrinsic<[],
      [llvm_i64_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_ltr_mem_address32 : Intrinsic<[],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_lmsw_mem_address : Intrinsic<[],
      [llvm_i64_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_lmsw_mem_address32 : Intrinsic<[],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_sgdt_address : Intrinsic<[],
      [llvm_i64_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_sgdt_address32 : Intrinsic<[],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_sidt_address : Intrinsic<[],
      [llvm_i64_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_sidt_address32 : Intrinsic<[],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_lgdt_address : Intrinsic<[],
      [llvm_i64_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_lgdt_address32 : Intrinsic<[],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_lidt_address : Intrinsic<[],
      [llvm_i64_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_lidt_address32 : Intrinsic<[],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_invlpg_address : Intrinsic<[],
      [llvm_i64_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_invlpg_address32 : Intrinsic<[],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_sgdt16_address32 : Intrinsic<[],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_sidt16_address32 : Intrinsic<[],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_lgdt16_address32 : Intrinsic<[],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_lidt16_address32 : Intrinsic<[],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
}

//===----------------------------------------------------------------------===//
// SGX supervisor/VMM fallthrough: {rAX, rBX, rCX, rDX, CF | (ZF << 1)}.
// Inputs/outputs retain their full code-mode width. EAX selects the leaf;
// all implicit memory accesses and feature/privilege checks stay native.
// The flag byte is an architectural status only for flag-writing leaves;
// preserving leaves expose unmodelled incoming machine flags. These APIs do
// not provide ENCLU entry/exit/resume or an enclave continuation ABI.
let TargetPrefix = "x86" in {
  def int_x86_encls : Intrinsic<
      [llvm_i64_ty, llvm_i64_ty, llvm_i64_ty, llvm_i64_ty, llvm_i8_ty],
      [llvm_i64_ty, llvm_i64_ty, llvm_i64_ty, llvm_i64_ty], []>;
  def int_x86_enclv : Intrinsic<
      [llvm_i64_ty, llvm_i64_ty, llvm_i64_ty, llvm_i64_ty, llvm_i8_ty],
      [llvm_i64_ty, llvm_i64_ty, llvm_i64_ty, llvm_i64_ty], []>;
  def int_x86_encls32 : Intrinsic<
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i8_ty],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty], []>;
  def int_x86_enclv32 : Intrinsic<
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i8_ty],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty], []>;

  // ENCLU's fallthrough leaves use the same register/status transport. The
  // first input is a constant natural-width rAX whose low 32 bits select a
  // supported leaf: EREPORT, EGETKEY, EACCEPT, EMODPE, EACCEPTCOPY,
  // EVERIFYREPORT2, EDECCSSA, EREPORT2 or EGETKEY256 (0, 1, 5..11).
  // Reject entry/exit/resume and unknown leaves; they cannot be represented
  // by a returning call with this register set. Preserved incoming flags are
  // not inputs to this API, so their bits in the status byte are unspecified.
  def int_x86_enclu_bounded : Intrinsic<
      [llvm_i64_ty, llvm_i64_ty, llvm_i64_ty, llvm_i64_ty, llvm_i8_ty],
      [llvm_i64_ty, llvm_i64_ty, llvm_i64_ty, llvm_i64_ty],
      [ImmArg<ArgIndex<0>>]>;
  def int_x86_enclu_bounded32 : Intrinsic<
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i8_ty],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<0>>]>;

  // GETSEC leaves 0, 6, 7 and 8 fall through on the issuing processor.
  // Transport every natural-width rAX/rBX/rCX/rDX input and result, including
  // preserved registers on leaf-dependent paths. The constant first input's
  // low EAX selects the leaf. Flags are preserved by these native leaves;
  // no incoming compiler arithmetic flags are part of this API. Processor,
  // chipset, privilege and measured-environment validation stays native.
  def int_x86_getsec_bounded : Intrinsic<
      [llvm_i64_ty, llvm_i64_ty, llvm_i64_ty, llvm_i64_ty],
      [llvm_i64_ty, llvm_i64_ty, llvm_i64_ty, llvm_i64_ty],
      [ImmArg<ArgIndex<0>>]>;
  def int_x86_getsec_bounded32 : Intrinsic<
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<0>>]>;

  // Explicit arithmetic flags on entry and completion. The indivisible
  // operation restores CF/PF/AF/ZF/SF/OF before the native instruction, then
  // captures all six before compiler arithmetic. The i16 status uses mask
  // 0xd501 (LAHF in AH, OF in bit zero). Other status-word bits are ignored
  // on input and zero on output.
  // Leaf admission and full natural-width register transport match the
  // bounded interfaces above. These are not nonlocal continuation APIs.
  def int_x86_enclu_bounded_state : Intrinsic<
      [llvm_i64_ty, llvm_i64_ty, llvm_i64_ty, llvm_i64_ty, llvm_i16_ty],
      [llvm_i64_ty, llvm_i64_ty, llvm_i64_ty, llvm_i64_ty, llvm_i16_ty],
      [ImmArg<ArgIndex<0>>]>;
  def int_x86_enclu_bounded_state32 : Intrinsic<
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i16_ty],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i16_ty],
      [ImmArg<ArgIndex<0>>]>;
  def int_x86_getsec_bounded_state : Intrinsic<
      [llvm_i64_ty, llvm_i64_ty, llvm_i64_ty, llvm_i64_ty, llvm_i16_ty],
      [llvm_i64_ty, llvm_i64_ty, llvm_i64_ty, llvm_i64_ty, llvm_i16_ty],
      [ImmArg<ArgIndex<0>>]>;
  def int_x86_getsec_bounded_state32 : Intrinsic<
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i16_ty],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i16_ty],
      [ImmArg<ArgIndex<0>>]>;
}

//===----------------------------------------------------------------------===//
// FLAGS.
let TargetPrefix = "x86" in {
  def int_x86_flags_read_u16 : ClangBuiltin<"__builtin_ia32_readeflags_u16">,
        Intrinsic<[llvm_i16_ty], [], []>;
  def int_x86_flags_read_u32 : ClangBuiltin<"__builtin_ia32_readeflags_u32">,
        Intrinsic<[llvm_i32_ty], [], []>;
  def int_x86_flags_read_u64 : ClangBuiltin<"__builtin_ia32_readeflags_u64">,
        Intrinsic<[llvm_i64_ty], [], []>;
  def int_x86_flags_write_u16 : ClangBuiltin<"__builtin_ia32_writeeflags_u16">,
        Intrinsic<[], [llvm_i16_ty], []>;
  def int_x86_flags_write_u32 : ClangBuiltin<"__builtin_ia32_writeeflags_u32">,
        Intrinsic<[], [llvm_i32_ty], []>;
  def int_x86_flags_write_u64 : ClangBuiltin<"__builtin_ia32_writeeflags_u64">,
        Intrinsic<[], [llvm_i64_ty], []>;
}

//===----------------------------------------------------------------------===//
// Read Time Stamp Counter.
let TargetPrefix = "x86" in {
  def int_x86_rdtsc : ClangBuiltin<"__builtin_ia32_rdtsc">,
              Intrinsic<[llvm_i64_ty], [], []>;
  def int_x86_rdtscp :
              Intrinsic<[llvm_i64_ty, llvm_i32_ty], [], []>;
}

// Read Performance-Monitoring Counter.
let TargetPrefix = "x86" in {
  def int_x86_rdpmc : ClangBuiltin<"__builtin_ia32_rdpmc">,
              Intrinsic<[llvm_i64_ty], [llvm_i32_ty], []>;
}

// Privileged model-specific registers. These remain ordered side effects even
// when a read result is unused. ECX selects the MSR and EDX:EAX carries its value
// in both 32-bit and 64-bit code modes.
let TargetPrefix = "x86" in {
  def int_x86_rdmsr : Intrinsic<[llvm_i64_ty], [llvm_i32_ty], []>;
  def int_x86_wrmsr : Intrinsic<[], [llvm_i32_ty, llvm_i64_ty], []>;
  def int_x86_wrmsrns : Intrinsic<[], [llvm_i32_ty, llvm_i64_ty], []>;

  // Long-mode list instructions own both linear memory tables, including
  // partial progress and fault ordering. Return the actual completion RCX;
  // the input mask must not be reused after the instruction updates it.
  def int_x86_rdmsrlist : Intrinsic<[llvm_i64_ty],
                                   [llvm_ptr_ty, llvm_ptr_ty, llvm_i64_ty], []>;
  def int_x86_wrmsrlist : Intrinsic<[llvm_i64_ty],
                                   [llvm_ptr_ty, llvm_ptr_ty, llvm_i64_ty], []>;

  def int_x86_clts : Intrinsic<[], [], []>;
}

// Ordered processor-state and port I/O operations. Pointer operands use the
// default address space; the descriptor-table access remains in the instruction.
let TargetPrefix = "x86" in {
  def int_x86_cli : Intrinsic<[], [], []>;
  def int_x86_sti : Intrinsic<[], [], []>;
  def int_x86_invlpg : Intrinsic<[], [llvm_ptr_ty], []>;
  def int_x86_sgdt : Intrinsic<[], [llvm_ptr_ty], []>;
  def int_x86_sidt : Intrinsic<[], [llvm_ptr_ty], []>;
  def int_x86_lgdt : Intrinsic<[], [llvm_ptr_ty], []>;
  def int_x86_lidt : Intrinsic<[], [llvm_ptr_ty], []>;
  def int_x86_inbyte : Intrinsic<[llvm_i8_ty], [llvm_i16_ty], []>;
  def int_x86_inword : Intrinsic<[llvm_i16_ty], [llvm_i16_ty], []>;
  def int_x86_indword : Intrinsic<[llvm_i32_ty], [llvm_i16_ty], []>;
  def int_x86_outbyte : Intrinsic<[], [llvm_i16_ty, llvm_i8_ty], []>;
  def int_x86_outword : Intrinsic<[], [llvm_i16_ty, llvm_i16_ty], []>;
  def int_x86_outdword : Intrinsic<[], [llvm_i16_ty, llvm_i32_ty], []>;
  // Write EAX/EBX/ECX/EDX results to four consecutive i32 slots.
  def int_x86_cpuidex : Intrinsic<[], [llvm_ptr_ty, llvm_i32_ty, llvm_i32_ty], []>;
}

// Control/debug register accesses are ordered, potentially trapping operations.
// The index is an encoding-time constant. Unsuffixed APIs require 64-bit mode;
// the 32-suffixed APIs require 32-bit mode. DR4/DR5 retain their architectural
// alias/fault behavior, and are not rewritten to DR6/DR7 by the compiler.
let TargetPrefix = "x86" in {
  def int_x86_readcr : Intrinsic<[llvm_i64_ty], [llvm_i32_ty],
                                 [ImmArg<ArgIndex<0>>]>;
  def int_x86_readcr32 : Intrinsic<[llvm_i32_ty], [llvm_i32_ty],
                                   [ImmArg<ArgIndex<0>>]>;
  def int_x86_readdr : Intrinsic<[llvm_i64_ty], [llvm_i32_ty],
                                 [ImmArg<ArgIndex<0>>]>;
  def int_x86_readdr32 : Intrinsic<[llvm_i32_ty], [llvm_i32_ty],
                                   [ImmArg<ArgIndex<0>>]>;
  def int_x86_writecr : Intrinsic<[], [llvm_i32_ty, llvm_i64_ty],
                                  [ImmArg<ArgIndex<0>>]>;
  def int_x86_writecr32 : Intrinsic<[], [llvm_i32_ty, llvm_i32_ty],
                                    [ImmArg<ArgIndex<0>>]>;
  def int_x86_writedr : Intrinsic<[], [llvm_i32_ty, llvm_i64_ty],
                                  [ImmArg<ArgIndex<0>>]>;
  def int_x86_writedr32 : Intrinsic<[], [llvm_i32_ty, llvm_i32_ty],
                                    [ImmArg<ArgIndex<0>>]>;
}

// Native REP string operations. These APIs preserve the instruction's memory
// accesses, direction flag and restart behavior; they are not memcpy/memset.
// The unsuffixed memory-string APIs use 64-bit pointers/counts in 64-bit mode.
// Their 32-suffixed counterparts require 32-bit mode. String port I/O follows
// the Microsoft builtin signature: an i16 port and an i32 element count in
// either mode, zero-extended to RCX in 64-bit mode.
let TargetPrefix = "x86" in {
  def int_x86_movsb : Intrinsic<[], [llvm_ptr_ty, llvm_ptr_ty, llvm_i64_ty], []>;
  def int_x86_movsw : Intrinsic<[], [llvm_ptr_ty, llvm_ptr_ty, llvm_i64_ty], []>;
  def int_x86_movsd_rep : Intrinsic<[], [llvm_ptr_ty, llvm_ptr_ty, llvm_i64_ty], []>;
  def int_x86_movsq : Intrinsic<[], [llvm_ptr_ty, llvm_ptr_ty, llvm_i64_ty], []>;
  def int_x86_movsb32 : Intrinsic<[], [llvm_ptr_ty, llvm_ptr_ty, llvm_i32_ty], []>;
  def int_x86_movsw32 : Intrinsic<[], [llvm_ptr_ty, llvm_ptr_ty, llvm_i32_ty], []>;
  def int_x86_movsd_rep32 : Intrinsic<[], [llvm_ptr_ty, llvm_ptr_ty, llvm_i32_ty], []>;
  def int_x86_stosb : Intrinsic<[], [llvm_ptr_ty, llvm_i8_ty, llvm_i64_ty], []>;
  def int_x86_stosw : Intrinsic<[], [llvm_ptr_ty, llvm_i16_ty, llvm_i64_ty], []>;
  def int_x86_stosd : Intrinsic<[], [llvm_ptr_ty, llvm_i32_ty, llvm_i64_ty], []>;
  def int_x86_stosq : Intrinsic<[], [llvm_ptr_ty, llvm_i64_ty, llvm_i64_ty], []>;
  def int_x86_stosb32 : Intrinsic<[], [llvm_ptr_ty, llvm_i8_ty, llvm_i32_ty], []>;
  def int_x86_stosw32 : Intrinsic<[], [llvm_ptr_ty, llvm_i16_ty, llvm_i32_ty], []>;
  def int_x86_stosd32 : Intrinsic<[], [llvm_ptr_ty, llvm_i32_ty, llvm_i32_ty], []>;
  def int_x86_inbytestring : Intrinsic<[], [llvm_i16_ty, llvm_ptr_ty, llvm_i32_ty], []>;
  def int_x86_inwordstring : Intrinsic<[], [llvm_i16_ty, llvm_ptr_ty, llvm_i32_ty], []>;
  def int_x86_indwordstring : Intrinsic<[], [llvm_i16_ty, llvm_ptr_ty, llvm_i32_ty], []>;
  def int_x86_outbytestring : Intrinsic<[], [llvm_i16_ty, llvm_ptr_ty, llvm_i32_ty], []>;
  def int_x86_outwordstring : Intrinsic<[], [llvm_i16_ty, llvm_ptr_ty, llvm_i32_ty], []>;
  def int_x86_outdwordstring : Intrinsic<[], [llvm_i16_ty, llvm_ptr_ty, llvm_i32_ty], []>;
}

// Explicit REP state. Natural-width inputs/outputs retain hardware partial-
// register behavior. DF is an explicit byte (nonzero means backward); normal
// completion restores ABI DF=0. Comparisons transport the six arithmetic flags
// as LAHF bits in AH and OF in bit 0, including zero-count and fault restart.
// See X86RepStringState.rst for input/result order and constant controls.
let TargetPrefix = "x86" in {
  def int_x86_rep_movs_state : Intrinsic<[llvm_i64_ty, llvm_i64_ty, llvm_i64_ty],
      [llvm_i64_ty, llvm_i64_ty, llvm_i64_ty, llvm_i8_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<4>>, ImmArg<ArgIndex<5>>, ImmArg<ArgIndex<6>>]>;
  def int_x86_rep_stos_state : Intrinsic<[llvm_i64_ty, llvm_i64_ty],
      [llvm_i64_ty, llvm_i64_ty, llvm_i64_ty, llvm_i8_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<4>>, ImmArg<ArgIndex<5>>]>;
  def int_x86_rep_lods_state : Intrinsic<[llvm_i64_ty, llvm_i64_ty, llvm_i64_ty],
      [llvm_i64_ty, llvm_i64_ty, llvm_i64_ty, llvm_i8_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<4>>, ImmArg<ArgIndex<5>>, ImmArg<ArgIndex<6>>]>;
  def int_x86_rep_cmps_state : Intrinsic<[llvm_i64_ty, llvm_i64_ty, llvm_i64_ty, llvm_i16_ty],
      [llvm_i64_ty, llvm_i64_ty, llvm_i64_ty, llvm_i8_ty, llvm_i16_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<5>>, ImmArg<ArgIndex<6>>, ImmArg<ArgIndex<7>>, ImmArg<ArgIndex<8>>]>;
  def int_x86_rep_scas_state : Intrinsic<[llvm_i64_ty, llvm_i64_ty, llvm_i16_ty],
      [llvm_i64_ty, llvm_i64_ty, llvm_i64_ty, llvm_i8_ty, llvm_i16_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<5>>, ImmArg<ArgIndex<6>>, ImmArg<ArgIndex<7>>]>;
  def int_x86_rep_ins_state : Intrinsic<[llvm_i64_ty, llvm_i64_ty],
      [llvm_i64_ty, llvm_i64_ty, llvm_i16_ty, llvm_i8_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<4>>, ImmArg<ArgIndex<5>>]>;
  def int_x86_rep_outs_state : Intrinsic<[llvm_i64_ty, llvm_i64_ty],
      [llvm_i64_ty, llvm_i64_ty, llvm_i16_ty, llvm_i8_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<4>>, ImmArg<ArgIndex<5>>, ImmArg<ArgIndex<6>>]>;
  def int_x86_rep_movs_state32 : Intrinsic<[llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i8_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<4>>, ImmArg<ArgIndex<5>>, ImmArg<ArgIndex<6>>]>;
  def int_x86_rep_stos_state32 : Intrinsic<[llvm_i32_ty, llvm_i32_ty],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i8_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<4>>, ImmArg<ArgIndex<5>>]>;
  def int_x86_rep_lods_state32 : Intrinsic<[llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i8_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<4>>, ImmArg<ArgIndex<5>>, ImmArg<ArgIndex<6>>]>;
  def int_x86_rep_cmps_state32 : Intrinsic<[llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i16_ty],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i8_ty, llvm_i16_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<5>>, ImmArg<ArgIndex<6>>, ImmArg<ArgIndex<7>>, ImmArg<ArgIndex<8>>]>;
  def int_x86_rep_scas_state32 : Intrinsic<[llvm_i32_ty, llvm_i32_ty, llvm_i16_ty],
      [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i8_ty, llvm_i16_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<5>>, ImmArg<ArgIndex<6>>, ImmArg<ArgIndex<7>>]>;
  def int_x86_rep_ins_state32 : Intrinsic<[llvm_i32_ty, llvm_i32_ty],
      [llvm_i32_ty, llvm_i32_ty, llvm_i16_ty, llvm_i8_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<4>>, ImmArg<ArgIndex<5>>]>;
  def int_x86_rep_outs_state32 : Intrinsic<[llvm_i32_ty, llvm_i32_ty],
      [llvm_i32_ty, llvm_i32_ty, llvm_i16_ty, llvm_i8_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<4>>, ImmArg<ArgIndex<5>>, ImmArg<ArgIndex<6>>]>;
}

// Read processor ID.
let TargetPrefix = "x86" in {
  def int_x86_rdpid : ClangBuiltin<"__builtin_ia32_rdpid">,
              Intrinsic<[llvm_i32_ty], [], []>;
}

// Native memory bit strings. The signed register index selects a complete
// word before or after the bit base. Preserve faults even for unused CF.
let TargetPrefix = "x86" in {
  foreach Bits = [16, 32, 64] in
    foreach Name = ["bt", "bts", "btr", "btc"] in
      def "int_x86_" # Name # "_mem" # Bits : Intrinsic<[llvm_i8_ty],
          [llvm_ptr_ty, !cast<LLVMType>("llvm_i" # Bits # "_ty")],
          [IntrConvergent, IntrNoDuplicate]>;
}

// Lock bit test.
let TargetPrefix = "x86" in {
  def int_x86_atomic_bts : Intrinsic<[llvm_anyint_ty], [llvm_ptr_ty, llvm_i8_ty],
                                     [ImmArg<ArgIndex<1>>]>;
  def int_x86_atomic_btc : Intrinsic<[llvm_anyint_ty], [llvm_ptr_ty, llvm_i8_ty],
                                     [ImmArg<ArgIndex<1>>]>;
  def int_x86_atomic_btr : Intrinsic<[llvm_anyint_ty], [llvm_ptr_ty, llvm_i8_ty],
                                     [ImmArg<ArgIndex<1>>]>;
  def int_x86_atomic_bts_rm  : Intrinsic<[llvm_i8_ty], [llvm_ptr_ty, llvm_anyint_ty],
                                         []>;
  def int_x86_atomic_btc_rm  : Intrinsic<[llvm_i8_ty], [llvm_ptr_ty, llvm_anyint_ty],
                                         []>;
  def int_x86_atomic_btr_rm  : Intrinsic<[llvm_i8_ty], [llvm_ptr_ty, llvm_anyint_ty],
                                         []>;


}

// Lock binary arith with CC.
let TargetPrefix = "x86" in {
  def int_x86_atomic_add_cc  : Intrinsic<[llvm_i8_ty], [llvm_ptr_ty, llvm_anyint_ty, llvm_i32_ty],
                                         [ImmArg<ArgIndex<2>>]>;
  def int_x86_atomic_sub_cc  : Intrinsic<[llvm_i8_ty], [llvm_ptr_ty, llvm_anyint_ty, llvm_i32_ty],
                                         [ImmArg<ArgIndex<2>>]>;
  def int_x86_atomic_or_cc  : Intrinsic<[llvm_i8_ty], [llvm_ptr_ty, llvm_anyint_ty, llvm_i32_ty],
                                         [ImmArg<ArgIndex<2>>]>;
  def int_x86_atomic_and_cc  : Intrinsic<[llvm_i8_ty], [llvm_ptr_ty, llvm_anyint_ty, llvm_i32_ty],
                                         [ImmArg<ArgIndex<2>>]>;
  def int_x86_atomic_xor_cc  : Intrinsic<[llvm_i8_ty], [llvm_ptr_ty, llvm_anyint_ty, llvm_i32_ty],
                                         [ImmArg<ArgIndex<2>>]>;
}

// Read Processor Register.
let TargetPrefix = "x86" in {
  def int_x86_rdpru : ClangBuiltin<"__builtin_ia32_rdpru">,
              Intrinsic<[llvm_i64_ty], [llvm_i32_ty], []>;
}

//===----------------------------------------------------------------------===//
// CET SS
let TargetPrefix = "x86" in {
  def int_x86_incsspd : ClangBuiltin<"__builtin_ia32_incsspd">,
              Intrinsic<[], [llvm_i32_ty], []>;
  def int_x86_incsspq : ClangBuiltin<"__builtin_ia32_incsspq">,
              Intrinsic<[], [llvm_i64_ty], []>;
  def int_x86_rdsspd : ClangBuiltin<"__builtin_ia32_rdsspd">,
              Intrinsic<[llvm_i32_ty], [llvm_i32_ty], []>;
  def int_x86_rdsspq : ClangBuiltin<"__builtin_ia32_rdsspq">,
              Intrinsic<[llvm_i64_ty], [llvm_i64_ty], []>;
  def int_x86_saveprevssp : ClangBuiltin<"__builtin_ia32_saveprevssp">,
              Intrinsic<[], [], []>;
  def int_x86_rstorssp : ClangBuiltin<"__builtin_ia32_rstorssp">,
              Intrinsic<[], [llvm_ptr_ty], []>;
  // These forms carry the restore-token alignment bit across lifted code.
  def int_x86_rstorssp_cf : ClangBuiltin<"__builtin_ia32_rstorssp_cf">,
              Intrinsic<[llvm_i8_ty], [llvm_ptr_ty], []>;
  def int_x86_saveprevssp_cf : ClangBuiltin<"__builtin_ia32_saveprevssp_cf">,
              Intrinsic<[], [llvm_i32_ty], []>;
  def int_x86_wrssd : ClangBuiltin<"__builtin_ia32_wrssd">,
              Intrinsic<[], [llvm_i32_ty, llvm_ptr_ty], []>;
  def int_x86_wrssq : ClangBuiltin<"__builtin_ia32_wrssq">,
              Intrinsic<[], [llvm_i64_ty, llvm_ptr_ty], []>;
  def int_x86_wrussd : ClangBuiltin<"__builtin_ia32_wrussd">,
              Intrinsic<[], [llvm_i32_ty, llvm_ptr_ty], []>;
  def int_x86_wrussq : ClangBuiltin<"__builtin_ia32_wrussq">,
              Intrinsic<[], [llvm_i64_ty, llvm_ptr_ty], []>;
  def int_x86_setssbsy : ClangBuiltin<"__builtin_ia32_setssbsy">,
              Intrinsic<[], [], []>;
  def int_x86_clrssbsy : ClangBuiltin<"__builtin_ia32_clrssbsy">,
              Intrinsic<[], [llvm_ptr_ty], []>;
  def int_x86_clrssbsy_cf : ClangBuiltin<"__builtin_ia32_clrssbsy_cf">,
              Intrinsic<[llvm_i8_ty], [llvm_ptr_ty], []>;
}

//===----------------------------------------------------------------------===//
// SSE1

// Arithmetic ops
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_sse_rcp_ss : ClangBuiltin<"__builtin_ia32_rcpss">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty], [llvm_v4f32_ty],
                            [IntrNoMem]>;
  def int_x86_sse_rcp_ps : ClangBuiltin<"__builtin_ia32_rcpps">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty], [llvm_v4f32_ty],
                            [IntrNoMem]>;
  def int_x86_sse_rsqrt_ss : ClangBuiltin<"__builtin_ia32_rsqrtss">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty], [llvm_v4f32_ty],
                            [IntrNoMem]>;
  def int_x86_sse_rsqrt_ps : ClangBuiltin<"__builtin_ia32_rsqrtps">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty], [llvm_v4f32_ty],
                            [IntrNoMem]>;
  def int_x86_sse_min_ss : ClangBuiltin<"__builtin_ia32_minss">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty], [llvm_v4f32_ty,
                             llvm_v4f32_ty], [IntrNoMem]>;
  def int_x86_sse_min_ps : ClangBuiltin<"__builtin_ia32_minps">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty], [llvm_v4f32_ty,
                             llvm_v4f32_ty], [IntrNoMem]>;
  def int_x86_sse_max_ss : ClangBuiltin<"__builtin_ia32_maxss">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty], [llvm_v4f32_ty,
                             llvm_v4f32_ty], [IntrNoMem]>;
  def int_x86_sse_max_ps : ClangBuiltin<"__builtin_ia32_maxps">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty], [llvm_v4f32_ty,
                             llvm_v4f32_ty], [IntrNoMem]>;
}

// Comparison ops
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_sse_cmp_ss : ClangBuiltin<"__builtin_ia32_cmpss">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty], [llvm_v4f32_ty,
                             llvm_v4f32_ty, llvm_i8_ty],
                            [IntrNoMem, ImmArg<ArgIndex<2>>]>;
  // NOTE: This comparison intrinsic is not used by clang as long as the
  //       distinction in signaling behaviour is not implemented.
  def int_x86_sse_cmp_ps :
      DefaultAttrsIntrinsic<[llvm_v4f32_ty], [llvm_v4f32_ty,
                             llvm_v4f32_ty, llvm_i8_ty],
                            [IntrNoMem, ImmArg<ArgIndex<2>>]>;
  def int_x86_sse_comieq_ss : ClangBuiltin<"__builtin_ia32_comieq">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v4f32_ty,
                             llvm_v4f32_ty], [IntrNoMem]>;
  def int_x86_sse_comilt_ss : ClangBuiltin<"__builtin_ia32_comilt">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v4f32_ty,
                             llvm_v4f32_ty], [IntrNoMem]>;
  def int_x86_sse_comile_ss : ClangBuiltin<"__builtin_ia32_comile">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v4f32_ty,
                             llvm_v4f32_ty], [IntrNoMem]>;
  def int_x86_sse_comigt_ss : ClangBuiltin<"__builtin_ia32_comigt">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v4f32_ty,
                             llvm_v4f32_ty], [IntrNoMem]>;
  def int_x86_sse_comige_ss : ClangBuiltin<"__builtin_ia32_comige">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v4f32_ty,
                             llvm_v4f32_ty], [IntrNoMem]>;
  def int_x86_sse_comineq_ss : ClangBuiltin<"__builtin_ia32_comineq">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v4f32_ty,
                             llvm_v4f32_ty], [IntrNoMem]>;
  def int_x86_sse_ucomieq_ss : ClangBuiltin<"__builtin_ia32_ucomieq">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v4f32_ty,
                             llvm_v4f32_ty], [IntrNoMem]>;
  def int_x86_sse_ucomilt_ss : ClangBuiltin<"__builtin_ia32_ucomilt">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v4f32_ty,
                             llvm_v4f32_ty], [IntrNoMem]>;
  def int_x86_sse_ucomile_ss : ClangBuiltin<"__builtin_ia32_ucomile">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v4f32_ty,
                             llvm_v4f32_ty], [IntrNoMem]>;
  def int_x86_sse_ucomigt_ss : ClangBuiltin<"__builtin_ia32_ucomigt">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v4f32_ty,
                             llvm_v4f32_ty], [IntrNoMem]>;
  def int_x86_sse_ucomige_ss : ClangBuiltin<"__builtin_ia32_ucomige">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v4f32_ty,
                             llvm_v4f32_ty], [IntrNoMem]>;
  def int_x86_sse_ucomineq_ss : ClangBuiltin<"__builtin_ia32_ucomineq">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v4f32_ty,
                             llvm_v4f32_ty], [IntrNoMem]>;
}


// Conversion ops
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_sse_cvtss2si : ClangBuiltin<"__builtin_ia32_cvtss2si">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v4f32_ty], [IntrNoMem]>;
  def int_x86_sse_cvtss2si64 : ClangBuiltin<"__builtin_ia32_cvtss2si64">,
      DefaultAttrsIntrinsic<[llvm_i64_ty], [llvm_v4f32_ty], [IntrNoMem]>;
  def int_x86_sse_cvttss2si : ClangBuiltin<"__builtin_ia32_cvttss2si">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v4f32_ty], [IntrNoMem]>;
  def int_x86_sse_cvttss2si64 : ClangBuiltin<"__builtin_ia32_cvttss2si64">,
      DefaultAttrsIntrinsic<[llvm_i64_ty], [llvm_v4f32_ty], [IntrNoMem]>;

  def int_x86_sse_cvtps2pi :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_v4f32_ty], [IntrNoMem]>;
  def int_x86_sse_cvttps2pi:
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_v4f32_ty], [IntrNoMem]>;
  def int_x86_sse_cvtpi2ps :
      DefaultAttrsIntrinsic<[llvm_v4f32_ty], [llvm_v4f32_ty,
                             llvm_x86mmx_ty], [IntrNoMem]>;
}

// Cacheability support ops
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_sse_sfence : ClangBuiltin<"__builtin_ia32_sfence">,
              Intrinsic<[], [], []>;
}

// Control register.
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_sse_stmxcsr :
              Intrinsic<[], [llvm_ptr_ty],
                         [IntrWriteMem, IntrArgMemOnly,
                         // This prevents reordering with ldmxcsr
                         IntrHasSideEffects]>;
  def int_x86_sse_ldmxcsr :
              Intrinsic<[], [llvm_ptr_ty],
                         // FIXME: LDMXCSR does not actually write to memory,
                         // but intrinsic properties are generated incorrectly
                         // for IntrReadMem+IntrHasSideEffects.
                        [/*IntrReadMem, IntrArgMemOnly,*/ IntrHasSideEffects]>;
}

// Misc.
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_sse_movmsk_ps : ClangBuiltin<"__builtin_ia32_movmskps">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v4f32_ty], [IntrNoMem]>;
}

//===----------------------------------------------------------------------===//
// SSE2

// FP arithmetic ops
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_sse2_min_sd : ClangBuiltin<"__builtin_ia32_minsd">,
      DefaultAttrsIntrinsic<[llvm_v2f64_ty], [llvm_v2f64_ty,
                             llvm_v2f64_ty], [IntrNoMem]>;
  def int_x86_sse2_min_pd : ClangBuiltin<"__builtin_ia32_minpd">,
      DefaultAttrsIntrinsic<[llvm_v2f64_ty], [llvm_v2f64_ty,
                             llvm_v2f64_ty], [IntrNoMem]>;
  def int_x86_sse2_max_sd : ClangBuiltin<"__builtin_ia32_maxsd">,
      DefaultAttrsIntrinsic<[llvm_v2f64_ty], [llvm_v2f64_ty,
                             llvm_v2f64_ty], [IntrNoMem]>;
  def int_x86_sse2_max_pd : ClangBuiltin<"__builtin_ia32_maxpd">,
      DefaultAttrsIntrinsic<[llvm_v2f64_ty], [llvm_v2f64_ty,
                             llvm_v2f64_ty], [IntrNoMem]>;
}

// FP comparison ops
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_sse2_cmp_sd : ClangBuiltin<"__builtin_ia32_cmpsd">,
      DefaultAttrsIntrinsic<[llvm_v2f64_ty], [llvm_v2f64_ty,
                             llvm_v2f64_ty, llvm_i8_ty],
                            [IntrNoMem, ImmArg<ArgIndex<2>>]>;
  // NOTE: This comparison intrinsic is not used by clang as long as the
  //       distinction in signaling behaviour is not implemented.
  def int_x86_sse2_cmp_pd :
      DefaultAttrsIntrinsic<[llvm_v2f64_ty], [llvm_v2f64_ty,
                             llvm_v2f64_ty, llvm_i8_ty],
                            [IntrNoMem, ImmArg<ArgIndex<2>>]>;
  def int_x86_sse2_comieq_sd : ClangBuiltin<"__builtin_ia32_comisdeq">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v2f64_ty,
                             llvm_v2f64_ty], [IntrNoMem]>;
  def int_x86_sse2_comilt_sd : ClangBuiltin<"__builtin_ia32_comisdlt">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v2f64_ty,
                             llvm_v2f64_ty], [IntrNoMem]>;
  def int_x86_sse2_comile_sd : ClangBuiltin<"__builtin_ia32_comisdle">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v2f64_ty,
                             llvm_v2f64_ty], [IntrNoMem]>;
  def int_x86_sse2_comigt_sd : ClangBuiltin<"__builtin_ia32_comisdgt">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v2f64_ty,
                             llvm_v2f64_ty], [IntrNoMem]>;
  def int_x86_sse2_comige_sd : ClangBuiltin<"__builtin_ia32_comisdge">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v2f64_ty,
                             llvm_v2f64_ty], [IntrNoMem]>;
  def int_x86_sse2_comineq_sd : ClangBuiltin<"__builtin_ia32_comisdneq">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v2f64_ty,
                             llvm_v2f64_ty], [IntrNoMem]>;
  def int_x86_sse2_ucomieq_sd : ClangBuiltin<"__builtin_ia32_ucomisdeq">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v2f64_ty,
                             llvm_v2f64_ty], [IntrNoMem]>;
  def int_x86_sse2_ucomilt_sd : ClangBuiltin<"__builtin_ia32_ucomisdlt">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v2f64_ty,
                             llvm_v2f64_ty], [IntrNoMem]>;
  def int_x86_sse2_ucomile_sd : ClangBuiltin<"__builtin_ia32_ucomisdle">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v2f64_ty,
                             llvm_v2f64_ty], [IntrNoMem]>;
  def int_x86_sse2_ucomigt_sd : ClangBuiltin<"__builtin_ia32_ucomisdgt">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v2f64_ty,
                             llvm_v2f64_ty], [IntrNoMem]>;
  def int_x86_sse2_ucomige_sd : ClangBuiltin<"__builtin_ia32_ucomisdge">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v2f64_ty,
                             llvm_v2f64_ty], [IntrNoMem]>;
  def int_x86_sse2_ucomineq_sd : ClangBuiltin<"__builtin_ia32_ucomisdneq">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v2f64_ty,
                             llvm_v2f64_ty], [IntrNoMem]>;
}

// Integer arithmetic ops.
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_sse2_pmulhu_w : ClangBuiltin<"__builtin_ia32_pmulhuw128">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty], [llvm_v8i16_ty,
                             llvm_v8i16_ty], [IntrNoMem, Commutative]>;
  def int_x86_sse2_pmulh_w : ClangBuiltin<"__builtin_ia32_pmulhw128">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty], [llvm_v8i16_ty,
                             llvm_v8i16_ty], [IntrNoMem, Commutative]>;
  def int_x86_sse2_pmadd_wd : ClangBuiltin<"__builtin_ia32_pmaddwd128">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v8i16_ty,
                             llvm_v8i16_ty], [IntrNoMem, Commutative]>;
  def int_x86_sse2_pavg_b : ClangBuiltin<"__builtin_ia32_pavgb128">,
      DefaultAttrsIntrinsic<[llvm_v16i8_ty], [llvm_v16i8_ty,
                             llvm_v16i8_ty], [IntrNoMem, Commutative]>;
  def int_x86_sse2_pavg_w : ClangBuiltin<"__builtin_ia32_pavgw128">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty], [llvm_v8i16_ty,
                             llvm_v8i16_ty], [IntrNoMem, Commutative]>;
  def int_x86_sse2_psad_bw : ClangBuiltin<"__builtin_ia32_psadbw128">,
      DefaultAttrsIntrinsic<[llvm_v2i64_ty], [llvm_v16i8_ty,
                             llvm_v16i8_ty], [IntrNoMem, Commutative]>;
}

// Integer shift ops.
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_sse2_psll_w : ClangBuiltin<"__builtin_ia32_psllw128">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty], [llvm_v8i16_ty,
                             llvm_v8i16_ty], [IntrNoMem]>;
  def int_x86_sse2_psll_d : ClangBuiltin<"__builtin_ia32_pslld128">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v4i32_ty,
                             llvm_v4i32_ty], [IntrNoMem]>;
  def int_x86_sse2_psll_q : ClangBuiltin<"__builtin_ia32_psllq128">,
      DefaultAttrsIntrinsic<[llvm_v2i64_ty], [llvm_v2i64_ty,
                             llvm_v2i64_ty], [IntrNoMem]>;
  def int_x86_sse2_psrl_w : ClangBuiltin<"__builtin_ia32_psrlw128">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty], [llvm_v8i16_ty,
                             llvm_v8i16_ty], [IntrNoMem]>;
  def int_x86_sse2_psrl_d : ClangBuiltin<"__builtin_ia32_psrld128">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v4i32_ty,
                             llvm_v4i32_ty], [IntrNoMem]>;
  def int_x86_sse2_psrl_q : ClangBuiltin<"__builtin_ia32_psrlq128">,
      DefaultAttrsIntrinsic<[llvm_v2i64_ty], [llvm_v2i64_ty,
                             llvm_v2i64_ty], [IntrNoMem]>;
  def int_x86_sse2_psra_w : ClangBuiltin<"__builtin_ia32_psraw128">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty], [llvm_v8i16_ty,
                             llvm_v8i16_ty], [IntrNoMem]>;
  def int_x86_sse2_psra_d : ClangBuiltin<"__builtin_ia32_psrad128">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v4i32_ty,
                             llvm_v4i32_ty], [IntrNoMem]>;

  // Oddly these don't require an immediate due to a gcc compatibility issue.
  def int_x86_sse2_pslli_w : ClangBuiltin<"__builtin_ia32_psllwi128">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty], [llvm_v8i16_ty,
                             llvm_i32_ty], [IntrNoMem]>;
  def int_x86_sse2_pslli_d : ClangBuiltin<"__builtin_ia32_pslldi128">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v4i32_ty,
                             llvm_i32_ty], [IntrNoMem]>;
  def int_x86_sse2_pslli_q : ClangBuiltin<"__builtin_ia32_psllqi128">,
      DefaultAttrsIntrinsic<[llvm_v2i64_ty], [llvm_v2i64_ty,
                             llvm_i32_ty], [IntrNoMem]>;
  def int_x86_sse2_psrli_w : ClangBuiltin<"__builtin_ia32_psrlwi128">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty], [llvm_v8i16_ty,
                             llvm_i32_ty], [IntrNoMem]>;
  def int_x86_sse2_psrli_d : ClangBuiltin<"__builtin_ia32_psrldi128">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v4i32_ty,
                             llvm_i32_ty], [IntrNoMem]>;
  def int_x86_sse2_psrli_q : ClangBuiltin<"__builtin_ia32_psrlqi128">,
      DefaultAttrsIntrinsic<[llvm_v2i64_ty], [llvm_v2i64_ty,
                             llvm_i32_ty], [IntrNoMem]>;
  def int_x86_sse2_psrai_w : ClangBuiltin<"__builtin_ia32_psrawi128">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty], [llvm_v8i16_ty,
                             llvm_i32_ty], [IntrNoMem]>;
  def int_x86_sse2_psrai_d : ClangBuiltin<"__builtin_ia32_psradi128">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v4i32_ty,
                             llvm_i32_ty], [IntrNoMem]>;
}

// Conversion ops
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_sse2_cvtpd2dq : ClangBuiltin<"__builtin_ia32_cvtpd2dq">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v2f64_ty], [IntrNoMem]>;
  def int_x86_sse2_cvttpd2dq : ClangBuiltin<"__builtin_ia32_cvttpd2dq">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v2f64_ty], [IntrNoMem]>;
  def int_x86_sse2_cvtpd2ps : ClangBuiltin<"__builtin_ia32_cvtpd2ps">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty], [llvm_v2f64_ty], [IntrNoMem]>;
  def int_x86_sse2_cvtps2dq : ClangBuiltin<"__builtin_ia32_cvtps2dq">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v4f32_ty], [IntrNoMem]>;
  def int_x86_sse2_cvttps2dq : ClangBuiltin<"__builtin_ia32_cvttps2dq">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v4f32_ty], [IntrNoMem]>;
  def int_x86_sse2_cvtsd2si : ClangBuiltin<"__builtin_ia32_cvtsd2si">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v2f64_ty], [IntrNoMem]>;
  def int_x86_sse2_cvtsd2si64 : ClangBuiltin<"__builtin_ia32_cvtsd2si64">,
      DefaultAttrsIntrinsic<[llvm_i64_ty], [llvm_v2f64_ty], [IntrNoMem]>;
  def int_x86_sse2_cvttsd2si : ClangBuiltin<"__builtin_ia32_cvttsd2si">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v2f64_ty], [IntrNoMem]>;
  def int_x86_sse2_cvttsd2si64 : ClangBuiltin<"__builtin_ia32_cvttsd2si64">,
      DefaultAttrsIntrinsic<[llvm_i64_ty], [llvm_v2f64_ty], [IntrNoMem]>;
  def int_x86_sse2_cvtsd2ss : ClangBuiltin<"__builtin_ia32_cvtsd2ss">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty], [llvm_v4f32_ty,
                             llvm_v2f64_ty], [IntrNoMem]>;
  def int_x86_sse_cvtpd2pi :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_v2f64_ty], [IntrNoMem]>;
  def int_x86_sse_cvttpd2pi:
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_v2f64_ty], [IntrNoMem]>;
  def int_x86_sse_cvtpi2pd :
      DefaultAttrsIntrinsic<[llvm_v2f64_ty], [llvm_x86mmx_ty], [IntrNoMem]>;
}

// Misc.
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_sse2_packsswb_128 : ClangBuiltin<"__builtin_ia32_packsswb128">,
      DefaultAttrsIntrinsic<[llvm_v16i8_ty], [llvm_v8i16_ty,
                             llvm_v8i16_ty], [IntrNoMem]>;
  def int_x86_sse2_packssdw_128 : ClangBuiltin<"__builtin_ia32_packssdw128">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty], [llvm_v4i32_ty,
                             llvm_v4i32_ty], [IntrNoMem]>;
  def int_x86_sse2_packuswb_128 : ClangBuiltin<"__builtin_ia32_packuswb128">,
      DefaultAttrsIntrinsic<[llvm_v16i8_ty], [llvm_v8i16_ty,
                             llvm_v8i16_ty], [IntrNoMem]>;
  def int_x86_sse2_movmsk_pd : ClangBuiltin<"__builtin_ia32_movmskpd">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v2f64_ty], [IntrNoMem]>;
  def int_x86_sse2_pmovmskb_128 : ClangBuiltin<"__builtin_ia32_pmovmskb128">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v16i8_ty], [IntrNoMem]>;
  def int_x86_sse2_maskmov_dqu : ClangBuiltin<"__builtin_ia32_maskmovdqu">,
              Intrinsic<[], [llvm_v16i8_ty,
                         llvm_v16i8_ty, llvm_ptr_ty], []>;
  def int_x86_sse2_clflush : ClangBuiltin<"__builtin_ia32_clflush">,
              Intrinsic<[], [llvm_ptr_ty], []>;
  def int_x86_sse2_lfence : ClangBuiltin<"__builtin_ia32_lfence">,
              Intrinsic<[], [], []>;
  def int_x86_sse2_mfence : ClangBuiltin<"__builtin_ia32_mfence">,
              Intrinsic<[], [], []>;
  def int_x86_sse2_pause : ClangBuiltin<"__builtin_ia32_pause">,
              Intrinsic<[], [], []>;
}

//===----------------------------------------------------------------------===//
// SSE3

// Addition / subtraction ops.
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_sse3_addsub_ps : ClangBuiltin<"__builtin_ia32_addsubps">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty], [llvm_v4f32_ty,
                             llvm_v4f32_ty], [IntrNoMem]>;
  def int_x86_sse3_addsub_pd : ClangBuiltin<"__builtin_ia32_addsubpd">,
      DefaultAttrsIntrinsic<[llvm_v2f64_ty], [llvm_v2f64_ty,
                             llvm_v2f64_ty], [IntrNoMem]>;
}

// Horizontal ops.
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_sse3_hadd_ps : ClangBuiltin<"__builtin_ia32_haddps">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty], [llvm_v4f32_ty,
                             llvm_v4f32_ty], [IntrNoMem]>;
  def int_x86_sse3_hadd_pd : ClangBuiltin<"__builtin_ia32_haddpd">,
      DefaultAttrsIntrinsic<[llvm_v2f64_ty], [llvm_v2f64_ty,
                             llvm_v2f64_ty], [IntrNoMem]>;
  def int_x86_sse3_hsub_ps : ClangBuiltin<"__builtin_ia32_hsubps">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty], [llvm_v4f32_ty,
                             llvm_v4f32_ty], [IntrNoMem]>;
  def int_x86_sse3_hsub_pd : ClangBuiltin<"__builtin_ia32_hsubpd">,
      DefaultAttrsIntrinsic<[llvm_v2f64_ty], [llvm_v2f64_ty,
                             llvm_v2f64_ty], [IntrNoMem]>;
}

// Specialized unaligned load.
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_sse3_ldu_dq : ClangBuiltin<"__builtin_ia32_lddqu">,
      DefaultAttrsIntrinsic<[llvm_v16i8_ty], [llvm_ptr_ty], [IntrReadMem]>;
}

// Thread synchronization ops.
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_sse3_monitor : ClangBuiltin<"__builtin_ia32_monitor">,
              Intrinsic<[], [llvm_ptr_ty,
                         llvm_i32_ty, llvm_i32_ty], []>;
  def int_x86_sse3_mwait : ClangBuiltin<"__builtin_ia32_mwait">,
              Intrinsic<[], [llvm_i32_ty,
                         llvm_i32_ty], []>;
}

//===----------------------------------------------------------------------===//
// SSSE3

// Horizontal arithmetic ops
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_ssse3_phadd_w         :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty,
                             llvm_x86mmx_ty], [IntrNoMem]>;
  def int_x86_ssse3_phadd_w_128     : ClangBuiltin<"__builtin_ia32_phaddw128">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty], [llvm_v8i16_ty,
                             llvm_v8i16_ty], [IntrNoMem]>;

  def int_x86_ssse3_phadd_d         :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty,
                             llvm_x86mmx_ty], [IntrNoMem]>;
  def int_x86_ssse3_phadd_d_128     : ClangBuiltin<"__builtin_ia32_phaddd128">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v4i32_ty,
                             llvm_v4i32_ty], [IntrNoMem]>;

  def int_x86_ssse3_phadd_sw        :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty,
                             llvm_x86mmx_ty], [IntrNoMem]>;
  def int_x86_ssse3_phadd_sw_128    : ClangBuiltin<"__builtin_ia32_phaddsw128">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty], [llvm_v8i16_ty,
                             llvm_v8i16_ty], [IntrNoMem]>;

  def int_x86_ssse3_phsub_w         :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty,
                             llvm_x86mmx_ty], [IntrNoMem]>;
  def int_x86_ssse3_phsub_w_128     : ClangBuiltin<"__builtin_ia32_phsubw128">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty], [llvm_v8i16_ty,
                             llvm_v8i16_ty], [IntrNoMem]>;

  def int_x86_ssse3_phsub_d         :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty,
                             llvm_x86mmx_ty], [IntrNoMem]>;
  def int_x86_ssse3_phsub_d_128     : ClangBuiltin<"__builtin_ia32_phsubd128">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v4i32_ty,
                             llvm_v4i32_ty], [IntrNoMem]>;

  def int_x86_ssse3_phsub_sw        :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty,
                             llvm_x86mmx_ty], [IntrNoMem]>;
  def int_x86_ssse3_phsub_sw_128    : ClangBuiltin<"__builtin_ia32_phsubsw128">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty], [llvm_v8i16_ty,
                             llvm_v8i16_ty], [IntrNoMem]>;

  def int_x86_ssse3_pmadd_ub_sw     :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty,
                             llvm_x86mmx_ty], [IntrNoMem]>;
  def int_x86_ssse3_pmadd_ub_sw_128 : ClangBuiltin<"__builtin_ia32_pmaddubsw128">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty], [llvm_v16i8_ty,
                             llvm_v16i8_ty], [IntrNoMem]>;
}

// Packed multiply high with round and scale
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_ssse3_pmul_hr_sw      :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty,
                             llvm_x86mmx_ty], [IntrNoMem, Commutative]>;
  def int_x86_ssse3_pmul_hr_sw_128  : ClangBuiltin<"__builtin_ia32_pmulhrsw128">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty], [llvm_v8i16_ty,
                             llvm_v8i16_ty], [IntrNoMem, Commutative]>;
}

// Shuffle ops
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_ssse3_pshuf_b         :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty,
                             llvm_x86mmx_ty], [IntrNoMem]>;
  def int_x86_ssse3_pshuf_b_128     : ClangBuiltin<"__builtin_ia32_pshufb128">,
      DefaultAttrsIntrinsic<[llvm_v16i8_ty], [llvm_v16i8_ty,
                             llvm_v16i8_ty], [IntrNoMem]>;
  def int_x86_sse_pshuf_w           :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_i8_ty],
                             [IntrNoMem, ImmArg<ArgIndex<1>>]>;
}

// Sign ops
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_ssse3_psign_b         :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty,
                             llvm_x86mmx_ty], [IntrNoMem]>;
  def int_x86_ssse3_psign_b_128     : ClangBuiltin<"__builtin_ia32_psignb128">,
      DefaultAttrsIntrinsic<[llvm_v16i8_ty], [llvm_v16i8_ty,
                             llvm_v16i8_ty], [IntrNoMem]>;

  def int_x86_ssse3_psign_w         :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty,
                             llvm_x86mmx_ty], [IntrNoMem]>;
  def int_x86_ssse3_psign_w_128     : ClangBuiltin<"__builtin_ia32_psignw128">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty], [llvm_v8i16_ty,
                             llvm_v8i16_ty], [IntrNoMem]>;

  def int_x86_ssse3_psign_d         :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty,
                             llvm_x86mmx_ty], [IntrNoMem]>;
  def int_x86_ssse3_psign_d_128     : ClangBuiltin<"__builtin_ia32_psignd128">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v4i32_ty,
                             llvm_v4i32_ty], [IntrNoMem]>;
}

// Absolute value ops
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_ssse3_pabs_b     :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty], [IntrNoMem]>;

  def int_x86_ssse3_pabs_w     :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty], [IntrNoMem]>;

  def int_x86_ssse3_pabs_d     :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty], [IntrNoMem]>;
}

//===----------------------------------------------------------------------===//
// SSE4.1

// FP rounding ops
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_sse41_round_ss
      : DefaultAttrsIntrinsic<[llvm_v4f32_ty],
                              [llvm_v4f32_ty, llvm_v4f32_ty, llvm_i32_ty],
                              [IntrNoMem, ImmArg<ArgIndex<2>>]>;
  def int_x86_sse41_round_ps
      : DefaultAttrsIntrinsic<[llvm_v4f32_ty], [llvm_v4f32_ty, llvm_i32_ty],
                              [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_sse41_round_sd
      : DefaultAttrsIntrinsic<[llvm_v2f64_ty],
                              [llvm_v2f64_ty, llvm_v2f64_ty, llvm_i32_ty],
                              [IntrNoMem, ImmArg<ArgIndex<2>>]>;
  def int_x86_sse41_round_pd
      : DefaultAttrsIntrinsic<[llvm_v2f64_ty], [llvm_v2f64_ty, llvm_i32_ty],
                              [IntrNoMem, ImmArg<ArgIndex<1>>]>;
}

// Vector min element
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_sse41_phminposuw     : ClangBuiltin<"__builtin_ia32_phminposuw128">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty], [llvm_v8i16_ty], [IntrNoMem]>;
}

// Advanced Encryption Standard (AES) Instructions
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_aesni_aesimc          : ClangBuiltin<"__builtin_ia32_aesimc128">,
      DefaultAttrsIntrinsic<[llvm_v2i64_ty], [llvm_v2i64_ty], [IntrNoMem]>;

  def int_x86_aesni_aesenc          : ClangBuiltin<"__builtin_ia32_aesenc128">,
      DefaultAttrsIntrinsic<[llvm_v2i64_ty], [llvm_v2i64_ty, llvm_v2i64_ty],
                            [IntrNoMem]>;
  def int_x86_aesni_aesenc_256      : ClangBuiltin<"__builtin_ia32_aesenc256">,
      DefaultAttrsIntrinsic<[llvm_v4i64_ty], [llvm_v4i64_ty, llvm_v4i64_ty],
                            [IntrNoMem]>;
  def int_x86_aesni_aesenc_512      : ClangBuiltin<"__builtin_ia32_aesenc512">,
      DefaultAttrsIntrinsic<[llvm_v8i64_ty], [llvm_v8i64_ty, llvm_v8i64_ty],
                            [IntrNoMem]>;

  def int_x86_aesni_aesenclast : ClangBuiltin<"__builtin_ia32_aesenclast128">,
      DefaultAttrsIntrinsic<[llvm_v2i64_ty], [llvm_v2i64_ty, llvm_v2i64_ty],
                            [IntrNoMem]>;
  def int_x86_aesni_aesenclast_256 :
    ClangBuiltin<"__builtin_ia32_aesenclast256">,
    DefaultAttrsIntrinsic<[llvm_v4i64_ty], [llvm_v4i64_ty, llvm_v4i64_ty],
                          [IntrNoMem]>;
  def int_x86_aesni_aesenclast_512 :
    ClangBuiltin<"__builtin_ia32_aesenclast512">,
    DefaultAttrsIntrinsic<[llvm_v8i64_ty], [llvm_v8i64_ty, llvm_v8i64_ty],
                          [IntrNoMem]>;

  def int_x86_aesni_aesdec          : ClangBuiltin<"__builtin_ia32_aesdec128">,
      DefaultAttrsIntrinsic<[llvm_v2i64_ty], [llvm_v2i64_ty, llvm_v2i64_ty],
                            [IntrNoMem]>;
  def int_x86_aesni_aesdec_256      : ClangBuiltin<"__builtin_ia32_aesdec256">,
      DefaultAttrsIntrinsic<[llvm_v4i64_ty], [llvm_v4i64_ty, llvm_v4i64_ty],
                            [IntrNoMem]>;
  def int_x86_aesni_aesdec_512      : ClangBuiltin<"__builtin_ia32_aesdec512">,
      DefaultAttrsIntrinsic<[llvm_v8i64_ty], [llvm_v8i64_ty, llvm_v8i64_ty],
                            [IntrNoMem]>;

  def int_x86_aesni_aesdeclast : ClangBuiltin<"__builtin_ia32_aesdeclast128">,
      DefaultAttrsIntrinsic<[llvm_v2i64_ty], [llvm_v2i64_ty, llvm_v2i64_ty],
                            [IntrNoMem]>;
  def int_x86_aesni_aesdeclast_256 :
    ClangBuiltin<"__builtin_ia32_aesdeclast256">,
    DefaultAttrsIntrinsic<[llvm_v4i64_ty], [llvm_v4i64_ty, llvm_v4i64_ty],
                          [IntrNoMem]>;
  def int_x86_aesni_aesdeclast_512 :
    ClangBuiltin<"__builtin_ia32_aesdeclast512">,
    DefaultAttrsIntrinsic<[llvm_v8i64_ty], [llvm_v8i64_ty, llvm_v8i64_ty],
                          [IntrNoMem]>;

  def int_x86_aesni_aeskeygenassist :
    ClangBuiltin<"__builtin_ia32_aeskeygenassist128">,
    DefaultAttrsIntrinsic<[llvm_v2i64_ty], [llvm_v2i64_ty, llvm_i8_ty],
                          [IntrNoMem, ImmArg<ArgIndex<1>>]>;
}

// PCLMUL instructions
let TargetPrefix = "x86" in { // All intrinsics start with "llvm.x86.".
  def int_x86_pclmulqdq : ClangBuiltin<"__builtin_ia32_pclmulqdq128">,
      DefaultAttrsIntrinsic<[llvm_v2i64_ty],
                            [llvm_v2i64_ty, llvm_v2i64_ty, llvm_i8_ty],
                            [IntrNoMem, ImmArg<ArgIndex<2>>]>;
  def int_x86_pclmulqdq_256 : ClangBuiltin<"__builtin_ia32_pclmulqdq256">,
          DefaultAttrsIntrinsic<[llvm_v4i64_ty],
                                [llvm_v4i64_ty, llvm_v4i64_ty, llvm_i8_ty],
                                [IntrNoMem, ImmArg<ArgIndex<2>>]>;
  def int_x86_pclmulqdq_512 : ClangBuiltin<"__builtin_ia32_pclmulqdq512">,
          DefaultAttrsIntrinsic<[llvm_v8i64_ty],
                                [llvm_v8i64_ty, llvm_v8i64_ty, llvm_i8_ty],
                                [IntrNoMem, ImmArg<ArgIndex<2>>]>;
}

// Vector pack
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_sse41_packusdw : ClangBuiltin<"__builtin_ia32_packusdw128">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty], [llvm_v4i32_ty, llvm_v4i32_ty],
                            [IntrNoMem]>;
}

// Vector insert
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_sse41_insertps       : ClangBuiltin<"__builtin_ia32_insertps128">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty],
                            [llvm_v4f32_ty, llvm_v4f32_ty, llvm_i8_ty],
                            [IntrNoMem, ImmArg<ArgIndex<2>>]>;
}

// Vector blend
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_sse41_pblendvb       : ClangBuiltin<"__builtin_ia32_pblendvb128">,
      DefaultAttrsIntrinsic<[llvm_v16i8_ty],
                            [llvm_v16i8_ty, llvm_v16i8_ty,llvm_v16i8_ty],
                            [IntrNoMem]>;
  def int_x86_sse41_blendvpd       : ClangBuiltin<"__builtin_ia32_blendvpd">,
      DefaultAttrsIntrinsic<[llvm_v2f64_ty],
                            [llvm_v2f64_ty, llvm_v2f64_ty,llvm_v2f64_ty],
                            [IntrNoMem]>;
  def int_x86_sse41_blendvps       : ClangBuiltin<"__builtin_ia32_blendvps">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty],
                            [llvm_v4f32_ty, llvm_v4f32_ty,llvm_v4f32_ty],
                            [IntrNoMem]>;
}

// Vector dot product
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_sse41_dppd            : ClangBuiltin<"__builtin_ia32_dppd">,
      DefaultAttrsIntrinsic<[llvm_v2f64_ty],
                            [llvm_v2f64_ty, llvm_v2f64_ty, llvm_i8_ty],
                            [IntrNoMem, Commutative, ImmArg<ArgIndex<2>>]>;
  def int_x86_sse41_dpps            : ClangBuiltin<"__builtin_ia32_dpps">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty],
                            [llvm_v4f32_ty, llvm_v4f32_ty, llvm_i8_ty],
                            [IntrNoMem, Commutative, ImmArg<ArgIndex<2>>]>;
}

// Vector sum of absolute differences
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_sse41_mpsadbw         : ClangBuiltin<"__builtin_ia32_mpsadbw128">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty],
                            [llvm_v16i8_ty, llvm_v16i8_ty, llvm_i8_ty],
                            [IntrNoMem, ImmArg<ArgIndex<2>>]>;
}

// Test instruction with bitwise comparison.
let TargetPrefix = "x86" in { // All intrinsics start with "llvm.x86.".
  def int_x86_sse41_ptestz          : ClangBuiltin<"__builtin_ia32_ptestz128">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v2i64_ty, llvm_v2i64_ty],
                            [IntrNoMem]>;
  def int_x86_sse41_ptestc          : ClangBuiltin<"__builtin_ia32_ptestc128">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v2i64_ty, llvm_v2i64_ty],
                            [IntrNoMem]>;
  def int_x86_sse41_ptestnzc        : ClangBuiltin<"__builtin_ia32_ptestnzc128">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v2i64_ty, llvm_v2i64_ty],
                            [IntrNoMem]>;
}

//===----------------------------------------------------------------------===//
// SSE4.2

// Miscellaneous
// CRC Instruction
let TargetPrefix = "x86" in { // All intrinsics start with "llvm.x86.".
  def int_x86_sse42_crc32_32_8       : ClangBuiltin<"__builtin_ia32_crc32qi">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_i32_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_sse42_crc32_32_16      : ClangBuiltin<"__builtin_ia32_crc32hi">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_i32_ty, llvm_i16_ty],
                            [IntrNoMem]>;
  def int_x86_sse42_crc32_32_32      : ClangBuiltin<"__builtin_ia32_crc32si">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_i32_ty, llvm_i32_ty],
                            [IntrNoMem]>;
  def int_x86_sse42_crc32_64_64      : ClangBuiltin<"__builtin_ia32_crc32di">,
      DefaultAttrsIntrinsic<[llvm_i64_ty], [llvm_i64_ty, llvm_i64_ty],
                            [IntrNoMem]>;
}

// String/text processing ops.
let TargetPrefix = "x86" in { // All intrinsics start with "llvm.x86.".
  def int_x86_sse42_pcmpistrm128  : ClangBuiltin<"__builtin_ia32_pcmpistrm128">,
    DefaultAttrsIntrinsic<[llvm_v16i8_ty],
        [llvm_v16i8_ty, llvm_v16i8_ty, llvm_i8_ty],
        [IntrNoMem, ImmArg<ArgIndex<2>>]>;
  def int_x86_sse42_pcmpistri128  : ClangBuiltin<"__builtin_ia32_pcmpistri128">,
    DefaultAttrsIntrinsic<[llvm_i32_ty],
        [llvm_v16i8_ty, llvm_v16i8_ty, llvm_i8_ty],
        [IntrNoMem, ImmArg<ArgIndex<2>>]>;
  def int_x86_sse42_pcmpistria128 : ClangBuiltin<"__builtin_ia32_pcmpistria128">,
    DefaultAttrsIntrinsic<[llvm_i32_ty],
        [llvm_v16i8_ty, llvm_v16i8_ty, llvm_i8_ty],
        [IntrNoMem, ImmArg<ArgIndex<2>>]>;
  def int_x86_sse42_pcmpistric128 : ClangBuiltin<"__builtin_ia32_pcmpistric128">,
    DefaultAttrsIntrinsic<[llvm_i32_ty],
        [llvm_v16i8_ty, llvm_v16i8_ty, llvm_i8_ty],
        [IntrNoMem, ImmArg<ArgIndex<2>>]>;
  def int_x86_sse42_pcmpistrio128 : ClangBuiltin<"__builtin_ia32_pcmpistrio128">,
    DefaultAttrsIntrinsic<[llvm_i32_ty],
        [llvm_v16i8_ty, llvm_v16i8_ty, llvm_i8_ty],
        [IntrNoMem, ImmArg<ArgIndex<2>>]>;
  def int_x86_sse42_pcmpistris128 : ClangBuiltin<"__builtin_ia32_pcmpistris128">,
    DefaultAttrsIntrinsic<[llvm_i32_ty],
        [llvm_v16i8_ty, llvm_v16i8_ty, llvm_i8_ty],
        [IntrNoMem, ImmArg<ArgIndex<2>>]>;
  def int_x86_sse42_pcmpistriz128 : ClangBuiltin<"__builtin_ia32_pcmpistriz128">,
    DefaultAttrsIntrinsic<[llvm_i32_ty],
        [llvm_v16i8_ty, llvm_v16i8_ty, llvm_i8_ty],
        [IntrNoMem, ImmArg<ArgIndex<2>>]>;
  def int_x86_sse42_pcmpestrm128  : ClangBuiltin<"__builtin_ia32_pcmpestrm128">,
    DefaultAttrsIntrinsic<[llvm_v16i8_ty],
        [llvm_v16i8_ty, llvm_i32_ty, llvm_v16i8_ty, llvm_i32_ty,
         llvm_i8_ty],
        [IntrNoMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_sse42_pcmpestri128  : ClangBuiltin<"__builtin_ia32_pcmpestri128">,
    DefaultAttrsIntrinsic<[llvm_i32_ty],
        [llvm_v16i8_ty, llvm_i32_ty, llvm_v16i8_ty, llvm_i32_ty,
         llvm_i8_ty],
        [IntrNoMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_sse42_pcmpestria128 : ClangBuiltin<"__builtin_ia32_pcmpestria128">,
    DefaultAttrsIntrinsic<[llvm_i32_ty],
        [llvm_v16i8_ty, llvm_i32_ty, llvm_v16i8_ty, llvm_i32_ty,
         llvm_i8_ty],
        [IntrNoMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_sse42_pcmpestric128 : ClangBuiltin<"__builtin_ia32_pcmpestric128">,
    DefaultAttrsIntrinsic<[llvm_i32_ty],
        [llvm_v16i8_ty, llvm_i32_ty, llvm_v16i8_ty, llvm_i32_ty,
         llvm_i8_ty],
        [IntrNoMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_sse42_pcmpestrio128 : ClangBuiltin<"__builtin_ia32_pcmpestrio128">,
    DefaultAttrsIntrinsic<[llvm_i32_ty],
        [llvm_v16i8_ty, llvm_i32_ty, llvm_v16i8_ty, llvm_i32_ty,
         llvm_i8_ty],
        [IntrNoMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_sse42_pcmpestris128 : ClangBuiltin<"__builtin_ia32_pcmpestris128">,
    DefaultAttrsIntrinsic<[llvm_i32_ty],
        [llvm_v16i8_ty, llvm_i32_ty, llvm_v16i8_ty, llvm_i32_ty,
         llvm_i8_ty],
        [IntrNoMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_sse42_pcmpestriz128 : ClangBuiltin<"__builtin_ia32_pcmpestriz128">,
    DefaultAttrsIntrinsic<[llvm_i32_ty],
        [llvm_v16i8_ty, llvm_i32_ty, llvm_v16i8_ty, llvm_i32_ty,
         llvm_i8_ty],
        [IntrNoMem, ImmArg<ArgIndex<4>>]>;
}

//===----------------------------------------------------------------------===//
// SSE4A

let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_sse4a_extrqi : ClangBuiltin<"__builtin_ia32_extrqi">,
    DefaultAttrsIntrinsic<[llvm_v2i64_ty],
                          [llvm_v2i64_ty, llvm_i8_ty, llvm_i8_ty],
                          [IntrNoMem, ImmArg<ArgIndex<1>>,
                           ImmArg<ArgIndex<2>>]>;
  def int_x86_sse4a_extrq  : ClangBuiltin<"__builtin_ia32_extrq">,
    DefaultAttrsIntrinsic<[llvm_v2i64_ty], [llvm_v2i64_ty, llvm_v16i8_ty],
                          [IntrNoMem]>;

  def int_x86_sse4a_insertqi : ClangBuiltin<"__builtin_ia32_insertqi">,
    DefaultAttrsIntrinsic<[llvm_v2i64_ty], [llvm_v2i64_ty, llvm_v2i64_ty,
                                            llvm_i8_ty, llvm_i8_ty],
                          [IntrNoMem, ImmArg<ArgIndex<2>>,
                           ImmArg<ArgIndex<3>>]>;
  def int_x86_sse4a_insertq  : ClangBuiltin<"__builtin_ia32_insertq">,
    DefaultAttrsIntrinsic<[llvm_v2i64_ty], [llvm_v2i64_ty, llvm_v2i64_ty],
                          [IntrNoMem]>;
}

//===----------------------------------------------------------------------===//
// AVX

// Arithmetic ops
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_avx_addsub_pd_256 : ClangBuiltin<"__builtin_ia32_addsubpd256">,
      DefaultAttrsIntrinsic<[llvm_v4f64_ty], [llvm_v4f64_ty, llvm_v4f64_ty],
                            [IntrNoMem]>;
  def int_x86_avx_addsub_ps_256 : ClangBuiltin<"__builtin_ia32_addsubps256">,
      DefaultAttrsIntrinsic<[llvm_v8f32_ty], [llvm_v8f32_ty, llvm_v8f32_ty],
                            [IntrNoMem]>;
  def int_x86_avx_max_pd_256 : ClangBuiltin<"__builtin_ia32_maxpd256">,
      DefaultAttrsIntrinsic<[llvm_v4f64_ty], [llvm_v4f64_ty, llvm_v4f64_ty],
                            [IntrNoMem]>;
  def int_x86_avx_max_ps_256 : ClangBuiltin<"__builtin_ia32_maxps256">,
      DefaultAttrsIntrinsic<[llvm_v8f32_ty], [llvm_v8f32_ty, llvm_v8f32_ty],
                            [IntrNoMem]>;
  def int_x86_avx_min_pd_256 : ClangBuiltin<"__builtin_ia32_minpd256">,
      DefaultAttrsIntrinsic<[llvm_v4f64_ty], [llvm_v4f64_ty, llvm_v4f64_ty],
                            [IntrNoMem]>;
  def int_x86_avx_min_ps_256 : ClangBuiltin<"__builtin_ia32_minps256">,
      DefaultAttrsIntrinsic<[llvm_v8f32_ty], [llvm_v8f32_ty, llvm_v8f32_ty],
                            [IntrNoMem]>;

  def int_x86_avx_rsqrt_ps_256 : ClangBuiltin<"__builtin_ia32_rsqrtps256">,
      DefaultAttrsIntrinsic<[llvm_v8f32_ty], [llvm_v8f32_ty], [IntrNoMem]>;

  def int_x86_avx_rcp_ps_256 : ClangBuiltin<"__builtin_ia32_rcpps256">,
      DefaultAttrsIntrinsic<[llvm_v8f32_ty], [llvm_v8f32_ty], [IntrNoMem]>;

  def int_x86_avx_round_pd_256
      : DefaultAttrsIntrinsic<[llvm_v4f64_ty], [llvm_v4f64_ty, llvm_i32_ty],
                              [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx_round_ps_256
      : DefaultAttrsIntrinsic<[llvm_v8f32_ty], [llvm_v8f32_ty, llvm_i32_ty],
                              [IntrNoMem, ImmArg<ArgIndex<1>>]>;
}

// Horizontal ops
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_avx_hadd_pd_256 : ClangBuiltin<"__builtin_ia32_haddpd256">,
      DefaultAttrsIntrinsic<[llvm_v4f64_ty], [llvm_v4f64_ty, llvm_v4f64_ty],
                            [IntrNoMem]>;
  def int_x86_avx_hsub_ps_256 : ClangBuiltin<"__builtin_ia32_hsubps256">,
      DefaultAttrsIntrinsic<[llvm_v8f32_ty], [llvm_v8f32_ty, llvm_v8f32_ty],
                            [IntrNoMem]>;
  def int_x86_avx_hsub_pd_256 : ClangBuiltin<"__builtin_ia32_hsubpd256">,
      DefaultAttrsIntrinsic<[llvm_v4f64_ty], [llvm_v4f64_ty, llvm_v4f64_ty],
                            [IntrNoMem]>;
  def int_x86_avx_hadd_ps_256 : ClangBuiltin<"__builtin_ia32_haddps256">,
      DefaultAttrsIntrinsic<[llvm_v8f32_ty], [llvm_v8f32_ty, llvm_v8f32_ty],
                            [IntrNoMem]>;
}

// Vector permutation
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_avx_vpermilvar_pd : ClangBuiltin<"__builtin_ia32_vpermilvarpd">,
      DefaultAttrsIntrinsic<[llvm_v2f64_ty], [llvm_v2f64_ty, llvm_v2i64_ty],
                            [IntrNoMem]>;
  def int_x86_avx_vpermilvar_ps : ClangBuiltin<"__builtin_ia32_vpermilvarps">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty], [llvm_v4f32_ty, llvm_v4i32_ty],
                            [IntrNoMem]>;

  def int_x86_avx_vpermilvar_pd_256 :
        ClangBuiltin<"__builtin_ia32_vpermilvarpd256">,
        DefaultAttrsIntrinsic<[llvm_v4f64_ty], [llvm_v4f64_ty, llvm_v4i64_ty],
                              [IntrNoMem]>;
  def int_x86_avx_vpermilvar_ps_256 :
        ClangBuiltin<"__builtin_ia32_vpermilvarps256">,
        DefaultAttrsIntrinsic<[llvm_v8f32_ty], [llvm_v8f32_ty, llvm_v8i32_ty],
                              [IntrNoMem]>;

  def int_x86_avx512_vpermi2var_d_128 :
       ClangBuiltin<"__builtin_ia32_vpermi2vard128">,
       DefaultAttrsIntrinsic<[llvm_v4i32_ty],
                             [llvm_v4i32_ty, llvm_v4i32_ty, llvm_v4i32_ty],
                             [IntrNoMem]>;

  def int_x86_avx512_vpermi2var_d_256 :
        ClangBuiltin<"__builtin_ia32_vpermi2vard256">,
        DefaultAttrsIntrinsic<[llvm_v8i32_ty],
                              [llvm_v8i32_ty, llvm_v8i32_ty, llvm_v8i32_ty],
                              [IntrNoMem]>;

  def int_x86_avx512_vpermi2var_d_512 :
        ClangBuiltin<"__builtin_ia32_vpermi2vard512">,
        DefaultAttrsIntrinsic<[llvm_v16i32_ty],
                              [llvm_v16i32_ty, llvm_v16i32_ty, llvm_v16i32_ty],
                              [IntrNoMem]>;

  def int_x86_avx512_vpermi2var_hi_128 :
        ClangBuiltin<"__builtin_ia32_vpermi2varhi128">,
        DefaultAttrsIntrinsic<[llvm_v8i16_ty],
                              [llvm_v8i16_ty, llvm_v8i16_ty, llvm_v8i16_ty],
                              [IntrNoMem]>;

  def int_x86_avx512_vpermi2var_hi_256 :
        ClangBuiltin<"__builtin_ia32_vpermi2varhi256">,
        DefaultAttrsIntrinsic<[llvm_v16i16_ty],
                              [llvm_v16i16_ty, llvm_v16i16_ty, llvm_v16i16_ty],
                              [IntrNoMem]>;

  def int_x86_avx512_vpermi2var_hi_512 :
        ClangBuiltin<"__builtin_ia32_vpermi2varhi512">,
        DefaultAttrsIntrinsic<[llvm_v32i16_ty],
                              [llvm_v32i16_ty, llvm_v32i16_ty, llvm_v32i16_ty],
                              [IntrNoMem]>;

  def int_x86_avx512_vpermi2var_pd_128 :
        ClangBuiltin<"__builtin_ia32_vpermi2varpd128">,
        DefaultAttrsIntrinsic<[llvm_v2f64_ty],
                              [llvm_v2f64_ty, llvm_v2i64_ty, llvm_v2f64_ty],
                              [IntrNoMem]>;

  def int_x86_avx512_vpermi2var_pd_256 :
        ClangBuiltin<"__builtin_ia32_vpermi2varpd256">,
        DefaultAttrsIntrinsic<[llvm_v4f64_ty],
                              [llvm_v4f64_ty, llvm_v4i64_ty, llvm_v4f64_ty],
                              [IntrNoMem]>;

  def int_x86_avx512_vpermi2var_pd_512 :
        ClangBuiltin<"__builtin_ia32_vpermi2varpd512">,
        DefaultAttrsIntrinsic<[llvm_v8f64_ty],
                              [llvm_v8f64_ty, llvm_v8i64_ty, llvm_v8f64_ty],
                              [IntrNoMem]>;

  def int_x86_avx512_vpermi2var_ps_128 :
        ClangBuiltin<"__builtin_ia32_vpermi2varps128">,
        DefaultAttrsIntrinsic<[llvm_v4f32_ty],
                              [llvm_v4f32_ty, llvm_v4i32_ty, llvm_v4f32_ty],
                              [IntrNoMem]>;

  def int_x86_avx512_vpermi2var_ps_256 :
        ClangBuiltin<"__builtin_ia32_vpermi2varps256">,
        DefaultAttrsIntrinsic<[llvm_v8f32_ty],
                              [llvm_v8f32_ty, llvm_v8i32_ty, llvm_v8f32_ty],
                              [IntrNoMem]>;

  def int_x86_avx512_vpermi2var_ps_512 :
        ClangBuiltin<"__builtin_ia32_vpermi2varps512">,
        DefaultAttrsIntrinsic<[llvm_v16f32_ty],
                              [llvm_v16f32_ty, llvm_v16i32_ty, llvm_v16f32_ty],
                              [IntrNoMem]>;

  def int_x86_avx512_vpermi2var_q_128 :
        ClangBuiltin<"__builtin_ia32_vpermi2varq128">,
        DefaultAttrsIntrinsic<[llvm_v2i64_ty],
                              [llvm_v2i64_ty, llvm_v2i64_ty, llvm_v2i64_ty],
                              [IntrNoMem]>;

  def int_x86_avx512_vpermi2var_q_256 :
        ClangBuiltin<"__builtin_ia32_vpermi2varq256">,
        DefaultAttrsIntrinsic<[llvm_v4i64_ty],
                              [llvm_v4i64_ty, llvm_v4i64_ty, llvm_v4i64_ty],
                              [IntrNoMem]>;

  def int_x86_avx512_vpermi2var_q_512 :
        ClangBuiltin<"__builtin_ia32_vpermi2varq512">,
        DefaultAttrsIntrinsic<[llvm_v8i64_ty],
                              [llvm_v8i64_ty, llvm_v8i64_ty, llvm_v8i64_ty],
                              [IntrNoMem]>;

  def int_x86_avx512_vpermi2var_qi_128 :
        ClangBuiltin<"__builtin_ia32_vpermi2varqi128">,
        DefaultAttrsIntrinsic<[llvm_v16i8_ty],
                              [llvm_v16i8_ty, llvm_v16i8_ty, llvm_v16i8_ty],
                              [IntrNoMem]>;

  def int_x86_avx512_vpermi2var_qi_256 :
        ClangBuiltin<"__builtin_ia32_vpermi2varqi256">,
        DefaultAttrsIntrinsic<[llvm_v32i8_ty],
                              [llvm_v32i8_ty, llvm_v32i8_ty, llvm_v32i8_ty],
                              [IntrNoMem]>;

  def int_x86_avx512_vpermi2var_qi_512 :
        ClangBuiltin<"__builtin_ia32_vpermi2varqi512">,
        DefaultAttrsIntrinsic<[llvm_v64i8_ty],
                              [llvm_v64i8_ty, llvm_v64i8_ty, llvm_v64i8_ty],
                              [IntrNoMem]>;

  def int_x86_avx512_vpermilvar_pd_512 :
        ClangBuiltin<"__builtin_ia32_vpermilvarpd512">,
        DefaultAttrsIntrinsic<[llvm_v8f64_ty], [llvm_v8f64_ty, llvm_v8i64_ty],
                              [IntrNoMem]>;

  def int_x86_avx512_vpermilvar_ps_512 :
        ClangBuiltin<"__builtin_ia32_vpermilvarps512">,
        DefaultAttrsIntrinsic<[llvm_v16f32_ty],
                              [llvm_v16f32_ty, llvm_v16i32_ty], [IntrNoMem]>;

  def int_x86_avx512_pshuf_b_512 :
        ClangBuiltin<"__builtin_ia32_pshufb512">,
        DefaultAttrsIntrinsic<[llvm_v64i8_ty], [llvm_v64i8_ty, llvm_v64i8_ty],
                              [IntrNoMem]>;

}

// GFNI Instructions
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_vgf2p8affineinvqb_128 :
         ClangBuiltin<"__builtin_ia32_vgf2p8affineinvqb_v16qi">,
         DefaultAttrsIntrinsic<[llvm_v16i8_ty],
                               [llvm_v16i8_ty, llvm_v16i8_ty, llvm_i8_ty],
                               [IntrNoMem, ImmArg<ArgIndex<2>>]>;
  def int_x86_vgf2p8affineinvqb_256 :
         ClangBuiltin<"__builtin_ia32_vgf2p8affineinvqb_v32qi">,
         DefaultAttrsIntrinsic<[llvm_v32i8_ty],
                               [llvm_v32i8_ty, llvm_v32i8_ty, llvm_i8_ty],
                               [IntrNoMem, ImmArg<ArgIndex<2>>]>;
  def int_x86_vgf2p8affineinvqb_512 :
         ClangBuiltin<"__builtin_ia32_vgf2p8affineinvqb_v64qi">,
         DefaultAttrsIntrinsic<[llvm_v64i8_ty],
                               [llvm_v64i8_ty, llvm_v64i8_ty, llvm_i8_ty],
                               [IntrNoMem, ImmArg<ArgIndex<2>>]>;

  def int_x86_vgf2p8affineqb_128 :
         ClangBuiltin<"__builtin_ia32_vgf2p8affineqb_v16qi">,
         DefaultAttrsIntrinsic<[llvm_v16i8_ty],
                               [llvm_v16i8_ty, llvm_v16i8_ty, llvm_i8_ty],
                               [IntrNoMem, ImmArg<ArgIndex<2>>]>;
  def int_x86_vgf2p8affineqb_256 :
         ClangBuiltin<"__builtin_ia32_vgf2p8affineqb_v32qi">,
         DefaultAttrsIntrinsic<[llvm_v32i8_ty],
                               [llvm_v32i8_ty, llvm_v32i8_ty, llvm_i8_ty],
                               [IntrNoMem, ImmArg<ArgIndex<2>>]>;
  def int_x86_vgf2p8affineqb_512 :
         ClangBuiltin<"__builtin_ia32_vgf2p8affineqb_v64qi">,
         DefaultAttrsIntrinsic<[llvm_v64i8_ty],
                               [llvm_v64i8_ty, llvm_v64i8_ty, llvm_i8_ty],
                               [IntrNoMem, ImmArg<ArgIndex<2>>]>;

  def int_x86_vgf2p8mulb_128     :
         ClangBuiltin<"__builtin_ia32_vgf2p8mulb_v16qi">,
         DefaultAttrsIntrinsic<[llvm_v16i8_ty], [llvm_v16i8_ty, llvm_v16i8_ty],
                               [IntrNoMem]>;
  def int_x86_vgf2p8mulb_256     :
         ClangBuiltin<"__builtin_ia32_vgf2p8mulb_v32qi">,
         DefaultAttrsIntrinsic<[llvm_v32i8_ty], [llvm_v32i8_ty, llvm_v32i8_ty],
                               [IntrNoMem]>;
  def int_x86_vgf2p8mulb_512     :
         ClangBuiltin<"__builtin_ia32_vgf2p8mulb_v64qi">,
         DefaultAttrsIntrinsic<[llvm_v64i8_ty], [llvm_v64i8_ty, llvm_v64i8_ty],
                               [IntrNoMem]>;
}

// Vector blend
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_avx_blendv_pd_256 : ClangBuiltin<"__builtin_ia32_blendvpd256">,
      DefaultAttrsIntrinsic<[llvm_v4f64_ty],
                            [llvm_v4f64_ty, llvm_v4f64_ty, llvm_v4f64_ty],
                            [IntrNoMem]>;
  def int_x86_avx_blendv_ps_256 : ClangBuiltin<"__builtin_ia32_blendvps256">,
      DefaultAttrsIntrinsic<[llvm_v8f32_ty],
                            [llvm_v8f32_ty, llvm_v8f32_ty, llvm_v8f32_ty],
                            [IntrNoMem]>;
}

// Vector dot product
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_avx_dp_ps_256 : ClangBuiltin<"__builtin_ia32_dpps256">,
      DefaultAttrsIntrinsic<[llvm_v8f32_ty],
                            [llvm_v8f32_ty, llvm_v8f32_ty, llvm_i8_ty],
                            [IntrNoMem, Commutative, ImmArg<ArgIndex<2>>]>;
}

// Vector compare
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_avx_cmp_pd_256 :
      DefaultAttrsIntrinsic<[llvm_v4f64_ty],
                            [llvm_v4f64_ty, llvm_v4f64_ty, llvm_i8_ty],
                            [IntrNoMem, ImmArg<ArgIndex<2>>]>;
  def int_x86_avx_cmp_ps_256 :
      DefaultAttrsIntrinsic<[llvm_v8f32_ty],
                            [llvm_v8f32_ty, llvm_v8f32_ty, llvm_i8_ty],
                            [IntrNoMem, ImmArg<ArgIndex<2>>]>;
}

// Vector convert
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_avx_cvt_pd2_ps_256 : ClangBuiltin<"__builtin_ia32_cvtpd2ps256">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty], [llvm_v4f64_ty], [IntrNoMem]>;
  def int_x86_avx_cvt_ps2dq_256 : ClangBuiltin<"__builtin_ia32_cvtps2dq256">,
      DefaultAttrsIntrinsic<[llvm_v8i32_ty], [llvm_v8f32_ty], [IntrNoMem]>;
  def int_x86_avx_cvtt_pd2dq_256 : ClangBuiltin<"__builtin_ia32_cvttpd2dq256">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v4f64_ty], [IntrNoMem]>;
  def int_x86_avx_cvt_pd2dq_256 : ClangBuiltin<"__builtin_ia32_cvtpd2dq256">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v4f64_ty], [IntrNoMem]>;
  def int_x86_avx_cvtt_ps2dq_256 : ClangBuiltin<"__builtin_ia32_cvttps2dq256">,
      DefaultAttrsIntrinsic<[llvm_v8i32_ty], [llvm_v8f32_ty], [IntrNoMem]>;
}

// Vector bit test
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_avx_vtestz_pd : ClangBuiltin<"__builtin_ia32_vtestzpd">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v2f64_ty, llvm_v2f64_ty],
                            [IntrNoMem]>;
  def int_x86_avx_vtestc_pd : ClangBuiltin<"__builtin_ia32_vtestcpd">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v2f64_ty, llvm_v2f64_ty],
                            [IntrNoMem]>;
  def int_x86_avx_vtestnzc_pd : ClangBuiltin<"__builtin_ia32_vtestnzcpd">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v2f64_ty, llvm_v2f64_ty],
                            [IntrNoMem]>;
  def int_x86_avx_vtestz_ps : ClangBuiltin<"__builtin_ia32_vtestzps">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v4f32_ty, llvm_v4f32_ty],
                            [IntrNoMem]>;
  def int_x86_avx_vtestc_ps : ClangBuiltin<"__builtin_ia32_vtestcps">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v4f32_ty, llvm_v4f32_ty],
                            [IntrNoMem]>;
  def int_x86_avx_vtestnzc_ps : ClangBuiltin<"__builtin_ia32_vtestnzcps">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v4f32_ty, llvm_v4f32_ty],
                            [IntrNoMem]>;
  def int_x86_avx_vtestz_pd_256 : ClangBuiltin<"__builtin_ia32_vtestzpd256">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v4f64_ty, llvm_v4f64_ty],
                            [IntrNoMem]>;
  def int_x86_avx_vtestc_pd_256 : ClangBuiltin<"__builtin_ia32_vtestcpd256">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v4f64_ty, llvm_v4f64_ty],
                            [IntrNoMem]>;
  def int_x86_avx_vtestnzc_pd_256 : ClangBuiltin<"__builtin_ia32_vtestnzcpd256">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v4f64_ty, llvm_v4f64_ty],
                            [IntrNoMem]>;
  def int_x86_avx_vtestz_ps_256 : ClangBuiltin<"__builtin_ia32_vtestzps256">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v8f32_ty, llvm_v8f32_ty],
                            [IntrNoMem]>;
  def int_x86_avx_vtestc_ps_256 : ClangBuiltin<"__builtin_ia32_vtestcps256">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v8f32_ty, llvm_v8f32_ty],
                            [IntrNoMem]>;
  def int_x86_avx_vtestnzc_ps_256 : ClangBuiltin<"__builtin_ia32_vtestnzcps256">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v8f32_ty, llvm_v8f32_ty],
                            [IntrNoMem]>;
  def int_x86_avx_ptestz_256 : ClangBuiltin<"__builtin_ia32_ptestz256">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v4i64_ty, llvm_v4i64_ty],
                            [IntrNoMem]>;
  def int_x86_avx_ptestc_256 : ClangBuiltin<"__builtin_ia32_ptestc256">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v4i64_ty, llvm_v4i64_ty],
                            [IntrNoMem]>;
  def int_x86_avx_ptestnzc_256 : ClangBuiltin<"__builtin_ia32_ptestnzc256">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v4i64_ty, llvm_v4i64_ty],
                            [IntrNoMem]>;

  def int_x86_avx512_fpclass_pd_128 :
      DefaultAttrsIntrinsic<[llvm_v2i1_ty], [llvm_v2f64_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx512_fpclass_pd_256 :
      DefaultAttrsIntrinsic<[llvm_v4i1_ty], [llvm_v4f64_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx512_fpclass_pd_512 :
      DefaultAttrsIntrinsic<[llvm_v8i1_ty], [llvm_v8f64_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx512_fpclass_ps_128 :
      DefaultAttrsIntrinsic<[llvm_v4i1_ty], [llvm_v4f32_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx512_fpclass_ps_256 :
      DefaultAttrsIntrinsic<[llvm_v8i1_ty], [llvm_v8f32_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx512_fpclass_ps_512 :
      DefaultAttrsIntrinsic<[llvm_v16i1_ty], [llvm_v16f32_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx512_mask_fpclass_sd :
      ClangBuiltin<"__builtin_ia32_fpclasssd_mask">,
      DefaultAttrsIntrinsic<[llvm_i8_ty],
                            [llvm_v2f64_ty, llvm_i32_ty, llvm_i8_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx512_mask_fpclass_ss :
      ClangBuiltin<"__builtin_ia32_fpclassss_mask">,
      DefaultAttrsIntrinsic<[llvm_i8_ty],
                            [llvm_v4f32_ty, llvm_i32_ty, llvm_i8_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
}

// Vector extract sign mask
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_avx_movmsk_pd_256 : ClangBuiltin<"__builtin_ia32_movmskpd256">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v4f64_ty], [IntrNoMem]>;
  def int_x86_avx_movmsk_ps_256 : ClangBuiltin<"__builtin_ia32_movmskps256">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v8f32_ty], [IntrNoMem]>;
}

// Vector zero
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_avx_vzeroall : ClangBuiltin<"__builtin_ia32_vzeroall">,
        Intrinsic<[], [], [IntrNoMem, IntrHasSideEffects]>;
  def int_x86_avx_vzeroupper : ClangBuiltin<"__builtin_ia32_vzeroupper">,
        Intrinsic<[], [], [IntrNoMem, IntrHasSideEffects]>;
}

// SIMD load ops
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_avx_ldu_dq_256 : ClangBuiltin<"__builtin_ia32_lddqu256">,
      DefaultAttrsIntrinsic<[llvm_v32i8_ty], [llvm_ptr_ty], [IntrReadMem]>;
}

// Conditional load ops
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_avx_maskload_pd : ClangBuiltin<"__builtin_ia32_maskloadpd">,
      DefaultAttrsIntrinsic<[llvm_v2f64_ty], [llvm_ptr_ty, llvm_v2i64_ty],
                            [IntrReadMem, IntrArgMemOnly]>;
  def int_x86_avx_maskload_ps : ClangBuiltin<"__builtin_ia32_maskloadps">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty], [llvm_ptr_ty, llvm_v4i32_ty],
                            [IntrReadMem, IntrArgMemOnly]>;
  def int_x86_avx_maskload_pd_256 : ClangBuiltin<"__builtin_ia32_maskloadpd256">,
      DefaultAttrsIntrinsic<[llvm_v4f64_ty], [llvm_ptr_ty, llvm_v4i64_ty],
                            [IntrReadMem, IntrArgMemOnly]>;
  def int_x86_avx_maskload_ps_256 : ClangBuiltin<"__builtin_ia32_maskloadps256">,
      DefaultAttrsIntrinsic<[llvm_v8f32_ty], [llvm_ptr_ty, llvm_v8i32_ty],
                            [IntrReadMem, IntrArgMemOnly]>;
}

// Conditional store ops
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_avx_maskstore_pd : ClangBuiltin<"__builtin_ia32_maskstorepd">,
        Intrinsic<[], [llvm_ptr_ty,
                  llvm_v2i64_ty, llvm_v2f64_ty], [IntrArgMemOnly]>;
  def int_x86_avx_maskstore_ps : ClangBuiltin<"__builtin_ia32_maskstoreps">,
        Intrinsic<[], [llvm_ptr_ty,
                  llvm_v4i32_ty, llvm_v4f32_ty], [IntrArgMemOnly]>;
  def int_x86_avx_maskstore_pd_256 :
        ClangBuiltin<"__builtin_ia32_maskstorepd256">,
        Intrinsic<[], [llvm_ptr_ty,
                  llvm_v4i64_ty, llvm_v4f64_ty], [IntrArgMemOnly]>;
  def int_x86_avx_maskstore_ps_256 :
        ClangBuiltin<"__builtin_ia32_maskstoreps256">,
        Intrinsic<[], [llvm_ptr_ty,
                  llvm_v8i32_ty, llvm_v8f32_ty], [IntrArgMemOnly]>;
}

// BITALG bits shuffle
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_avx512_vpshufbitqmb_128 :
    DefaultAttrsIntrinsic<[llvm_v16i1_ty], [llvm_v16i8_ty, llvm_v16i8_ty],
                          [IntrNoMem]>;
  def int_x86_avx512_vpshufbitqmb_256 :
    DefaultAttrsIntrinsic<[llvm_v32i1_ty], [llvm_v32i8_ty, llvm_v32i8_ty],
                          [IntrNoMem]>;
  def int_x86_avx512_vpshufbitqmb_512 :
    DefaultAttrsIntrinsic<[llvm_v64i1_ty], [llvm_v64i8_ty, llvm_v64i8_ty],
                          [IntrNoMem]>;
}

//===----------------------------------------------------------------------===//
// AVX2

// Integer arithmetic ops.
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_avx2_pmulhu_w : ClangBuiltin<"__builtin_ia32_pmulhuw256">,
      DefaultAttrsIntrinsic<[llvm_v16i16_ty], [llvm_v16i16_ty,
                             llvm_v16i16_ty], [IntrNoMem, Commutative]>;
  def int_x86_avx2_pmulh_w : ClangBuiltin<"__builtin_ia32_pmulhw256">,
      DefaultAttrsIntrinsic<[llvm_v16i16_ty], [llvm_v16i16_ty,
                             llvm_v16i16_ty], [IntrNoMem, Commutative]>;
  def int_x86_avx2_pmadd_wd : ClangBuiltin<"__builtin_ia32_pmaddwd256">,
      DefaultAttrsIntrinsic<[llvm_v8i32_ty], [llvm_v16i16_ty,
                             llvm_v16i16_ty], [IntrNoMem, Commutative]>;
  def int_x86_avx2_pavg_b : ClangBuiltin<"__builtin_ia32_pavgb256">,
      DefaultAttrsIntrinsic<[llvm_v32i8_ty], [llvm_v32i8_ty,
                             llvm_v32i8_ty], [IntrNoMem, Commutative]>;
  def int_x86_avx2_pavg_w : ClangBuiltin<"__builtin_ia32_pavgw256">,
      DefaultAttrsIntrinsic<[llvm_v16i16_ty], [llvm_v16i16_ty,
                             llvm_v16i16_ty], [IntrNoMem, Commutative]>;
  def int_x86_avx2_psad_bw : ClangBuiltin<"__builtin_ia32_psadbw256">,
      DefaultAttrsIntrinsic<[llvm_v4i64_ty], [llvm_v32i8_ty,
                             llvm_v32i8_ty], [IntrNoMem, Commutative]>;
}

// Integer shift ops.
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_avx2_psll_w : ClangBuiltin<"__builtin_ia32_psllw256">,
      DefaultAttrsIntrinsic<[llvm_v16i16_ty], [llvm_v16i16_ty,
                             llvm_v8i16_ty], [IntrNoMem]>;
  def int_x86_avx2_psll_d : ClangBuiltin<"__builtin_ia32_pslld256">,
      DefaultAttrsIntrinsic<[llvm_v8i32_ty], [llvm_v8i32_ty,
                             llvm_v4i32_ty], [IntrNoMem]>;
  def int_x86_avx2_psll_q : ClangBuiltin<"__builtin_ia32_psllq256">,
      DefaultAttrsIntrinsic<[llvm_v4i64_ty], [llvm_v4i64_ty,
                             llvm_v2i64_ty], [IntrNoMem]>;
  def int_x86_avx2_psrl_w : ClangBuiltin<"__builtin_ia32_psrlw256">,
      DefaultAttrsIntrinsic<[llvm_v16i16_ty], [llvm_v16i16_ty,
                             llvm_v8i16_ty], [IntrNoMem]>;
  def int_x86_avx2_psrl_d : ClangBuiltin<"__builtin_ia32_psrld256">,
      DefaultAttrsIntrinsic<[llvm_v8i32_ty], [llvm_v8i32_ty,
                             llvm_v4i32_ty], [IntrNoMem]>;
  def int_x86_avx2_psrl_q : ClangBuiltin<"__builtin_ia32_psrlq256">,
      DefaultAttrsIntrinsic<[llvm_v4i64_ty], [llvm_v4i64_ty,
                             llvm_v2i64_ty], [IntrNoMem]>;
  def int_x86_avx2_psra_w : ClangBuiltin<"__builtin_ia32_psraw256">,
      DefaultAttrsIntrinsic<[llvm_v16i16_ty], [llvm_v16i16_ty,
                             llvm_v8i16_ty], [IntrNoMem]>;
  def int_x86_avx2_psra_d : ClangBuiltin<"__builtin_ia32_psrad256">,
      DefaultAttrsIntrinsic<[llvm_v8i32_ty], [llvm_v8i32_ty,
                             llvm_v4i32_ty], [IntrNoMem]>;

  // Oddly these don't require an immediate due to a gcc compatibility issue.
  def int_x86_avx2_pslli_w : ClangBuiltin<"__builtin_ia32_psllwi256">,
      DefaultAttrsIntrinsic<[llvm_v16i16_ty], [llvm_v16i16_ty,
                             llvm_i32_ty], [IntrNoMem]>;
  def int_x86_avx2_pslli_d : ClangBuiltin<"__builtin_ia32_pslldi256">,
      DefaultAttrsIntrinsic<[llvm_v8i32_ty], [llvm_v8i32_ty,
                             llvm_i32_ty], [IntrNoMem]>;
  def int_x86_avx2_pslli_q : ClangBuiltin<"__builtin_ia32_psllqi256">,
      DefaultAttrsIntrinsic<[llvm_v4i64_ty], [llvm_v4i64_ty,
                             llvm_i32_ty], [IntrNoMem]>;
  def int_x86_avx2_psrli_w : ClangBuiltin<"__builtin_ia32_psrlwi256">,
      DefaultAttrsIntrinsic<[llvm_v16i16_ty], [llvm_v16i16_ty,
                             llvm_i32_ty], [IntrNoMem]>;
  def int_x86_avx2_psrli_d : ClangBuiltin<"__builtin_ia32_psrldi256">,
      DefaultAttrsIntrinsic<[llvm_v8i32_ty], [llvm_v8i32_ty,
                             llvm_i32_ty], [IntrNoMem]>;
  def int_x86_avx2_psrli_q : ClangBuiltin<"__builtin_ia32_psrlqi256">,
      DefaultAttrsIntrinsic<[llvm_v4i64_ty], [llvm_v4i64_ty,
                             llvm_i32_ty], [IntrNoMem]>;
  def int_x86_avx2_psrai_w : ClangBuiltin<"__builtin_ia32_psrawi256">,
      DefaultAttrsIntrinsic<[llvm_v16i16_ty], [llvm_v16i16_ty,
                             llvm_i32_ty], [IntrNoMem]>;
  def int_x86_avx2_psrai_d : ClangBuiltin<"__builtin_ia32_psradi256">,
      DefaultAttrsIntrinsic<[llvm_v8i32_ty], [llvm_v8i32_ty,
                             llvm_i32_ty], [IntrNoMem]>;

  def int_x86_avx512_psra_q_128 : ClangBuiltin<"__builtin_ia32_psraq128">,
      DefaultAttrsIntrinsic<[llvm_v2i64_ty], [llvm_v2i64_ty,
                             llvm_v2i64_ty], [IntrNoMem]>;
  def int_x86_avx512_psra_q_256 : ClangBuiltin<"__builtin_ia32_psraq256">,
      DefaultAttrsIntrinsic<[llvm_v4i64_ty], [llvm_v4i64_ty,
                             llvm_v2i64_ty], [IntrNoMem]>;

  // Oddly these don't require an immediate due to a gcc compatibility issue.
  def int_x86_avx512_psrai_q_128 : ClangBuiltin<"__builtin_ia32_psraqi128">,
      DefaultAttrsIntrinsic<[llvm_v2i64_ty], [llvm_v2i64_ty,
                             llvm_i32_ty], [IntrNoMem]>;
  def int_x86_avx512_psrai_q_256 : ClangBuiltin<"__builtin_ia32_psraqi256">,
      DefaultAttrsIntrinsic<[llvm_v4i64_ty], [llvm_v4i64_ty,
                             llvm_i32_ty], [IntrNoMem]>;

  def int_x86_avx512_psll_w_512 : ClangBuiltin<"__builtin_ia32_psllw512">,
      DefaultAttrsIntrinsic<[llvm_v32i16_ty], [llvm_v32i16_ty,
                             llvm_v8i16_ty], [IntrNoMem]>;
  def int_x86_avx512_psll_d_512 : ClangBuiltin<"__builtin_ia32_pslld512">,
      DefaultAttrsIntrinsic<[llvm_v16i32_ty], [llvm_v16i32_ty,
                             llvm_v4i32_ty], [IntrNoMem]>;
  def int_x86_avx512_psll_q_512 : ClangBuiltin<"__builtin_ia32_psllq512">,
      DefaultAttrsIntrinsic<[llvm_v8i64_ty], [llvm_v8i64_ty,
                             llvm_v2i64_ty], [IntrNoMem]>;
  def int_x86_avx512_psrl_w_512 : ClangBuiltin<"__builtin_ia32_psrlw512">,
      DefaultAttrsIntrinsic<[llvm_v32i16_ty], [llvm_v32i16_ty,
                             llvm_v8i16_ty], [IntrNoMem]>;
  def int_x86_avx512_psrl_d_512 : ClangBuiltin<"__builtin_ia32_psrld512">,
      DefaultAttrsIntrinsic<[llvm_v16i32_ty], [llvm_v16i32_ty,
                             llvm_v4i32_ty], [IntrNoMem]>;
  def int_x86_avx512_psrl_q_512 : ClangBuiltin<"__builtin_ia32_psrlq512">,
      DefaultAttrsIntrinsic<[llvm_v8i64_ty], [llvm_v8i64_ty,
                             llvm_v2i64_ty], [IntrNoMem]>;
  def int_x86_avx512_psra_w_512 : ClangBuiltin<"__builtin_ia32_psraw512">,
      DefaultAttrsIntrinsic<[llvm_v32i16_ty], [llvm_v32i16_ty,
                             llvm_v8i16_ty], [IntrNoMem]>;
  def int_x86_avx512_psra_d_512 : ClangBuiltin<"__builtin_ia32_psrad512">,
      DefaultAttrsIntrinsic<[llvm_v16i32_ty], [llvm_v16i32_ty,
                             llvm_v4i32_ty], [IntrNoMem]>;
  def int_x86_avx512_psra_q_512 : ClangBuiltin<"__builtin_ia32_psraq512">,
      DefaultAttrsIntrinsic<[llvm_v8i64_ty], [llvm_v8i64_ty,
                             llvm_v2i64_ty], [IntrNoMem]>;

  // Oddly these don't require an immediate due to a gcc compatibility issue.
  def int_x86_avx512_pslli_w_512 : ClangBuiltin<"__builtin_ia32_psllwi512">,
      DefaultAttrsIntrinsic<[llvm_v32i16_ty], [llvm_v32i16_ty,
                             llvm_i32_ty], [IntrNoMem]>;
  def int_x86_avx512_pslli_d_512 : ClangBuiltin<"__builtin_ia32_pslldi512">,
      DefaultAttrsIntrinsic<[llvm_v16i32_ty], [llvm_v16i32_ty,
                             llvm_i32_ty], [IntrNoMem]>;
  def int_x86_avx512_pslli_q_512 : ClangBuiltin<"__builtin_ia32_psllqi512">,
      DefaultAttrsIntrinsic<[llvm_v8i64_ty], [llvm_v8i64_ty,
                             llvm_i32_ty], [IntrNoMem]>;
  def int_x86_avx512_psrli_w_512 : ClangBuiltin<"__builtin_ia32_psrlwi512">,
      DefaultAttrsIntrinsic<[llvm_v32i16_ty], [llvm_v32i16_ty,
                             llvm_i32_ty], [IntrNoMem]>;
  def int_x86_avx512_psrli_d_512 : ClangBuiltin<"__builtin_ia32_psrldi512">,
      DefaultAttrsIntrinsic<[llvm_v16i32_ty], [llvm_v16i32_ty,
                             llvm_i32_ty], [IntrNoMem]>;
  def int_x86_avx512_psrli_q_512 : ClangBuiltin<"__builtin_ia32_psrlqi512">,
      DefaultAttrsIntrinsic<[llvm_v8i64_ty], [llvm_v8i64_ty,
                             llvm_i32_ty], [IntrNoMem]>;
  def int_x86_avx512_psrai_w_512 : ClangBuiltin<"__builtin_ia32_psrawi512">,
      DefaultAttrsIntrinsic<[llvm_v32i16_ty], [llvm_v32i16_ty,
                             llvm_i32_ty], [IntrNoMem]>;
  def int_x86_avx512_psrai_d_512 : ClangBuiltin<"__builtin_ia32_psradi512">,
      DefaultAttrsIntrinsic<[llvm_v16i32_ty], [llvm_v16i32_ty,
                             llvm_i32_ty], [IntrNoMem]>;
  def int_x86_avx512_psrai_q_512 : ClangBuiltin<"__builtin_ia32_psraqi512">,
      DefaultAttrsIntrinsic<[llvm_v8i64_ty], [llvm_v8i64_ty,
                             llvm_i32_ty], [IntrNoMem]>;

  def int_x86_avx512_pmultishift_qb_128:
        ClangBuiltin<"__builtin_ia32_vpmultishiftqb128">,
        DefaultAttrsIntrinsic<[llvm_v16i8_ty], [llvm_v16i8_ty, llvm_v16i8_ty],
                              [IntrNoMem]>;
  def int_x86_avx512_pmultishift_qb_256:
        ClangBuiltin<"__builtin_ia32_vpmultishiftqb256">,
        DefaultAttrsIntrinsic<[llvm_v32i8_ty], [llvm_v32i8_ty, llvm_v32i8_ty],
                              [IntrNoMem]>;
  def int_x86_avx512_pmultishift_qb_512:
        ClangBuiltin<"__builtin_ia32_vpmultishiftqb512">,
        DefaultAttrsIntrinsic<[llvm_v64i8_ty], [llvm_v64i8_ty, llvm_v64i8_ty],
                              [IntrNoMem]>;
}

// Pack ops.
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_avx2_packsswb : ClangBuiltin<"__builtin_ia32_packsswb256">,
      DefaultAttrsIntrinsic<[llvm_v32i8_ty], [llvm_v16i16_ty,
                             llvm_v16i16_ty], [IntrNoMem]>;
  def int_x86_avx2_packssdw : ClangBuiltin<"__builtin_ia32_packssdw256">,
      DefaultAttrsIntrinsic<[llvm_v16i16_ty], [llvm_v8i32_ty,
                             llvm_v8i32_ty], [IntrNoMem]>;
  def int_x86_avx2_packuswb : ClangBuiltin<"__builtin_ia32_packuswb256">,
      DefaultAttrsIntrinsic<[llvm_v32i8_ty], [llvm_v16i16_ty,
                             llvm_v16i16_ty], [IntrNoMem]>;
  def int_x86_avx2_packusdw : ClangBuiltin<"__builtin_ia32_packusdw256">,
      DefaultAttrsIntrinsic<[llvm_v16i16_ty], [llvm_v8i32_ty,
                             llvm_v8i32_ty], [IntrNoMem]>;
}

// Horizontal arithmetic ops
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_avx2_phadd_w : ClangBuiltin<"__builtin_ia32_phaddw256">,
      DefaultAttrsIntrinsic<[llvm_v16i16_ty], [llvm_v16i16_ty,
                             llvm_v16i16_ty], [IntrNoMem]>;
  def int_x86_avx2_phadd_d : ClangBuiltin<"__builtin_ia32_phaddd256">,
      DefaultAttrsIntrinsic<[llvm_v8i32_ty], [llvm_v8i32_ty,
                             llvm_v8i32_ty], [IntrNoMem]>;
  def int_x86_avx2_phadd_sw : ClangBuiltin<"__builtin_ia32_phaddsw256">,
      DefaultAttrsIntrinsic<[llvm_v16i16_ty], [llvm_v16i16_ty,
                             llvm_v16i16_ty], [IntrNoMem]>;
  def int_x86_avx2_phsub_w : ClangBuiltin<"__builtin_ia32_phsubw256">,
      DefaultAttrsIntrinsic<[llvm_v16i16_ty], [llvm_v16i16_ty,
                             llvm_v16i16_ty], [IntrNoMem]>;
  def int_x86_avx2_phsub_d : ClangBuiltin<"__builtin_ia32_phsubd256">,
      DefaultAttrsIntrinsic<[llvm_v8i32_ty], [llvm_v8i32_ty,
                             llvm_v8i32_ty], [IntrNoMem]>;
  def int_x86_avx2_phsub_sw : ClangBuiltin<"__builtin_ia32_phsubsw256">,
      DefaultAttrsIntrinsic<[llvm_v16i16_ty], [llvm_v16i16_ty,
                             llvm_v16i16_ty], [IntrNoMem]>;
  def int_x86_avx2_pmadd_ub_sw : ClangBuiltin<"__builtin_ia32_pmaddubsw256">,
      DefaultAttrsIntrinsic<[llvm_v16i16_ty], [llvm_v32i8_ty,
                             llvm_v32i8_ty], [IntrNoMem]>;
}

// Sign ops
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_avx2_psign_b : ClangBuiltin<"__builtin_ia32_psignb256">,
      DefaultAttrsIntrinsic<[llvm_v32i8_ty], [llvm_v32i8_ty,
                             llvm_v32i8_ty], [IntrNoMem]>;
  def int_x86_avx2_psign_w : ClangBuiltin<"__builtin_ia32_psignw256">,
      DefaultAttrsIntrinsic<[llvm_v16i16_ty], [llvm_v16i16_ty,
                             llvm_v16i16_ty], [IntrNoMem]>;
  def int_x86_avx2_psign_d : ClangBuiltin<"__builtin_ia32_psignd256">,
      DefaultAttrsIntrinsic<[llvm_v8i32_ty], [llvm_v8i32_ty,
                             llvm_v8i32_ty], [IntrNoMem]>;
}

// Packed multiply high with round and scale
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_avx2_pmul_hr_sw : ClangBuiltin<"__builtin_ia32_pmulhrsw256">,
      DefaultAttrsIntrinsic<[llvm_v16i16_ty], [llvm_v16i16_ty,
                             llvm_v16i16_ty], [IntrNoMem, Commutative]>;
  def int_x86_avx512_pmul_hr_sw_512 : ClangBuiltin<"__builtin_ia32_pmulhrsw512">,
      DefaultAttrsIntrinsic<[llvm_v32i16_ty], [llvm_v32i16_ty,
                             llvm_v32i16_ty], [IntrNoMem, Commutative]>;
}

// Vector blend
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_avx2_pblendvb : ClangBuiltin<"__builtin_ia32_pblendvb256">,
      DefaultAttrsIntrinsic<[llvm_v32i8_ty], [llvm_v32i8_ty, llvm_v32i8_ty,
                             llvm_v32i8_ty], [IntrNoMem]>;
}


// Vector permutation
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_avx2_permd : ClangBuiltin<"__builtin_ia32_permvarsi256">,
      DefaultAttrsIntrinsic<[llvm_v8i32_ty], [llvm_v8i32_ty, llvm_v8i32_ty],
                            [IntrNoMem]>;
  def int_x86_avx2_permps : ClangBuiltin<"__builtin_ia32_permvarsf256">,
      DefaultAttrsIntrinsic<[llvm_v8f32_ty], [llvm_v8f32_ty, llvm_v8i32_ty],
                            [IntrNoMem]>;
}

// Conditional load ops
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_avx2_maskload_d : ClangBuiltin<"__builtin_ia32_maskloadd">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_ptr_ty, llvm_v4i32_ty],
                            [IntrReadMem, IntrArgMemOnly]>;
  def int_x86_avx2_maskload_q : ClangBuiltin<"__builtin_ia32_maskloadq">,
      DefaultAttrsIntrinsic<[llvm_v2i64_ty], [llvm_ptr_ty, llvm_v2i64_ty],
                            [IntrReadMem, IntrArgMemOnly]>;
  def int_x86_avx2_maskload_d_256 : ClangBuiltin<"__builtin_ia32_maskloadd256">,
      DefaultAttrsIntrinsic<[llvm_v8i32_ty], [llvm_ptr_ty, llvm_v8i32_ty],
                            [IntrReadMem, IntrArgMemOnly]>;
  def int_x86_avx2_maskload_q_256 : ClangBuiltin<"__builtin_ia32_maskloadq256">,
      DefaultAttrsIntrinsic<[llvm_v4i64_ty], [llvm_ptr_ty, llvm_v4i64_ty],
                            [IntrReadMem, IntrArgMemOnly]>;
}

// Conditional store ops
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_avx2_maskstore_d : ClangBuiltin<"__builtin_ia32_maskstored">,
        Intrinsic<[], [llvm_ptr_ty, llvm_v4i32_ty, llvm_v4i32_ty],
                  [IntrArgMemOnly]>;
  def int_x86_avx2_maskstore_q : ClangBuiltin<"__builtin_ia32_maskstoreq">,
        Intrinsic<[], [llvm_ptr_ty, llvm_v2i64_ty, llvm_v2i64_ty],
                  [IntrArgMemOnly]>;
  def int_x86_avx2_maskstore_d_256 :
        ClangBuiltin<"__builtin_ia32_maskstored256">,
        Intrinsic<[], [llvm_ptr_ty, llvm_v8i32_ty, llvm_v8i32_ty],
                  [IntrArgMemOnly]>;
  def int_x86_avx2_maskstore_q_256 :
        ClangBuiltin<"__builtin_ia32_maskstoreq256">,
        Intrinsic<[], [llvm_ptr_ty, llvm_v4i64_ty, llvm_v4i64_ty],
                  [IntrArgMemOnly]>;
}

// Variable bit shift ops
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_avx2_psllv_d : ClangBuiltin<"__builtin_ia32_psllv4si">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v4i32_ty, llvm_v4i32_ty],
                            [IntrNoMem]>;
  def int_x86_avx2_psllv_d_256 : ClangBuiltin<"__builtin_ia32_psllv8si">,
      DefaultAttrsIntrinsic<[llvm_v8i32_ty], [llvm_v8i32_ty, llvm_v8i32_ty],
                            [IntrNoMem]>;
  def int_x86_avx2_psllv_q : ClangBuiltin<"__builtin_ia32_psllv2di">,
      DefaultAttrsIntrinsic<[llvm_v2i64_ty], [llvm_v2i64_ty, llvm_v2i64_ty],
                            [IntrNoMem]>;
  def int_x86_avx2_psllv_q_256 : ClangBuiltin<"__builtin_ia32_psllv4di">,
      DefaultAttrsIntrinsic<[llvm_v4i64_ty], [llvm_v4i64_ty, llvm_v4i64_ty],
                            [IntrNoMem]>;

  def int_x86_avx512_psllv_d_512 : ClangBuiltin<"__builtin_ia32_psllv16si">,
      DefaultAttrsIntrinsic<[llvm_v16i32_ty], [llvm_v16i32_ty, llvm_v16i32_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_psllv_q_512 : ClangBuiltin<"__builtin_ia32_psllv8di">,
      DefaultAttrsIntrinsic<[llvm_v8i64_ty], [llvm_v8i64_ty, llvm_v8i64_ty],
                            [IntrNoMem]>;

  def int_x86_avx2_psrlv_d : ClangBuiltin<"__builtin_ia32_psrlv4si">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v4i32_ty, llvm_v4i32_ty],
                            [IntrNoMem]>;
  def int_x86_avx2_psrlv_d_256 : ClangBuiltin<"__builtin_ia32_psrlv8si">,
      DefaultAttrsIntrinsic<[llvm_v8i32_ty], [llvm_v8i32_ty, llvm_v8i32_ty],
                            [IntrNoMem]>;
  def int_x86_avx2_psrlv_q : ClangBuiltin<"__builtin_ia32_psrlv2di">,
      DefaultAttrsIntrinsic<[llvm_v2i64_ty], [llvm_v2i64_ty, llvm_v2i64_ty],
                            [IntrNoMem]>;
  def int_x86_avx2_psrlv_q_256 : ClangBuiltin<"__builtin_ia32_psrlv4di">,
      DefaultAttrsIntrinsic<[llvm_v4i64_ty], [llvm_v4i64_ty, llvm_v4i64_ty],
                            [IntrNoMem]>;

  def int_x86_avx512_psrlv_d_512 : ClangBuiltin<"__builtin_ia32_psrlv16si">,
      DefaultAttrsIntrinsic<[llvm_v16i32_ty], [llvm_v16i32_ty, llvm_v16i32_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_psrlv_q_512 : ClangBuiltin<"__builtin_ia32_psrlv8di">,
      DefaultAttrsIntrinsic<[llvm_v8i64_ty], [llvm_v8i64_ty, llvm_v8i64_ty],
                            [IntrNoMem]>;

  def int_x86_avx2_psrav_d : ClangBuiltin<"__builtin_ia32_psrav4si">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v4i32_ty, llvm_v4i32_ty],
                            [IntrNoMem]>;
  def int_x86_avx2_psrav_d_256 : ClangBuiltin<"__builtin_ia32_psrav8si">,
      DefaultAttrsIntrinsic<[llvm_v8i32_ty], [llvm_v8i32_ty, llvm_v8i32_ty],
                            [IntrNoMem]>;

  def int_x86_avx512_psrav_d_512 : ClangBuiltin<"__builtin_ia32_psrav16si">,
      DefaultAttrsIntrinsic<[llvm_v16i32_ty], [llvm_v16i32_ty, llvm_v16i32_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_psrav_q_128 : ClangBuiltin<"__builtin_ia32_psravq128">,
      DefaultAttrsIntrinsic<[llvm_v2i64_ty], [llvm_v2i64_ty, llvm_v2i64_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_psrav_q_256 : ClangBuiltin<"__builtin_ia32_psravq256">,
      DefaultAttrsIntrinsic<[llvm_v4i64_ty], [llvm_v4i64_ty, llvm_v4i64_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_psrav_q_512 : ClangBuiltin<"__builtin_ia32_psrav8di">,
      DefaultAttrsIntrinsic<[llvm_v8i64_ty], [llvm_v8i64_ty, llvm_v8i64_ty],
                            [IntrNoMem]>;

  def int_x86_avx512_psllv_w_128 : ClangBuiltin<"__builtin_ia32_psllv8hi">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty], [llvm_v8i16_ty, llvm_v8i16_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_psllv_w_256 : ClangBuiltin<"__builtin_ia32_psllv16hi">,
      DefaultAttrsIntrinsic<[llvm_v16i16_ty], [llvm_v16i16_ty, llvm_v16i16_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_psllv_w_512 : ClangBuiltin<"__builtin_ia32_psllv32hi">,
      DefaultAttrsIntrinsic<[llvm_v32i16_ty], [llvm_v32i16_ty, llvm_v32i16_ty],
                            [IntrNoMem]>;

  def int_x86_avx512_psrlv_w_128 : ClangBuiltin<"__builtin_ia32_psrlv8hi">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty], [llvm_v8i16_ty, llvm_v8i16_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_psrlv_w_256 : ClangBuiltin<"__builtin_ia32_psrlv16hi">,
      DefaultAttrsIntrinsic<[llvm_v16i16_ty], [llvm_v16i16_ty, llvm_v16i16_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_psrlv_w_512 : ClangBuiltin<"__builtin_ia32_psrlv32hi">,
      DefaultAttrsIntrinsic<[llvm_v32i16_ty], [llvm_v32i16_ty, llvm_v32i16_ty],
                            [IntrNoMem]>;

  def int_x86_avx512_psrav_w_128 : ClangBuiltin<"__builtin_ia32_psrav8hi">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty], [llvm_v8i16_ty, llvm_v8i16_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_psrav_w_256 : ClangBuiltin<"__builtin_ia32_psrav16hi">,
      DefaultAttrsIntrinsic<[llvm_v16i16_ty], [llvm_v16i16_ty, llvm_v16i16_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_psrav_w_512 : ClangBuiltin<"__builtin_ia32_psrav32hi">,
      DefaultAttrsIntrinsic<[llvm_v32i16_ty], [llvm_v32i16_ty, llvm_v32i16_ty],
                            [IntrNoMem]>;
}

// Gather ops
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  // NOTE: These can't be ArgMemOnly because you can put the address completely
  // in the index register.
  def int_x86_avx2_gather_d_pd : ClangBuiltin<"__builtin_ia32_gatherd_pd">,
      DefaultAttrsIntrinsic<[llvm_v2f64_ty],
        [llvm_v2f64_ty, llvm_ptr_ty, llvm_v4i32_ty, llvm_v2f64_ty, llvm_i8_ty],
        [IntrReadMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx2_gather_d_pd_256 : ClangBuiltin<"__builtin_ia32_gatherd_pd256">,
      DefaultAttrsIntrinsic<[llvm_v4f64_ty],
        [llvm_v4f64_ty, llvm_ptr_ty, llvm_v4i32_ty, llvm_v4f64_ty, llvm_i8_ty],
        [IntrReadMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx2_gather_q_pd : ClangBuiltin<"__builtin_ia32_gatherq_pd">,
      DefaultAttrsIntrinsic<[llvm_v2f64_ty],
        [llvm_v2f64_ty, llvm_ptr_ty, llvm_v2i64_ty, llvm_v2f64_ty, llvm_i8_ty],
        [IntrReadMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx2_gather_q_pd_256 : ClangBuiltin<"__builtin_ia32_gatherq_pd256">,
      DefaultAttrsIntrinsic<[llvm_v4f64_ty],
        [llvm_v4f64_ty, llvm_ptr_ty, llvm_v4i64_ty, llvm_v4f64_ty, llvm_i8_ty],
        [IntrReadMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx2_gather_d_ps : ClangBuiltin<"__builtin_ia32_gatherd_ps">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty],
        [llvm_v4f32_ty, llvm_ptr_ty, llvm_v4i32_ty, llvm_v4f32_ty, llvm_i8_ty],
        [IntrReadMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx2_gather_d_ps_256 : ClangBuiltin<"__builtin_ia32_gatherd_ps256">,
      DefaultAttrsIntrinsic<[llvm_v8f32_ty],
        [llvm_v8f32_ty, llvm_ptr_ty, llvm_v8i32_ty, llvm_v8f32_ty, llvm_i8_ty],
        [IntrReadMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx2_gather_q_ps : ClangBuiltin<"__builtin_ia32_gatherq_ps">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty],
        [llvm_v4f32_ty, llvm_ptr_ty, llvm_v2i64_ty, llvm_v4f32_ty, llvm_i8_ty],
        [IntrReadMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx2_gather_q_ps_256 : ClangBuiltin<"__builtin_ia32_gatherq_ps256">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty],
        [llvm_v4f32_ty, llvm_ptr_ty, llvm_v4i64_ty, llvm_v4f32_ty, llvm_i8_ty],
        [IntrReadMem, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx2_gather_d_q : ClangBuiltin<"__builtin_ia32_gatherd_q">,
      DefaultAttrsIntrinsic<[llvm_v2i64_ty],
        [llvm_v2i64_ty, llvm_ptr_ty, llvm_v4i32_ty, llvm_v2i64_ty, llvm_i8_ty],
        [IntrReadMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx2_gather_d_q_256 : ClangBuiltin<"__builtin_ia32_gatherd_q256">,
      DefaultAttrsIntrinsic<[llvm_v4i64_ty],
        [llvm_v4i64_ty, llvm_ptr_ty, llvm_v4i32_ty, llvm_v4i64_ty, llvm_i8_ty],
        [IntrReadMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx2_gather_q_q : ClangBuiltin<"__builtin_ia32_gatherq_q">,
      DefaultAttrsIntrinsic<[llvm_v2i64_ty],
        [llvm_v2i64_ty, llvm_ptr_ty, llvm_v2i64_ty, llvm_v2i64_ty, llvm_i8_ty],
        [IntrReadMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx2_gather_q_q_256 : ClangBuiltin<"__builtin_ia32_gatherq_q256">,
      DefaultAttrsIntrinsic<[llvm_v4i64_ty],
        [llvm_v4i64_ty, llvm_ptr_ty, llvm_v4i64_ty, llvm_v4i64_ty, llvm_i8_ty],
        [IntrReadMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx2_gather_d_d : ClangBuiltin<"__builtin_ia32_gatherd_d">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty],
        [llvm_v4i32_ty, llvm_ptr_ty, llvm_v4i32_ty, llvm_v4i32_ty, llvm_i8_ty],
        [IntrReadMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx2_gather_d_d_256 : ClangBuiltin<"__builtin_ia32_gatherd_d256">,
      DefaultAttrsIntrinsic<[llvm_v8i32_ty],
        [llvm_v8i32_ty, llvm_ptr_ty, llvm_v8i32_ty, llvm_v8i32_ty, llvm_i8_ty],
        [IntrReadMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx2_gather_q_d : ClangBuiltin<"__builtin_ia32_gatherq_d">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty],
        [llvm_v4i32_ty, llvm_ptr_ty, llvm_v2i64_ty, llvm_v4i32_ty, llvm_i8_ty],
        [IntrReadMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx2_gather_q_d_256 : ClangBuiltin<"__builtin_ia32_gatherq_d256">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty],
        [llvm_v4i32_ty, llvm_ptr_ty, llvm_v4i64_ty, llvm_v4i32_ty, llvm_i8_ty],
        [IntrReadMem, ImmArg<ArgIndex<4>>]>;
}

// Misc.
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_avx2_pmovmskb : ClangBuiltin<"__builtin_ia32_pmovmskb256">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v32i8_ty], [IntrNoMem]>;
  def int_x86_avx2_pshuf_b : ClangBuiltin<"__builtin_ia32_pshufb256">,
      DefaultAttrsIntrinsic<[llvm_v32i8_ty], [llvm_v32i8_ty,
                             llvm_v32i8_ty], [IntrNoMem]>;
  def int_x86_avx2_mpsadbw : ClangBuiltin<"__builtin_ia32_mpsadbw256">,
      DefaultAttrsIntrinsic<[llvm_v16i16_ty], [llvm_v32i8_ty, llvm_v32i8_ty,
                             llvm_i8_ty], [IntrNoMem, ImmArg<ArgIndex<2>>]>;
}

//===----------------------------------------------------------------------===//
// FMA3 and FMA4

let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_fma_vfmaddsub_ps : ClangBuiltin<"__builtin_ia32_vfmaddsubps">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty],
                            [llvm_v4f32_ty, llvm_v4f32_ty, llvm_v4f32_ty],
                            [IntrNoMem]>;
  def int_x86_fma_vfmaddsub_pd : ClangBuiltin<"__builtin_ia32_vfmaddsubpd">,
      DefaultAttrsIntrinsic<[llvm_v2f64_ty],
                            [llvm_v2f64_ty, llvm_v2f64_ty, llvm_v2f64_ty],
                            [IntrNoMem]>;
  def int_x86_fma_vfmaddsub_ps_256 :
      ClangBuiltin<"__builtin_ia32_vfmaddsubps256">,
      DefaultAttrsIntrinsic<[llvm_v8f32_ty],
                            [llvm_v8f32_ty, llvm_v8f32_ty, llvm_v8f32_ty],
                            [IntrNoMem]>;
  def int_x86_fma_vfmaddsub_pd_256 :
      ClangBuiltin<"__builtin_ia32_vfmaddsubpd256">,
      DefaultAttrsIntrinsic<[llvm_v4f64_ty],
                            [llvm_v4f64_ty, llvm_v4f64_ty, llvm_v4f64_ty],
                            [IntrNoMem]>;

  def int_x86_avx512_vfmadd_pd_512 :
      DefaultAttrsIntrinsic<[llvm_v8f64_ty],
          [llvm_v8f64_ty, llvm_v8f64_ty, llvm_v8f64_ty, llvm_i32_ty],
          [IntrNoMem, ImmArg<ArgIndex<3>>]>;

  def int_x86_avx512_vfmadd_ps_512 :
      DefaultAttrsIntrinsic<[llvm_v16f32_ty],
          [llvm_v16f32_ty, llvm_v16f32_ty, llvm_v16f32_ty, llvm_i32_ty],
          [IntrNoMem, ImmArg<ArgIndex<3>>]>;

  def int_x86_avx512_vfmaddsub_pd_512 :
      DefaultAttrsIntrinsic<[llvm_v8f64_ty],
          [llvm_v8f64_ty, llvm_v8f64_ty, llvm_v8f64_ty, llvm_i32_ty],
          [IntrNoMem, ImmArg<ArgIndex<3>>]>;

  def int_x86_avx512_vfmaddsub_ps_512 :
      DefaultAttrsIntrinsic<[llvm_v16f32_ty],
          [llvm_v16f32_ty, llvm_v16f32_ty, llvm_v16f32_ty, llvm_i32_ty],
          [IntrNoMem, ImmArg<ArgIndex<3>>]>;

  def int_x86_avx512_vfmadd_f64 :
      DefaultAttrsIntrinsic<[llvm_double_ty],
          [llvm_double_ty, llvm_double_ty, llvm_double_ty, llvm_i32_ty],
          [IntrNoMem, ImmArg<ArgIndex<3>>]>;
  def int_x86_avx512_vfmadd_f32 :
      DefaultAttrsIntrinsic<[llvm_float_ty],
          [llvm_float_ty, llvm_float_ty, llvm_float_ty, llvm_i32_ty],
          [IntrNoMem, ImmArg<ArgIndex<3>>]>;

  def int_x86_avx512_vpmadd52h_uq_128 :
      ClangBuiltin<"__builtin_ia32_vpmadd52huq128">,
      DefaultAttrsIntrinsic<[llvm_v2i64_ty], [llvm_v2i64_ty, llvm_v2i64_ty,
                             llvm_v2i64_ty], [IntrNoMem]>;
  def int_x86_avx512_vpmadd52l_uq_128 :
      ClangBuiltin<"__builtin_ia32_vpmadd52luq128">,
      DefaultAttrsIntrinsic<[llvm_v2i64_ty], [llvm_v2i64_ty, llvm_v2i64_ty,
                             llvm_v2i64_ty], [IntrNoMem]>;
  def int_x86_avx512_vpmadd52h_uq_256 :
      ClangBuiltin<"__builtin_ia32_vpmadd52huq256">,
      DefaultAttrsIntrinsic<[llvm_v4i64_ty], [llvm_v4i64_ty, llvm_v4i64_ty,
                             llvm_v4i64_ty], [IntrNoMem]>;
  def int_x86_avx512_vpmadd52l_uq_256 :
      ClangBuiltin<"__builtin_ia32_vpmadd52luq256">,
      DefaultAttrsIntrinsic<[llvm_v4i64_ty], [llvm_v4i64_ty, llvm_v4i64_ty,
                             llvm_v4i64_ty], [IntrNoMem]>;
  def int_x86_avx512_vpmadd52h_uq_512 :
      ClangBuiltin<"__builtin_ia32_vpmadd52huq512">,
      DefaultAttrsIntrinsic<[llvm_v8i64_ty], [llvm_v8i64_ty, llvm_v8i64_ty,
                             llvm_v8i64_ty], [IntrNoMem]>;
  def int_x86_avx512_vpmadd52l_uq_512 :
      ClangBuiltin<"__builtin_ia32_vpmadd52luq512">,
      DefaultAttrsIntrinsic<[llvm_v8i64_ty], [llvm_v8i64_ty, llvm_v8i64_ty,
                             llvm_v8i64_ty], [IntrNoMem]>;
}

// VNNI
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_avx512_vpdpbusd_128 :
      ClangBuiltin<"__builtin_ia32_vpdpbusd128">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v4i32_ty, llvm_v16i8_ty,
                             llvm_v16i8_ty], [IntrNoMem]>;
  def int_x86_avx512_vpdpbusd_256 :
      ClangBuiltin<"__builtin_ia32_vpdpbusd256">,
      DefaultAttrsIntrinsic<[llvm_v8i32_ty], [llvm_v8i32_ty, llvm_v32i8_ty,
                             llvm_v32i8_ty], [IntrNoMem]>;
  def int_x86_avx512_vpdpbusd_512 :
      ClangBuiltin<"__builtin_ia32_vpdpbusd512">,
      DefaultAttrsIntrinsic<[llvm_v16i32_ty], [llvm_v16i32_ty, llvm_v64i8_ty,
                             llvm_v64i8_ty], [IntrNoMem]>;

  def int_x86_avx512_vpdpbusds_128 :
      ClangBuiltin<"__builtin_ia32_vpdpbusds128">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v4i32_ty, llvm_v16i8_ty,
                             llvm_v16i8_ty], [IntrNoMem]>;
  def int_x86_avx512_vpdpbusds_256 :
      ClangBuiltin<"__builtin_ia32_vpdpbusds256">,
      DefaultAttrsIntrinsic<[llvm_v8i32_ty], [llvm_v8i32_ty, llvm_v32i8_ty,
                             llvm_v32i8_ty], [IntrNoMem]>;
  def int_x86_avx512_vpdpbusds_512 :
      ClangBuiltin<"__builtin_ia32_vpdpbusds512">,
      DefaultAttrsIntrinsic<[llvm_v16i32_ty], [llvm_v16i32_ty, llvm_v64i8_ty,
                             llvm_v64i8_ty], [IntrNoMem]>;

  def int_x86_avx512_vpdpwssd_128 :
      ClangBuiltin<"__builtin_ia32_vpdpwssd128">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v4i32_ty, llvm_v8i16_ty,
                             llvm_v8i16_ty], [IntrNoMem]>;
  def int_x86_avx512_vpdpwssd_256 :
      ClangBuiltin<"__builtin_ia32_vpdpwssd256">,
      DefaultAttrsIntrinsic<[llvm_v8i32_ty], [llvm_v8i32_ty, llvm_v16i16_ty,
                             llvm_v16i16_ty], [IntrNoMem]>;
  def int_x86_avx512_vpdpwssd_512 :
      ClangBuiltin<"__builtin_ia32_vpdpwssd512">,
      DefaultAttrsIntrinsic<[llvm_v16i32_ty], [llvm_v16i32_ty, llvm_v32i16_ty,
                             llvm_v32i16_ty], [IntrNoMem]>;

  def int_x86_avx512_vpdpwssds_128 :
      ClangBuiltin<"__builtin_ia32_vpdpwssds128">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v4i32_ty, llvm_v8i16_ty,
                             llvm_v8i16_ty], [IntrNoMem]>;
  def int_x86_avx512_vpdpwssds_256 :
      ClangBuiltin<"__builtin_ia32_vpdpwssds256">,
      DefaultAttrsIntrinsic<[llvm_v8i32_ty], [llvm_v8i32_ty, llvm_v16i16_ty,
                             llvm_v16i16_ty], [IntrNoMem]>;
  def int_x86_avx512_vpdpwssds_512 :
      ClangBuiltin<"__builtin_ia32_vpdpwssds512">,
      DefaultAttrsIntrinsic<[llvm_v16i32_ty], [llvm_v16i32_ty, llvm_v32i16_ty,
                             llvm_v32i16_ty], [IntrNoMem]>;
  def int_x86_avx2_vpdpbssd_128
      : ClangBuiltin<"__builtin_ia32_vpdpbssd128">,
        DefaultAttrsIntrinsic<[llvm_v4i32_ty],
                              [llvm_v4i32_ty, llvm_v16i8_ty, llvm_v16i8_ty],
                              [IntrNoMem]>;
  def int_x86_avx2_vpdpbssd_256
      : ClangBuiltin<"__builtin_ia32_vpdpbssd256">,
        DefaultAttrsIntrinsic<[llvm_v8i32_ty],
                              [llvm_v8i32_ty, llvm_v32i8_ty, llvm_v32i8_ty],
                              [IntrNoMem]>;
  def int_x86_avx2_vpdpbssds_128
      : ClangBuiltin<"__builtin_ia32_vpdpbssds128">,
        DefaultAttrsIntrinsic<[llvm_v4i32_ty],
                              [llvm_v4i32_ty, llvm_v16i8_ty, llvm_v16i8_ty],
                              [IntrNoMem]>;
  def int_x86_avx2_vpdpbssds_256
      : ClangBuiltin<"__builtin_ia32_vpdpbssds256">,
        DefaultAttrsIntrinsic<[llvm_v8i32_ty],
                              [llvm_v8i32_ty, llvm_v32i8_ty, llvm_v32i8_ty],
                              [IntrNoMem]>;
  def int_x86_avx2_vpdpbsud_128
      : ClangBuiltin<"__builtin_ia32_vpdpbsud128">,
        DefaultAttrsIntrinsic<[llvm_v4i32_ty],
                              [llvm_v4i32_ty, llvm_v16i8_ty, llvm_v16i8_ty],
                              [IntrNoMem]>;
  def int_x86_avx2_vpdpbsud_256
      : ClangBuiltin<"__builtin_ia32_vpdpbsud256">,
        DefaultAttrsIntrinsic<[llvm_v8i32_ty],
                              [llvm_v8i32_ty, llvm_v32i8_ty, llvm_v32i8_ty],
                              [IntrNoMem]>;
  def int_x86_avx2_vpdpbsuds_128
      : ClangBuiltin<"__builtin_ia32_vpdpbsuds128">,
        DefaultAttrsIntrinsic<[llvm_v4i32_ty],
                              [llvm_v4i32_ty, llvm_v16i8_ty, llvm_v16i8_ty],
                              [IntrNoMem]>;
  def int_x86_avx2_vpdpbsuds_256
      : ClangBuiltin<"__builtin_ia32_vpdpbsuds256">,
        DefaultAttrsIntrinsic<[llvm_v8i32_ty],
                              [llvm_v8i32_ty, llvm_v32i8_ty, llvm_v32i8_ty],
                              [IntrNoMem]>;
  def int_x86_avx2_vpdpbuud_128
      : ClangBuiltin<"__builtin_ia32_vpdpbuud128">,
        DefaultAttrsIntrinsic<[llvm_v4i32_ty],
                              [llvm_v4i32_ty, llvm_v16i8_ty, llvm_v16i8_ty],
                              [IntrNoMem]>;
  def int_x86_avx2_vpdpbuud_256
      : ClangBuiltin<"__builtin_ia32_vpdpbuud256">,
        DefaultAttrsIntrinsic<[llvm_v8i32_ty],
                              [llvm_v8i32_ty, llvm_v32i8_ty, llvm_v32i8_ty],
                              [IntrNoMem]>;
  def int_x86_avx2_vpdpbuuds_128
      : ClangBuiltin<"__builtin_ia32_vpdpbuuds128">,
        DefaultAttrsIntrinsic<[llvm_v4i32_ty],
                              [llvm_v4i32_ty, llvm_v16i8_ty, llvm_v16i8_ty],
                              [IntrNoMem]>;
  def int_x86_avx2_vpdpbuuds_256
      : ClangBuiltin<"__builtin_ia32_vpdpbuuds256">,
        DefaultAttrsIntrinsic<[llvm_v8i32_ty],
                              [llvm_v8i32_ty, llvm_v32i8_ty, llvm_v32i8_ty],
                              [IntrNoMem]>;

  def int_x86_avx2_vpdpwsud_128
      : ClangBuiltin<"__builtin_ia32_vpdpwsud128">,
        DefaultAttrsIntrinsic<[llvm_v4i32_ty],
                              [llvm_v4i32_ty, llvm_v8i16_ty, llvm_v8i16_ty],
                              [IntrNoMem]>;
  def int_x86_avx2_vpdpwsud_256
      : ClangBuiltin<"__builtin_ia32_vpdpwsud256">,
        DefaultAttrsIntrinsic<[llvm_v8i32_ty],
                              [llvm_v8i32_ty, llvm_v16i16_ty, llvm_v16i16_ty],
                              [IntrNoMem]>;
  def int_x86_avx2_vpdpwsuds_128
      : ClangBuiltin<"__builtin_ia32_vpdpwsuds128">,
        DefaultAttrsIntrinsic<[llvm_v4i32_ty],
                              [llvm_v4i32_ty, llvm_v8i16_ty, llvm_v8i16_ty],
                              [IntrNoMem]>;
  def int_x86_avx2_vpdpwsuds_256
      : ClangBuiltin<"__builtin_ia32_vpdpwsuds256">,
        DefaultAttrsIntrinsic<[llvm_v8i32_ty],
                              [llvm_v8i32_ty, llvm_v16i16_ty, llvm_v16i16_ty],
                              [IntrNoMem]>;
  def int_x86_avx2_vpdpwusd_128
      : ClangBuiltin<"__builtin_ia32_vpdpwusd128">,
        DefaultAttrsIntrinsic<[llvm_v4i32_ty],
                              [llvm_v4i32_ty, llvm_v8i16_ty, llvm_v8i16_ty],
                              [IntrNoMem]>;
  def int_x86_avx2_vpdpwusd_256
      : ClangBuiltin<"__builtin_ia32_vpdpwusd256">,
        DefaultAttrsIntrinsic<[llvm_v8i32_ty],
                              [llvm_v8i32_ty, llvm_v16i16_ty, llvm_v16i16_ty],
                              [IntrNoMem]>;
  def int_x86_avx2_vpdpwusds_128
      : ClangBuiltin<"__builtin_ia32_vpdpwusds128">,
        DefaultAttrsIntrinsic<[llvm_v4i32_ty],
                              [llvm_v4i32_ty, llvm_v8i16_ty, llvm_v8i16_ty],
                              [IntrNoMem]>;
  def int_x86_avx2_vpdpwusds_256
      : ClangBuiltin<"__builtin_ia32_vpdpwusds256">,
        DefaultAttrsIntrinsic<[llvm_v8i32_ty],
                              [llvm_v8i32_ty, llvm_v16i16_ty, llvm_v16i16_ty],
                              [IntrNoMem]>;
  def int_x86_avx2_vpdpwuud_128
      : ClangBuiltin<"__builtin_ia32_vpdpwuud128">,
        DefaultAttrsIntrinsic<[llvm_v4i32_ty],
                              [llvm_v4i32_ty, llvm_v8i16_ty, llvm_v8i16_ty],
                              [IntrNoMem]>;
  def int_x86_avx2_vpdpwuud_256
      : ClangBuiltin<"__builtin_ia32_vpdpwuud256">,
        DefaultAttrsIntrinsic<[llvm_v8i32_ty],
                              [llvm_v8i32_ty, llvm_v16i16_ty, llvm_v16i16_ty],
                              [IntrNoMem]>;
  def int_x86_avx2_vpdpwuuds_128
      : ClangBuiltin<"__builtin_ia32_vpdpwuuds128">,
        DefaultAttrsIntrinsic<[llvm_v4i32_ty],
                              [llvm_v4i32_ty, llvm_v8i16_ty, llvm_v8i16_ty],
                              [IntrNoMem]>;
  def int_x86_avx2_vpdpwuuds_256
      : ClangBuiltin<"__builtin_ia32_vpdpwuuds256">,
        DefaultAttrsIntrinsic<[llvm_v8i32_ty],
                              [llvm_v8i32_ty, llvm_v16i16_ty, llvm_v16i16_ty],
                              [IntrNoMem]>;
}

//===----------------------------------------------------------------------===//
// XOP

let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_xop_vpermil2pd : ClangBuiltin<"__builtin_ia32_vpermil2pd">,
      DefaultAttrsIntrinsic<[llvm_v2f64_ty], [llvm_v2f64_ty, llvm_v2f64_ty,
                                              llvm_v2i64_ty, llvm_i8_ty],
                            [IntrNoMem, ImmArg<ArgIndex<3>>]>;

  def int_x86_xop_vpermil2pd_256 :
      ClangBuiltin<"__builtin_ia32_vpermil2pd256">,
      DefaultAttrsIntrinsic<[llvm_v4f64_ty], [llvm_v4f64_ty, llvm_v4f64_ty,
                                              llvm_v4i64_ty, llvm_i8_ty],
                            [IntrNoMem, ImmArg<ArgIndex<3>>]>;

  def int_x86_xop_vpermil2ps : ClangBuiltin<"__builtin_ia32_vpermil2ps">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty], [llvm_v4f32_ty, llvm_v4f32_ty,
                                              llvm_v4i32_ty, llvm_i8_ty],
                            [IntrNoMem, ImmArg<ArgIndex<3>>]>;
  def int_x86_xop_vpermil2ps_256 :
      ClangBuiltin<"__builtin_ia32_vpermil2ps256">,
      DefaultAttrsIntrinsic<[llvm_v8f32_ty], [llvm_v8f32_ty, llvm_v8f32_ty,
                                              llvm_v8i32_ty, llvm_i8_ty],
                            [IntrNoMem, ImmArg<ArgIndex<3>>]>;

  def int_x86_xop_vfrcz_pd : ClangBuiltin<"__builtin_ia32_vfrczpd">,
      DefaultAttrsIntrinsic<[llvm_v2f64_ty], [llvm_v2f64_ty], [IntrNoMem]>;
  def int_x86_xop_vfrcz_ps : ClangBuiltin<"__builtin_ia32_vfrczps">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty], [llvm_v4f32_ty], [IntrNoMem]>;
  def int_x86_xop_vfrcz_sd : ClangBuiltin<"__builtin_ia32_vfrczsd">,
      DefaultAttrsIntrinsic<[llvm_v2f64_ty], [llvm_v2f64_ty], [IntrNoMem]>;
  def int_x86_xop_vfrcz_ss : ClangBuiltin<"__builtin_ia32_vfrczss">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty], [llvm_v4f32_ty], [IntrNoMem]>;
  def int_x86_xop_vfrcz_pd_256 : ClangBuiltin<"__builtin_ia32_vfrczpd256">,
      DefaultAttrsIntrinsic<[llvm_v4f64_ty], [llvm_v4f64_ty], [IntrNoMem]>;
  def int_x86_xop_vfrcz_ps_256 : ClangBuiltin<"__builtin_ia32_vfrczps256">,
      DefaultAttrsIntrinsic<[llvm_v8f32_ty], [llvm_v8f32_ty], [IntrNoMem]>;

  def int_x86_xop_vphaddbd :
      ClangBuiltin<"__builtin_ia32_vphaddbd">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v16i8_ty], [IntrNoMem]>;
  def int_x86_xop_vphaddbq :
      ClangBuiltin<"__builtin_ia32_vphaddbq">,
      DefaultAttrsIntrinsic<[llvm_v2i64_ty], [llvm_v16i8_ty], [IntrNoMem]>;
  def int_x86_xop_vphaddbw :
      ClangBuiltin<"__builtin_ia32_vphaddbw">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty], [llvm_v16i8_ty], [IntrNoMem]>;
  def int_x86_xop_vphadddq :
      ClangBuiltin<"__builtin_ia32_vphadddq">,
      DefaultAttrsIntrinsic<[llvm_v2i64_ty], [llvm_v4i32_ty], [IntrNoMem]>;
  def int_x86_xop_vphaddubd :
      ClangBuiltin<"__builtin_ia32_vphaddubd">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v16i8_ty], [IntrNoMem]>;
  def int_x86_xop_vphaddubq :
      ClangBuiltin<"__builtin_ia32_vphaddubq">,
      DefaultAttrsIntrinsic<[llvm_v2i64_ty], [llvm_v16i8_ty], [IntrNoMem]>;
  def int_x86_xop_vphaddubw :
      ClangBuiltin<"__builtin_ia32_vphaddubw">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty], [llvm_v16i8_ty], [IntrNoMem]>;
  def int_x86_xop_vphaddudq :
      ClangBuiltin<"__builtin_ia32_vphaddudq">,
      DefaultAttrsIntrinsic<[llvm_v2i64_ty], [llvm_v4i32_ty], [IntrNoMem]>;
  def int_x86_xop_vphadduwd :
      ClangBuiltin<"__builtin_ia32_vphadduwd">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v8i16_ty], [IntrNoMem]>;
  def int_x86_xop_vphadduwq :
      ClangBuiltin<"__builtin_ia32_vphadduwq">,
      DefaultAttrsIntrinsic<[llvm_v2i64_ty], [llvm_v8i16_ty], [IntrNoMem]>;
  def int_x86_xop_vphaddwd :
      ClangBuiltin<"__builtin_ia32_vphaddwd">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v8i16_ty], [IntrNoMem]>;
  def int_x86_xop_vphaddwq :
      ClangBuiltin<"__builtin_ia32_vphaddwq">,
      DefaultAttrsIntrinsic<[llvm_v2i64_ty], [llvm_v8i16_ty], [IntrNoMem]>;
  def int_x86_xop_vphsubbw :
      ClangBuiltin<"__builtin_ia32_vphsubbw">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty], [llvm_v16i8_ty], [IntrNoMem]>;
  def int_x86_xop_vphsubdq :
      ClangBuiltin<"__builtin_ia32_vphsubdq">,
      DefaultAttrsIntrinsic<[llvm_v2i64_ty], [llvm_v4i32_ty], [IntrNoMem]>;
  def int_x86_xop_vphsubwd :
      ClangBuiltin<"__builtin_ia32_vphsubwd">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v8i16_ty], [IntrNoMem]>;
  def int_x86_xop_vpmacsdd :
      ClangBuiltin<"__builtin_ia32_vpmacsdd">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty],
                            [llvm_v4i32_ty, llvm_v4i32_ty, llvm_v4i32_ty],
                            [IntrNoMem, Commutative]>;
  def int_x86_xop_vpmacsdqh :
      ClangBuiltin<"__builtin_ia32_vpmacsdqh">,
      DefaultAttrsIntrinsic<[llvm_v2i64_ty],
                            [llvm_v4i32_ty, llvm_v4i32_ty, llvm_v2i64_ty],
                            [IntrNoMem, Commutative]>;
  def int_x86_xop_vpmacsdql :
      ClangBuiltin<"__builtin_ia32_vpmacsdql">,
      DefaultAttrsIntrinsic<[llvm_v2i64_ty],
                            [llvm_v4i32_ty, llvm_v4i32_ty, llvm_v2i64_ty],
                            [IntrNoMem, Commutative]>;
  def int_x86_xop_vpmacssdd :
      ClangBuiltin<"__builtin_ia32_vpmacssdd">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty],
                            [llvm_v4i32_ty, llvm_v4i32_ty, llvm_v4i32_ty],
                            [IntrNoMem, Commutative]>;
  def int_x86_xop_vpmacssdqh :
      ClangBuiltin<"__builtin_ia32_vpmacssdqh">,
      DefaultAttrsIntrinsic<[llvm_v2i64_ty],
                            [llvm_v4i32_ty, llvm_v4i32_ty, llvm_v2i64_ty],
                            [IntrNoMem, Commutative]>;
  def int_x86_xop_vpmacssdql :
      ClangBuiltin<"__builtin_ia32_vpmacssdql">,
      DefaultAttrsIntrinsic<[llvm_v2i64_ty],
                            [llvm_v4i32_ty, llvm_v4i32_ty, llvm_v2i64_ty],
                            [IntrNoMem, Commutative]>;
  def int_x86_xop_vpmacsswd :
      ClangBuiltin<"__builtin_ia32_vpmacsswd">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty],
                            [llvm_v8i16_ty, llvm_v8i16_ty, llvm_v4i32_ty],
                            [IntrNoMem, Commutative]>;
  def int_x86_xop_vpmacssww :
      ClangBuiltin<"__builtin_ia32_vpmacssww">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty],
                            [llvm_v8i16_ty, llvm_v8i16_ty, llvm_v8i16_ty],
                            [IntrNoMem, Commutative]>;
  def int_x86_xop_vpmacswd :
      ClangBuiltin<"__builtin_ia32_vpmacswd">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty],
                            [llvm_v8i16_ty, llvm_v8i16_ty, llvm_v4i32_ty],
                            [IntrNoMem, Commutative]>;
  def int_x86_xop_vpmacsww :
      ClangBuiltin<"__builtin_ia32_vpmacsww">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty],
                            [llvm_v8i16_ty, llvm_v8i16_ty, llvm_v8i16_ty],
                            [IntrNoMem, Commutative]>;
  def int_x86_xop_vpmadcsswd :
      ClangBuiltin<"__builtin_ia32_vpmadcsswd">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty],
                            [llvm_v8i16_ty, llvm_v8i16_ty, llvm_v4i32_ty],
                            [IntrNoMem, Commutative]>;
  def int_x86_xop_vpmadcswd :
      ClangBuiltin<"__builtin_ia32_vpmadcswd">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty],
                            [llvm_v8i16_ty, llvm_v8i16_ty, llvm_v4i32_ty],
                            [IntrNoMem, Commutative]>;
  def int_x86_xop_vpperm :
      ClangBuiltin<"__builtin_ia32_vpperm">,
      DefaultAttrsIntrinsic<[llvm_v16i8_ty],
                            [llvm_v16i8_ty, llvm_v16i8_ty, llvm_v16i8_ty],
                            [IntrNoMem]>;
  def int_x86_xop_vpshab :
      ClangBuiltin<"__builtin_ia32_vpshab">,
      DefaultAttrsIntrinsic<[llvm_v16i8_ty], [llvm_v16i8_ty, llvm_v16i8_ty],
                            [IntrNoMem]>;
  def int_x86_xop_vpshad :
      ClangBuiltin<"__builtin_ia32_vpshad">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v4i32_ty, llvm_v4i32_ty],
                            [IntrNoMem]>;
  def int_x86_xop_vpshaq :
      ClangBuiltin<"__builtin_ia32_vpshaq">,
      DefaultAttrsIntrinsic<[llvm_v2i64_ty], [llvm_v2i64_ty, llvm_v2i64_ty],
                            [IntrNoMem]>;
  def int_x86_xop_vpshaw :
      ClangBuiltin<"__builtin_ia32_vpshaw">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty], [llvm_v8i16_ty, llvm_v8i16_ty],
                            [IntrNoMem]>;
  def int_x86_xop_vpshlb :
      ClangBuiltin<"__builtin_ia32_vpshlb">,
      DefaultAttrsIntrinsic<[llvm_v16i8_ty], [llvm_v16i8_ty, llvm_v16i8_ty],
                            [IntrNoMem]>;
  def int_x86_xop_vpshld :
      ClangBuiltin<"__builtin_ia32_vpshld">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v4i32_ty, llvm_v4i32_ty],
                            [IntrNoMem]>;
  def int_x86_xop_vpshlq :
      ClangBuiltin<"__builtin_ia32_vpshlq">,
      DefaultAttrsIntrinsic<[llvm_v2i64_ty], [llvm_v2i64_ty, llvm_v2i64_ty],
                            [IntrNoMem]>;
  def int_x86_xop_vpshlw :
      ClangBuiltin<"__builtin_ia32_vpshlw">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty], [llvm_v8i16_ty, llvm_v8i16_ty],
                            [IntrNoMem]>;
}

//===----------------------------------------------------------------------===//
// LWP
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_llwpcb :
              ClangBuiltin<"__builtin_ia32_llwpcb">,
              Intrinsic<[], [llvm_ptr_ty], []>;
  def int_x86_slwpcb :
              ClangBuiltin<"__builtin_ia32_slwpcb">,
              Intrinsic<[llvm_ptr_ty], [], []>;
  def int_x86_lwpins32 :
              ClangBuiltin<"__builtin_ia32_lwpins32">,
              Intrinsic<[llvm_i8_ty], [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
                        [ImmArg<ArgIndex<2>>]>;
  def int_x86_lwpins64 :
              ClangBuiltin<"__builtin_ia32_lwpins64">,
              Intrinsic<[llvm_i8_ty], [llvm_i64_ty, llvm_i32_ty, llvm_i32_ty],
                        [ImmArg<ArgIndex<2>>]>;
  def int_x86_lwpval32 :
              ClangBuiltin<"__builtin_ia32_lwpval32">,
              Intrinsic<[], [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
                        [ImmArg<ArgIndex<2>>]>;
  def int_x86_lwpval64 :
              ClangBuiltin<"__builtin_ia32_lwpval64">,
              Intrinsic<[], [llvm_i64_ty, llvm_i32_ty, llvm_i32_ty],
                        [ImmArg<ArgIndex<2>>]>;
}

//===----------------------------------------------------------------------===//
// Native 3DNow! values. These preserve the instruction's packed arithmetic,
// conversion and processor-specific reciprocal/refinement behavior. Like the
// MMX value intrinsics below, they do not expose an ambient x87 state ABI.
// Use EMMS/FEMMS to end MMX use before entering x87 code.
let TargetPrefix = "x86" in {
  def int_x86_3dnow_pavgusb :
      ClangBuiltin<"__builtin_ia32_pavgusb">,
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_3dnow_pf2id :
      ClangBuiltin<"__builtin_ia32_pf2id">,
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_3dnow_pfacc :
      ClangBuiltin<"__builtin_ia32_pfacc">,
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_3dnow_pfadd :
      ClangBuiltin<"__builtin_ia32_pfadd">,
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_3dnow_pfcmpeq :
      ClangBuiltin<"__builtin_ia32_pfcmpeq">,
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_3dnow_pfcmpge :
      ClangBuiltin<"__builtin_ia32_pfcmpge">,
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_3dnow_pfcmpgt :
      ClangBuiltin<"__builtin_ia32_pfcmpgt">,
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_3dnow_pfmax :
      ClangBuiltin<"__builtin_ia32_pfmax">,
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_3dnow_pfmin :
      ClangBuiltin<"__builtin_ia32_pfmin">,
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_3dnow_pfmul :
      ClangBuiltin<"__builtin_ia32_pfmul">,
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_3dnow_pfrcp :
      ClangBuiltin<"__builtin_ia32_pfrcp">,
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_3dnow_pfrcpit1 :
      ClangBuiltin<"__builtin_ia32_pfrcpit1">,
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_3dnow_pfrcpit2 :
      ClangBuiltin<"__builtin_ia32_pfrcpit2">,
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_3dnow_pfrsqit1 :
      ClangBuiltin<"__builtin_ia32_pfrsqit1">,
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_3dnow_pfrsqrt :
      ClangBuiltin<"__builtin_ia32_pfrsqrt">,
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_3dnow_pfsub :
      ClangBuiltin<"__builtin_ia32_pfsub">,
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_3dnow_pfsubr :
      ClangBuiltin<"__builtin_ia32_pfsubr">,
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_3dnow_pi2fd :
      ClangBuiltin<"__builtin_ia32_pi2fd">,
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_3dnow_pmulhrw :
      ClangBuiltin<"__builtin_ia32_pmulhrw">,
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_3dnowa_pf2iw :
      ClangBuiltin<"__builtin_ia32_pf2iw">,
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_3dnowa_pfnacc :
      ClangBuiltin<"__builtin_ia32_pfnacc">,
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_3dnowa_pfpnacc :
      ClangBuiltin<"__builtin_ia32_pfpnacc">,
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_3dnowa_pi2fw :
      ClangBuiltin<"__builtin_ia32_pi2fw">,
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_3dnowa_pswapd :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty],
                            [IntrNoMem]>;
}

//===----------------------------------------------------------------------===//
// x87 control state

let TargetPrefix = "x86" in {
  // FNOP is a waiting x87 operation, not an integer NOP. It can report a
  // pending exception and changes x87 instruction/status state. Keep repeated
  // calls and their order relative to environment saves and memory accesses.
  def int_x86_fnop : ClangBuiltin<"__builtin_ia32_fnop">,
                    Intrinsic<[], [], []>;
  // Preserve the two-byte memory access, ambient control/status dependencies
  // and faults. FNSTCW is nonwaiting; FLDCW checks pending x87 exceptions.
  // Neither is an ordinary load/store of a compiler-managed scalar value.
  def int_x86_fnstcw : ClangBuiltin<"__builtin_ia32_fnstcw">,
                      Intrinsic<[], [llvm_ptr_ty], []>;
  def int_x86_fldcw : ClangBuiltin<"__builtin_ia32_fldcw">,
                     Intrinsic<[], [llvm_ptr_ty], []>;
  // Nonwaiting status reads retain both native operand forms. The memory
  // form must not become an AX read followed by an ordinary compiler store.
  def int_x86_fnstsw : ClangBuiltin<"__builtin_ia32_fnstsw">,
                      Intrinsic<[llvm_i16_ty], [], []>;
  def int_x86_fnstsw_mem : ClangBuiltin<"__builtin_ia32_fnstsw_mem">,
                          Intrinsic<[], [llvm_ptr_ty], []>;
  def int_x86_fnclex : ClangBuiltin<"__builtin_ia32_fnclex">,
                      Intrinsic<[], [], []>;
  def int_x86_fninit : ClangBuiltin<"__builtin_ia32_fninit">,
                      Intrinsic<[], [], []>;
  // FWAIT checks pending unmasked exceptions; it is not a compiler fence.
  def int_x86_fwait : ClangBuiltin<"__builtin_ia32_fwait">,
                     Intrinsic<[], [], []>;
  // The suffix selects the operand-size format, not the address width:
  // 14/28-byte environments and 94/108-byte complete legacy x87 images.
  foreach Size = [16, 32] in {
    def int_x86_fnstenv#Size : ClangBuiltin<"__builtin_ia32_fnstenv"#Size>,
                              Intrinsic<[], [llvm_ptr_ty], []>;
    def int_x86_fldenv#Size : ClangBuiltin<"__builtin_ia32_fldenv"#Size>,
                             Intrinsic<[], [llvm_ptr_ty], []>;
    def int_x86_fnsave#Size : ClangBuiltin<"__builtin_ia32_fnsave"#Size>,
                             Intrinsic<[], [llvm_ptr_ty], []>;
    def int_x86_frstor#Size : ClangBuiltin<"__builtin_ia32_frstor"#Size>,
                             Intrinsic<[], [llvm_ptr_ty], []>;
  }
}

//===----------------------------------------------------------------------===//
// MMX

// Empty MMX state op.
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_mmx_emms  : ClangBuiltin<"__builtin_ia32_emms">,
              Intrinsic<[], [], []>;
  // FEMMS also leaves the MMX/x87 register payloads undefined. Keep the
  // original instruction and its state effects, including unused/repeated
  // calls; replacing it with EMMS changes the architectural contract.
  def int_x86_mmx_femms : ClangBuiltin<"__builtin_ia32_femms">,
              Intrinsic<[], [], []>;
}

// Integer arithmetic ops.
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  // Addition
  def int_x86_mmx_padd_b :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem, Commutative]>;
  def int_x86_mmx_padd_w :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem, Commutative]>;
  def int_x86_mmx_padd_d :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem, Commutative]>;
  def int_x86_mmx_padd_q :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem, Commutative]>;

  def int_x86_mmx_padds_b :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem, Commutative]>;
  def int_x86_mmx_padds_w :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem, Commutative]>;

  def int_x86_mmx_paddus_b :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem, Commutative]>;
  def int_x86_mmx_paddus_w :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem, Commutative]>;

  // Subtraction
  def int_x86_mmx_psub_b :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_mmx_psub_w :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_mmx_psub_d :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_mmx_psub_q :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;

  def int_x86_mmx_psubs_b :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_mmx_psubs_w :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;

  def int_x86_mmx_psubus_b :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_mmx_psubus_w :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;

  // Multiplication
  def int_x86_mmx_pmulh_w :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem, Commutative]>;
  def int_x86_mmx_pmull_w :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem, Commutative]>;
  def int_x86_mmx_pmulhu_w :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem, Commutative]>;
  def int_x86_mmx_pmulu_dq :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem, Commutative]>;
  def int_x86_mmx_pmadd_wd :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem, Commutative]>;

  // Bitwise operations
  def int_x86_mmx_pand :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem, Commutative]>;
  def int_x86_mmx_pandn :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_mmx_por :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem, Commutative]>;
  def int_x86_mmx_pxor :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem, Commutative]>;

  // Averages
  def int_x86_mmx_pavg_b :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem, Commutative]>;
  def int_x86_mmx_pavg_w :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem, Commutative]>;

  // Maximum
  def int_x86_mmx_pmaxu_b :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem, Commutative]>;
  def int_x86_mmx_pmaxs_w :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem, Commutative]>;

  // Minimum
  def int_x86_mmx_pminu_b :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem, Commutative]>;
  def int_x86_mmx_pmins_w :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem, Commutative]>;

  // Packed sum of absolute differences
  def int_x86_mmx_psad_bw :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem, Commutative]>;
}

// Integer shift ops.
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  // Shift left logical
  def int_x86_mmx_psll_w :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_mmx_psll_d :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_mmx_psll_q :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;

  def int_x86_mmx_psrl_w :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_mmx_psrl_d :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_mmx_psrl_q :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;

  def int_x86_mmx_psra_w :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_mmx_psra_d :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;

  // Oddly these don't require an immediate due to a gcc compatibility issue.
  def int_x86_mmx_pslli_w :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_i32_ty],
                            [IntrNoMem]>;
  def int_x86_mmx_pslli_d :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_i32_ty],
                            [IntrNoMem]>;
  def int_x86_mmx_pslli_q :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_i32_ty],
                            [IntrNoMem]>;

  def int_x86_mmx_psrli_w :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_i32_ty],
                            [IntrNoMem]>;
  def int_x86_mmx_psrli_d :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_i32_ty],
                            [IntrNoMem]>;
  def int_x86_mmx_psrli_q :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_i32_ty],
                            [IntrNoMem]>;

  def int_x86_mmx_psrai_w :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_i32_ty],
                            [IntrNoMem]>;
  def int_x86_mmx_psrai_d :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_i32_ty],
                            [IntrNoMem]>;
}
// Permute
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_avx512_permvar_df_256 : ClangBuiltin<"__builtin_ia32_permvardf256">,
      DefaultAttrsIntrinsic<[llvm_v4f64_ty], [llvm_v4f64_ty, llvm_v4i64_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_permvar_df_512 : ClangBuiltin<"__builtin_ia32_permvardf512">,
      DefaultAttrsIntrinsic<[llvm_v8f64_ty], [llvm_v8f64_ty, llvm_v8i64_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_permvar_di_256 : ClangBuiltin<"__builtin_ia32_permvardi256">,
      DefaultAttrsIntrinsic<[llvm_v4i64_ty], [llvm_v4i64_ty, llvm_v4i64_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_permvar_di_512 : ClangBuiltin<"__builtin_ia32_permvardi512">,
      DefaultAttrsIntrinsic<[llvm_v8i64_ty], [llvm_v8i64_ty, llvm_v8i64_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_permvar_hi_128 : ClangBuiltin<"__builtin_ia32_permvarhi128">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty], [llvm_v8i16_ty, llvm_v8i16_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_permvar_hi_256 : ClangBuiltin<"__builtin_ia32_permvarhi256">,
      DefaultAttrsIntrinsic<[llvm_v16i16_ty], [llvm_v16i16_ty, llvm_v16i16_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_permvar_hi_512 : ClangBuiltin<"__builtin_ia32_permvarhi512">,
      DefaultAttrsIntrinsic<[llvm_v32i16_ty], [llvm_v32i16_ty, llvm_v32i16_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_permvar_qi_128 : ClangBuiltin<"__builtin_ia32_permvarqi128">,
      DefaultAttrsIntrinsic<[llvm_v16i8_ty], [llvm_v16i8_ty, llvm_v16i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_permvar_qi_256 : ClangBuiltin<"__builtin_ia32_permvarqi256">,
      DefaultAttrsIntrinsic<[llvm_v32i8_ty], [llvm_v32i8_ty, llvm_v32i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_permvar_qi_512 : ClangBuiltin<"__builtin_ia32_permvarqi512">,
      DefaultAttrsIntrinsic<[llvm_v64i8_ty], [llvm_v64i8_ty, llvm_v64i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_permvar_sf_512 : ClangBuiltin<"__builtin_ia32_permvarsf512">,
      DefaultAttrsIntrinsic<[llvm_v16f32_ty], [llvm_v16f32_ty, llvm_v16i32_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_permvar_si_512 : ClangBuiltin<"__builtin_ia32_permvarsi512">,
      DefaultAttrsIntrinsic<[llvm_v16i32_ty], [llvm_v16i32_ty, llvm_v16i32_ty],
                            [IntrNoMem]>;
}
// Pack ops.
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_mmx_packsswb :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_mmx_packssdw :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_mmx_packuswb :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;
}

// Unpacking ops.
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_mmx_punpckhbw :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_mmx_punpckhwd :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_mmx_punpckhdq :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_mmx_punpcklbw :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_mmx_punpcklwd :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_mmx_punpckldq :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;
}

// Integer comparison ops
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_mmx_pcmpeq_b :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem, Commutative]>;
  def int_x86_mmx_pcmpeq_w :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem, Commutative]>;
  def int_x86_mmx_pcmpeq_d :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem, Commutative]>;

  def int_x86_mmx_pcmpgt_b :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_mmx_pcmpgt_w :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;
  def int_x86_mmx_pcmpgt_d :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty], [llvm_x86mmx_ty, llvm_x86mmx_ty],
                            [IntrNoMem]>;
}

// Misc.
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_mmx_maskmovq :
              Intrinsic<[], [llvm_x86mmx_ty, llvm_x86mmx_ty, llvm_ptr_ty], []>;

  def int_x86_mmx_pmovmskb :
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_x86mmx_ty], [IntrNoMem]>;

  def int_x86_mmx_movnt_dq :
              Intrinsic<[], [llvm_ptr_ty, llvm_x86mmx_ty], []>;

  def int_x86_mmx_palignr_b :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty],
                            [llvm_x86mmx_ty, llvm_x86mmx_ty, llvm_i8_ty],
                            [IntrNoMem, ImmArg<ArgIndex<2>>]>;

  def int_x86_mmx_pextr_w :
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_x86mmx_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;

  def int_x86_mmx_pinsr_w :
      DefaultAttrsIntrinsic<[llvm_x86mmx_ty],
                            [llvm_x86mmx_ty, llvm_i32_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<2>>]>;
}

//===----------------------------------------------------------------------===//
// BMI

let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_bmi_bextr_32 : ClangBuiltin<"__builtin_ia32_bextr_u32">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_i32_ty, llvm_i32_ty],
                            [IntrNoMem]>;
  def int_x86_bmi_bextr_64 : ClangBuiltin<"__builtin_ia32_bextr_u64">,
      DefaultAttrsIntrinsic<[llvm_i64_ty], [llvm_i64_ty, llvm_i64_ty],
                            [IntrNoMem]>;
  def int_x86_bmi_bzhi_32 : ClangBuiltin<"__builtin_ia32_bzhi_si">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_i32_ty, llvm_i32_ty],
                            [IntrNoMem]>;
  def int_x86_bmi_bzhi_64 : ClangBuiltin<"__builtin_ia32_bzhi_di">,
      DefaultAttrsIntrinsic<[llvm_i64_ty], [llvm_i64_ty, llvm_i64_ty],
                            [IntrNoMem]>;
  def int_x86_bmi_pdep_32 : ClangBuiltin<"__builtin_ia32_pdep_si">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_i32_ty, llvm_i32_ty],
                            [IntrNoMem]>;
  def int_x86_bmi_pdep_64 : ClangBuiltin<"__builtin_ia32_pdep_di">,
      DefaultAttrsIntrinsic<[llvm_i64_ty], [llvm_i64_ty, llvm_i64_ty],
                            [IntrNoMem]>;
  def int_x86_bmi_pext_32 : ClangBuiltin<"__builtin_ia32_pext_si">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_i32_ty, llvm_i32_ty],
                            [IntrNoMem]>;
  def int_x86_bmi_pext_64 : ClangBuiltin<"__builtin_ia32_pext_di">,
      DefaultAttrsIntrinsic<[llvm_i64_ty], [llvm_i64_ty, llvm_i64_ty],
                            [IntrNoMem]>;
}

//===----------------------------------------------------------------------===//
// FS/GS Base

let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_rdfsbase_32 : ClangBuiltin<"__builtin_ia32_rdfsbase32">,
              Intrinsic<[llvm_i32_ty], []>;
  def int_x86_rdgsbase_32 : ClangBuiltin<"__builtin_ia32_rdgsbase32">,
              Intrinsic<[llvm_i32_ty], []>;
  def int_x86_rdfsbase_64 : ClangBuiltin<"__builtin_ia32_rdfsbase64">,
              Intrinsic<[llvm_i64_ty], []>;
  def int_x86_rdgsbase_64 : ClangBuiltin<"__builtin_ia32_rdgsbase64">,
              Intrinsic<[llvm_i64_ty], []>;
  def int_x86_wrfsbase_32 : ClangBuiltin<"__builtin_ia32_wrfsbase32">,
              Intrinsic<[], [llvm_i32_ty]>;
  def int_x86_wrgsbase_32 : ClangBuiltin<"__builtin_ia32_wrgsbase32">,
              Intrinsic<[], [llvm_i32_ty]>;
  def int_x86_wrfsbase_64 : ClangBuiltin<"__builtin_ia32_wrfsbase64">,
              Intrinsic<[], [llvm_i64_ty]>;
  def int_x86_wrgsbase_64 : ClangBuiltin<"__builtin_ia32_wrgsbase64">,
              Intrinsic<[], [llvm_i64_ty]>;
}

//===----------------------------------------------------------------------===//
// FXSR
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_fxrstor : ClangBuiltin<"__builtin_ia32_fxrstor">,
              Intrinsic<[], [llvm_ptr_ty], []>;
  def int_x86_fxrstor64 : ClangBuiltin<"__builtin_ia32_fxrstor64">,
              Intrinsic<[], [llvm_ptr_ty], []>;
  def int_x86_fxsave : ClangBuiltin<"__builtin_ia32_fxsave">,
              Intrinsic<[], [llvm_ptr_ty], []>;
  def int_x86_fxsave64 : ClangBuiltin<"__builtin_ia32_fxsave64">,
              Intrinsic<[], [llvm_ptr_ty], []>;
}

//===----------------------------------------------------------------------===//
// XSAVE
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_xsave :
              Intrinsic<[], [llvm_ptr_ty, llvm_i32_ty, llvm_i32_ty], []>;
  def int_x86_xsave64 :
              Intrinsic<[], [llvm_ptr_ty, llvm_i32_ty, llvm_i32_ty], []>;
  def int_x86_xrstor :
              Intrinsic<[], [llvm_ptr_ty, llvm_i32_ty, llvm_i32_ty], []>;
  def int_x86_xrstor64 :
              Intrinsic<[], [llvm_ptr_ty, llvm_i32_ty, llvm_i32_ty], []>;
  def int_x86_xsaveopt :
              Intrinsic<[], [llvm_ptr_ty, llvm_i32_ty, llvm_i32_ty], []>;
  def int_x86_xsaveopt64 :
              Intrinsic<[], [llvm_ptr_ty, llvm_i32_ty, llvm_i32_ty], []>;
  def int_x86_xrstors :
              Intrinsic<[], [llvm_ptr_ty, llvm_i32_ty, llvm_i32_ty], []>;
  def int_x86_xrstors64 :
              Intrinsic<[], [llvm_ptr_ty, llvm_i32_ty, llvm_i32_ty], []>;
  def int_x86_xsavec :
              Intrinsic<[], [llvm_ptr_ty, llvm_i32_ty, llvm_i32_ty], []>;
  def int_x86_xsavec64 :
              Intrinsic<[], [llvm_ptr_ty, llvm_i32_ty, llvm_i32_ty], []>;
  def int_x86_xsaves :
              Intrinsic<[], [llvm_ptr_ty, llvm_i32_ty, llvm_i32_ty], []>;
  def int_x86_xsaves64 :
              Intrinsic<[], [llvm_ptr_ty, llvm_i32_ty, llvm_i32_ty], []>;
  def int_x86_xgetbv :
              Intrinsic<[llvm_i64_ty], [llvm_i32_ty], []>;
  def int_x86_xsetbv :
              Intrinsic<[], [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty], []>;
}

//===----------------------------------------------------------------------===//
// CLFLUSHOPT and CLWB
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_clflushopt : ClangBuiltin<"__builtin_ia32_clflushopt">,
              Intrinsic<[], [llvm_ptr_ty], []>;

  def int_x86_clwb : ClangBuiltin<"__builtin_ia32_clwb">,
              Intrinsic<[], [llvm_ptr_ty], []>;
}

//===----------------------------------------------------------------------===//
// Support protection key
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_rdpkru : ClangBuiltin <"__builtin_ia32_rdpkru">,
              Intrinsic<[llvm_i32_ty], [], []>;
  def int_x86_wrpkru : ClangBuiltin<"__builtin_ia32_wrpkru">,
              Intrinsic<[], [llvm_i32_ty], []>;
}
//===----------------------------------------------------------------------===//
// Half float conversion

let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_vcvtps2ph_128 : ClangBuiltin<"__builtin_ia32_vcvtps2ph">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty], [llvm_v4f32_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_vcvtps2ph_256 : ClangBuiltin<"__builtin_ia32_vcvtps2ph256">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty], [llvm_v8f32_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx512_mask_vcvtph2ps_512 :
      DefaultAttrsIntrinsic<[llvm_v16f32_ty], [llvm_v16i16_ty, llvm_v16f32_ty,
                                           llvm_i16_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<3>>]>;
  def int_x86_avx512_mask_vcvtps2ph_512 : ClangBuiltin<"__builtin_ia32_vcvtps2ph512_mask">,
      DefaultAttrsIntrinsic<[llvm_v16i16_ty], [llvm_v16f32_ty, llvm_i32_ty,
                                               llvm_v16i16_ty, llvm_i16_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx512_mask_vcvtps2ph_256 : ClangBuiltin<"__builtin_ia32_vcvtps2ph256_mask">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty], [llvm_v8f32_ty, llvm_i32_ty,
                                           llvm_v8i16_ty, llvm_i8_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx512_mask_vcvtps2ph_128 : ClangBuiltin<"__builtin_ia32_vcvtps2ph_mask">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty], [llvm_v4f32_ty, llvm_i32_ty,
                                               llvm_v8i16_ty, llvm_i8_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
}

//===----------------------------------------------------------------------===//
// TBM

let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_tbm_bextri_u32 : ClangBuiltin<"__builtin_ia32_bextri_u32">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_i32_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_tbm_bextri_u64 : ClangBuiltin<"__builtin_ia32_bextri_u64">,
      DefaultAttrsIntrinsic<[llvm_i64_ty], [llvm_i64_ty, llvm_i64_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
}

//===----------------------------------------------------------------------===//
// RDRAND intrinsics - Return a random value and whether it is valid.
// RDSEED intrinsics - Return a NIST SP800-90B & C compliant random value and
// whether it is valid.

let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  // These are declared side-effecting so they don't get eliminated by CSE or
  // LICM.
  def int_x86_rdrand_16 : Intrinsic<[llvm_i16_ty, llvm_i32_ty], [], []>;
  def int_x86_rdrand_32 : Intrinsic<[llvm_i32_ty, llvm_i32_ty], [], []>;
  def int_x86_rdrand_64 : Intrinsic<[llvm_i64_ty, llvm_i32_ty], [], []>;
  def int_x86_rdseed_16 : Intrinsic<[llvm_i16_ty, llvm_i32_ty], [], []>;
  def int_x86_rdseed_32 : Intrinsic<[llvm_i32_ty, llvm_i32_ty], [], []>;
  def int_x86_rdseed_64 : Intrinsic<[llvm_i64_ty, llvm_i32_ty], [], []>;
}

//===----------------------------------------------------------------------===//
// ADX

let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  // Explicit ADX value APIs keep CF and OF as separate SSA carry chains.
  // Any nonzero carry byte supplies one; the result is {carry, sum}.
  foreach op = ["adcx", "adox"] in {
    def int_x86_#op#_32:
        DefaultAttrsIntrinsic<[llvm_i8_ty, llvm_i32_ty],
                              [llvm_i8_ty, llvm_i32_ty, llvm_i32_ty],
                              [IntrNoMem]>;
    def int_x86_#op#_64:
        DefaultAttrsIntrinsic<[llvm_i8_ty, llvm_i64_ty],
                              [llvm_i8_ty, llvm_i64_ty, llvm_i64_ty],
                              [IntrNoMem]>;
  }
  def int_x86_addcarry_32:
      DefaultAttrsIntrinsic<[llvm_i8_ty, llvm_i32_ty],
                            [llvm_i8_ty, llvm_i32_ty, llvm_i32_ty],
                            [IntrNoMem]>;
  def int_x86_addcarry_64:
      DefaultAttrsIntrinsic<[llvm_i8_ty, llvm_i64_ty],
                            [llvm_i8_ty, llvm_i64_ty, llvm_i64_ty],
                            [IntrNoMem]>;
  def int_x86_subborrow_32:
      DefaultAttrsIntrinsic<[llvm_i8_ty, llvm_i32_ty],
                            [llvm_i8_ty, llvm_i32_ty, llvm_i32_ty],
                            [IntrNoMem]>;
  def int_x86_subborrow_64:
      DefaultAttrsIntrinsic<[llvm_i8_ty, llvm_i64_ty],
                            [llvm_i8_ty, llvm_i64_ty, llvm_i64_ty],
                            [IntrNoMem]>;
}

//===----------------------------------------------------------------------===//
// RTM intrinsics. Transactional Memory support.

let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  // One native checkpoint contains an immediate abort. Entry must be outside
  // RTM/HLE; the result is the actual EAX abort status, including early aborts.
  def int_x86_rtm_abort_pair : Intrinsic<[llvm_i32_ty], [llvm_i32_ty],
      [IntrConvergent, IntrNoDuplicate, ImmArg<ArgIndex<0>>]>;
  def int_x86_xbegin : ClangBuiltin<"__builtin_ia32_xbegin">,
              Intrinsic<[llvm_i32_ty], [], []>;
  def int_x86_xend : ClangBuiltin<"__builtin_ia32_xend">,
              Intrinsic<[], [], []>;
  def int_x86_xabort : ClangBuiltin<"__builtin_ia32_xabort">,
              Intrinsic<[], [llvm_i8_ty], [ImmArg<ArgIndex<0>>]>;
  def int_x86_xtest : ClangBuiltin<"__builtin_ia32_xtest">,
              Intrinsic<[llvm_i32_ty], [], []>;
}

//===----------------------------------------------------------------------===//
// AVX512

// Mask ops
let TargetPrefix = "x86" in {
  def int_x86_avx512_kadd_b :
      DefaultAttrsIntrinsic<[llvm_v8i1_ty], [llvm_v8i1_ty, llvm_v8i1_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_kadd_w :
      DefaultAttrsIntrinsic<[llvm_v16i1_ty], [llvm_v16i1_ty, llvm_v16i1_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_kadd_d :
      DefaultAttrsIntrinsic<[llvm_v32i1_ty], [llvm_v32i1_ty, llvm_v32i1_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_kadd_q :
      DefaultAttrsIntrinsic<[llvm_v64i1_ty], [llvm_v64i1_ty, llvm_v64i1_ty],
                            [IntrNoMem]>;

  def int_x86_avx512_ktestc_b :
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v8i1_ty, llvm_v8i1_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_ktestc_w :
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v16i1_ty, llvm_v16i1_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_ktestc_d :
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v32i1_ty, llvm_v32i1_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_ktestc_q :
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v64i1_ty, llvm_v64i1_ty],
                            [IntrNoMem]>;

  def int_x86_avx512_ktestz_b :
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v8i1_ty, llvm_v8i1_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_ktestz_w :
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v16i1_ty, llvm_v16i1_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_ktestz_d :
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v32i1_ty, llvm_v32i1_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_ktestz_q :
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v64i1_ty, llvm_v64i1_ty],
                            [IntrNoMem]>;
}

// Conversion ops
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_avx512_cvttss2si : ClangBuiltin<"__builtin_ia32_vcvttss2si32">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v4f32_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx512_cvttss2si64 : ClangBuiltin<"__builtin_ia32_vcvttss2si64">,
      DefaultAttrsIntrinsic<[llvm_i64_ty], [llvm_v4f32_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx512_cvttss2usi : ClangBuiltin<"__builtin_ia32_vcvttss2usi32">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v4f32_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx512_cvttss2usi64 : ClangBuiltin<"__builtin_ia32_vcvttss2usi64">,
      DefaultAttrsIntrinsic<[llvm_i64_ty], [llvm_v4f32_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx512_cvtusi2ss : ClangBuiltin<"__builtin_ia32_cvtusi2ss32">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty],
                            [llvm_v4f32_ty, llvm_i32_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<2>>]>;
  def int_x86_avx512_cvtusi642ss : ClangBuiltin<"__builtin_ia32_cvtusi2ss64">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty],
                            [llvm_v4f32_ty, llvm_i64_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<2>>]>;
  def int_x86_avx512_cvttsd2si : ClangBuiltin<"__builtin_ia32_vcvttsd2si32">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v2f64_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx512_cvttsd2si64 : ClangBuiltin<"__builtin_ia32_vcvttsd2si64">,
      DefaultAttrsIntrinsic<[llvm_i64_ty], [llvm_v2f64_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx512_cvttsd2usi : ClangBuiltin<"__builtin_ia32_vcvttsd2usi32">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v2f64_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx512_cvttsd2usi64 : ClangBuiltin<"__builtin_ia32_vcvttsd2usi64">,
      DefaultAttrsIntrinsic<[llvm_i64_ty], [llvm_v2f64_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx512_cvtusi642sd : ClangBuiltin<"__builtin_ia32_cvtusi2sd64">,
      DefaultAttrsIntrinsic<[llvm_v2f64_ty],
                            [llvm_v2f64_ty, llvm_i64_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<2>>]>;
  def int_x86_avx512_vcvtss2usi32 : ClangBuiltin<"__builtin_ia32_vcvtss2usi32">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v4f32_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx512_vcvtss2usi64 : ClangBuiltin<"__builtin_ia32_vcvtss2usi64">,
      DefaultAttrsIntrinsic<[llvm_i64_ty], [llvm_v4f32_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx512_vcvtss2si32 : ClangBuiltin<"__builtin_ia32_vcvtss2si32">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v4f32_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx512_vcvtss2si64 : ClangBuiltin<"__builtin_ia32_vcvtss2si64">,
      DefaultAttrsIntrinsic<[llvm_i64_ty], [llvm_v4f32_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx512_vcvtsd2usi32 : ClangBuiltin<"__builtin_ia32_vcvtsd2usi32">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v2f64_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx512_vcvtsd2usi64 : ClangBuiltin<"__builtin_ia32_vcvtsd2usi64">,
      DefaultAttrsIntrinsic<[llvm_i64_ty], [llvm_v2f64_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx512_vcvtsd2si32 : ClangBuiltin<"__builtin_ia32_vcvtsd2si32">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v2f64_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx512_vcvtsd2si64 : ClangBuiltin<"__builtin_ia32_vcvtsd2si64">,
      DefaultAttrsIntrinsic<[llvm_i64_ty], [llvm_v2f64_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx512_cvtsi2ss32 : ClangBuiltin<"__builtin_ia32_cvtsi2ss32">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty],
                            [llvm_v4f32_ty, llvm_i32_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<2>>]>;
  def int_x86_avx512_cvtsi2ss64 : ClangBuiltin<"__builtin_ia32_cvtsi2ss64">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty],
                            [llvm_v4f32_ty, llvm_i64_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<2>>]>;
  def int_x86_avx512_cvtsi2sd64 : ClangBuiltin<"__builtin_ia32_cvtsi2sd64">,
      DefaultAttrsIntrinsic<[llvm_v2f64_ty],
                            [llvm_v2f64_ty, llvm_i64_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<2>>]>;
}

// Pack ops.
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_avx512_packsswb_512 : ClangBuiltin<"__builtin_ia32_packsswb512">,
      DefaultAttrsIntrinsic<[llvm_v64i8_ty], [llvm_v32i16_ty,llvm_v32i16_ty],
                           [IntrNoMem]>;
  def int_x86_avx512_packssdw_512 : ClangBuiltin<"__builtin_ia32_packssdw512">,
      DefaultAttrsIntrinsic<[llvm_v32i16_ty], [llvm_v16i32_ty, llvm_v16i32_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_packuswb_512 : ClangBuiltin<"__builtin_ia32_packuswb512">,
      DefaultAttrsIntrinsic<[llvm_v64i8_ty], [llvm_v32i16_ty,llvm_v32i16_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_packusdw_512 : ClangBuiltin<"__builtin_ia32_packusdw512">,
      DefaultAttrsIntrinsic<[llvm_v32i16_ty], [llvm_v16i32_ty, llvm_v16i32_ty],
                            [IntrNoMem]>;
}

// Vector convert
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
  def int_x86_avx512_sitofp_round :
      DefaultAttrsIntrinsic<[llvm_anyfloat_ty], [llvm_anyint_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;

  def int_x86_avx512_uitofp_round :
      DefaultAttrsIntrinsic<[llvm_anyfloat_ty], [llvm_anyint_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;

  def int_x86_avx512_mask_cvtpd2dq_128 :
        ClangBuiltin<"__builtin_ia32_cvtpd2dq128_mask">,
          DefaultAttrsIntrinsic<[llvm_v4i32_ty],
          [llvm_v2f64_ty, llvm_v4i32_ty,  llvm_i8_ty],
          [IntrNoMem]>;

  def int_x86_avx512_mask_cvtpd2dq_512 :
        ClangBuiltin<"__builtin_ia32_cvtpd2dq512_mask">,
          DefaultAttrsIntrinsic<[llvm_v8i32_ty],
          [llvm_v8f64_ty, llvm_v8i32_ty,  llvm_i8_ty,  llvm_i32_ty],
          [IntrNoMem, ImmArg<ArgIndex<3>>]>;

  def int_x86_avx512_mask_cvtpd2ps_512 :
        ClangBuiltin<"__builtin_ia32_cvtpd2ps512_mask">,
          DefaultAttrsIntrinsic<[llvm_v8f32_ty],
          [llvm_v8f64_ty, llvm_v8f32_ty,  llvm_i8_ty,  llvm_i32_ty],
          [IntrNoMem, ImmArg<ArgIndex<3>>]>;

  def int_x86_avx512_mask_cvtsd2ss_round :
        ClangBuiltin<"__builtin_ia32_cvtsd2ss_round_mask">,
          DefaultAttrsIntrinsic<[llvm_v4f32_ty],
          [llvm_v4f32_ty, llvm_v2f64_ty, llvm_v4f32_ty, llvm_i8_ty, llvm_i32_ty],
          [IntrNoMem, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_mask_cvtss2sd_round :
        ClangBuiltin<"__builtin_ia32_cvtss2sd_round_mask">,
          DefaultAttrsIntrinsic<[llvm_v2f64_ty],
          [llvm_v2f64_ty, llvm_v4f32_ty, llvm_v2f64_ty, llvm_i8_ty, llvm_i32_ty],
          [IntrNoMem, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_mask_cvtpd2ps :
        ClangBuiltin<"__builtin_ia32_cvtpd2ps_mask">,
          DefaultAttrsIntrinsic<[llvm_v4f32_ty],
          [llvm_v2f64_ty, llvm_v4f32_ty,  llvm_i8_ty],
          [IntrNoMem]>;

  def int_x86_avx512_mask_cvtpd2qq_128 :
        ClangBuiltin<"__builtin_ia32_cvtpd2qq128_mask">,
          DefaultAttrsIntrinsic<[llvm_v2i64_ty],
          [llvm_v2f64_ty, llvm_v2i64_ty,  llvm_i8_ty],
          [IntrNoMem]>;

  def int_x86_avx512_mask_cvtpd2qq_256 :
        ClangBuiltin<"__builtin_ia32_cvtpd2qq256_mask">,
          DefaultAttrsIntrinsic<[llvm_v4i64_ty],
          [llvm_v4f64_ty, llvm_v4i64_ty,  llvm_i8_ty],
          [IntrNoMem]>;

  def int_x86_avx512_mask_cvtpd2qq_512 :
        ClangBuiltin<"__builtin_ia32_cvtpd2qq512_mask">,
          DefaultAttrsIntrinsic<[llvm_v8i64_ty],
          [llvm_v8f64_ty, llvm_v8i64_ty,  llvm_i8_ty,  llvm_i32_ty],
          [IntrNoMem, ImmArg<ArgIndex<3>>]>;

  def int_x86_avx512_mask_cvtpd2udq_128 :
        ClangBuiltin<"__builtin_ia32_cvtpd2udq128_mask">,
          DefaultAttrsIntrinsic<[llvm_v4i32_ty],
          [llvm_v2f64_ty, llvm_v4i32_ty,  llvm_i8_ty],
          [IntrNoMem]>;

  def int_x86_avx512_mask_cvtpd2udq_256 :
        ClangBuiltin<"__builtin_ia32_cvtpd2udq256_mask">,
          DefaultAttrsIntrinsic<[llvm_v4i32_ty],
          [llvm_v4f64_ty, llvm_v4i32_ty,  llvm_i8_ty],
          [IntrNoMem]>;

  def int_x86_avx512_mask_cvtpd2udq_512 :
        ClangBuiltin<"__builtin_ia32_cvtpd2udq512_mask">,
          DefaultAttrsIntrinsic<[llvm_v8i32_ty],
          [llvm_v8f64_ty, llvm_v8i32_ty,  llvm_i8_ty,  llvm_i32_ty],
          [IntrNoMem, ImmArg<ArgIndex<3>>]>;

  def int_x86_avx512_mask_cvtpd2uqq_128 :
        ClangBuiltin<"__builtin_ia32_cvtpd2uqq128_mask">,
          DefaultAttrsIntrinsic<[llvm_v2i64_ty],
          [llvm_v2f64_ty, llvm_v2i64_ty,  llvm_i8_ty],
          [IntrNoMem]>;

  def int_x86_avx512_mask_cvtpd2uqq_256 :
        ClangBuiltin<"__builtin_ia32_cvtpd2uqq256_mask">,
          DefaultAttrsIntrinsic<[llvm_v4i64_ty],
          [llvm_v4f64_ty, llvm_v4i64_ty,  llvm_i8_ty],
          [IntrNoMem]>;

  def int_x86_avx512_mask_cvtpd2uqq_512 :
        ClangBuiltin<"__builtin_ia32_cvtpd2uqq512_mask">,
          DefaultAttrsIntrinsic<[llvm_v8i64_ty],
          [llvm_v8f64_ty, llvm_v8i64_ty,  llvm_i8_ty,  llvm_i32_ty],
          [IntrNoMem, ImmArg<ArgIndex<3>>]>;

  def int_x86_avx512_mask_cvtps2dq_128 :
        ClangBuiltin<"__builtin_ia32_cvtps2dq128_mask">,
          DefaultAttrsIntrinsic<[llvm_v4i32_ty],
          [llvm_v4f32_ty, llvm_v4i32_ty,  llvm_i8_ty],
          [IntrNoMem]>;

  def int_x86_avx512_mask_cvtps2dq_256 :
        ClangBuiltin<"__builtin_ia32_cvtps2dq256_mask">,
          DefaultAttrsIntrinsic<[llvm_v8i32_ty],
          [llvm_v8f32_ty, llvm_v8i32_ty,  llvm_i8_ty],
          [IntrNoMem]>;

  def int_x86_avx512_mask_cvtps2dq_512 :
        ClangBuiltin<"__builtin_ia32_cvtps2dq512_mask">,
          DefaultAttrsIntrinsic<[llvm_v16i32_ty],
          [llvm_v16f32_ty, llvm_v16i32_ty,  llvm_i16_ty,  llvm_i32_ty],
          [IntrNoMem, ImmArg<ArgIndex<3>>]>;

  def int_x86_avx512_mask_cvtps2pd_512 :
        ClangBuiltin<"__builtin_ia32_cvtps2pd512_mask">,
          DefaultAttrsIntrinsic<[llvm_v8f64_ty],
          [llvm_v8f32_ty, llvm_v8f64_ty,  llvm_i8_ty,  llvm_i32_ty],
          [IntrNoMem, ImmArg<ArgIndex<3>>]>;

  def int_x86_avx512_mask_cvtps2qq_128 :
        ClangBuiltin<"__builtin_ia32_cvtps2qq128_mask">,
          DefaultAttrsIntrinsic<[llvm_v2i64_ty],
          [llvm_v4f32_ty, llvm_v2i64_ty,  llvm_i8_ty],
          [IntrNoMem]>;

  def int_x86_avx512_mask_cvtps2qq_256 :
        ClangBuiltin<"__builtin_ia32_cvtps2qq256_mask">,
          DefaultAttrsIntrinsic<[llvm_v4i64_ty],
          [llvm_v4f32_ty, llvm_v4i64_ty,  llvm_i8_ty],
          [IntrNoMem]>;

  def int_x86_avx512_mask_cvtps2qq_512 :
        ClangBuiltin<"__builtin_ia32_cvtps2qq512_mask">,
          DefaultAttrsIntrinsic<[llvm_v8i64_ty],
          [llvm_v8f32_ty, llvm_v8i64_ty,  llvm_i8_ty,  llvm_i32_ty],
          [IntrNoMem, ImmArg<ArgIndex<3>>]>;

  def int_x86_avx512_mask_cvtps2udq_128 :
        ClangBuiltin<"__builtin_ia32_cvtps2udq128_mask">,
          DefaultAttrsIntrinsic<[llvm_v4i32_ty],
          [llvm_v4f32_ty, llvm_v4i32_ty,  llvm_i8_ty],
          [IntrNoMem]>;

  def int_x86_avx512_mask_cvtps2udq_256 :
        ClangBuiltin<"__builtin_ia32_cvtps2udq256_mask">,
          DefaultAttrsIntrinsic<[llvm_v8i32_ty],
          [llvm_v8f32_ty, llvm_v8i32_ty,  llvm_i8_ty],
          [IntrNoMem]>;

  def int_x86_avx512_mask_cvtps2udq_512 :
        ClangBuiltin<"__builtin_ia32_cvtps2udq512_mask">,
          DefaultAttrsIntrinsic<[llvm_v16i32_ty],
          [llvm_v16f32_ty, llvm_v16i32_ty,  llvm_i16_ty,  llvm_i32_ty],
          [IntrNoMem, ImmArg<ArgIndex<3>>]>;

  def int_x86_avx512_mask_cvtps2uqq_128 :
        ClangBuiltin<"__builtin_ia32_cvtps2uqq128_mask">,
          DefaultAttrsIntrinsic<[llvm_v2i64_ty],
          [llvm_v4f32_ty, llvm_v2i64_ty,  llvm_i8_ty],
          [IntrNoMem]>;

  def int_x86_avx512_mask_cvtps2uqq_256 :
        ClangBuiltin<"__builtin_ia32_cvtps2uqq256_mask">,
          DefaultAttrsIntrinsic<[llvm_v4i64_ty],
          [llvm_v4f32_ty, llvm_v4i64_ty,  llvm_i8_ty],
          [IntrNoMem]>;

  def int_x86_avx512_mask_cvtps2uqq_512 :
        ClangBuiltin<"__builtin_ia32_cvtps2uqq512_mask">,
          DefaultAttrsIntrinsic<[llvm_v8i64_ty],
          [llvm_v8f32_ty, llvm_v8i64_ty,  llvm_i8_ty,  llvm_i32_ty],
          [IntrNoMem, ImmArg<ArgIndex<3>>]>;

  def int_x86_avx512_mask_cvtqq2ps_128 :
        ClangBuiltin<"__builtin_ia32_cvtqq2ps128_mask">,
          DefaultAttrsIntrinsic<[llvm_v4f32_ty],
          [llvm_v2i64_ty, llvm_v4f32_ty,  llvm_i8_ty],
          [IntrNoMem]>;

  def int_x86_avx512_mask_cvttpd2dq_128 :
        ClangBuiltin<"__builtin_ia32_cvttpd2dq128_mask">,
          DefaultAttrsIntrinsic<[llvm_v4i32_ty],
          [llvm_v2f64_ty, llvm_v4i32_ty,  llvm_i8_ty],
          [IntrNoMem]>;

  def int_x86_avx512_mask_cvttpd2dq_512 :
        ClangBuiltin<"__builtin_ia32_cvttpd2dq512_mask">,
          DefaultAttrsIntrinsic<[llvm_v8i32_ty],
          [llvm_v8f64_ty, llvm_v8i32_ty,  llvm_i8_ty,  llvm_i32_ty],
          [IntrNoMem, ImmArg<ArgIndex<3>>]>;

  def int_x86_avx512_mask_cvttpd2qq_128 :
        ClangBuiltin<"__builtin_ia32_cvttpd2qq128_mask">,
          DefaultAttrsIntrinsic<[llvm_v2i64_ty],
          [llvm_v2f64_ty, llvm_v2i64_ty,  llvm_i8_ty],
          [IntrNoMem]>;

  def int_x86_avx512_mask_cvttpd2qq_256 :
        ClangBuiltin<"__builtin_ia32_cvttpd2qq256_mask">,
          DefaultAttrsIntrinsic<[llvm_v4i64_ty],
          [llvm_v4f64_ty, llvm_v4i64_ty,  llvm_i8_ty],
          [IntrNoMem]>;

  def int_x86_avx512_mask_cvttpd2qq_512 :
        ClangBuiltin<"__builtin_ia32_cvttpd2qq512_mask">,
          DefaultAttrsIntrinsic<[llvm_v8i64_ty],
          [llvm_v8f64_ty, llvm_v8i64_ty,  llvm_i8_ty,  llvm_i32_ty],
          [IntrNoMem, ImmArg<ArgIndex<3>>]>;

  def int_x86_avx512_mask_cvttpd2udq_128 :
        ClangBuiltin<"__builtin_ia32_cvttpd2udq128_mask">,
          DefaultAttrsIntrinsic<[llvm_v4i32_ty],
          [llvm_v2f64_ty, llvm_v4i32_ty,  llvm_i8_ty],
          [IntrNoMem]>;

  def int_x86_avx512_mask_cvttpd2udq_256 :
        ClangBuiltin<"__builtin_ia32_cvttpd2udq256_mask">,
          DefaultAttrsIntrinsic<[llvm_v4i32_ty],
          [llvm_v4f64_ty, llvm_v4i32_ty,  llvm_i8_ty],
          [IntrNoMem]>;

  def int_x86_avx512_mask_cvttpd2udq_512 :
        ClangBuiltin<"__builtin_ia32_cvttpd2udq512_mask">,
          DefaultAttrsIntrinsic<[llvm_v8i32_ty],
          [llvm_v8f64_ty, llvm_v8i32_ty,  llvm_i8_ty,  llvm_i32_ty],
          [IntrNoMem, ImmArg<ArgIndex<3>>]>;

  def int_x86_avx512_mask_cvttpd2uqq_128 :
        ClangBuiltin<"__builtin_ia32_cvttpd2uqq128_mask">,
          DefaultAttrsIntrinsic<[llvm_v2i64_ty],
          [llvm_v2f64_ty, llvm_v2i64_ty,  llvm_i8_ty],
          [IntrNoMem]>;

  def int_x86_avx512_mask_cvttpd2uqq_256 :
        ClangBuiltin<"__builtin_ia32_cvttpd2uqq256_mask">,
          DefaultAttrsIntrinsic<[llvm_v4i64_ty],
          [llvm_v4f64_ty, llvm_v4i64_ty,  llvm_i8_ty],
          [IntrNoMem]>;

  def int_x86_avx512_mask_cvttpd2uqq_512 :
        ClangBuiltin<"__builtin_ia32_cvttpd2uqq512_mask">,
          DefaultAttrsIntrinsic<[llvm_v8i64_ty],
          [llvm_v8f64_ty, llvm_v8i64_ty,  llvm_i8_ty,  llvm_i32_ty],
          [IntrNoMem, ImmArg<ArgIndex<3>>]>;

  def int_x86_avx512_mask_cvttps2dq_512 :
        ClangBuiltin<"__builtin_ia32_cvttps2dq512_mask">,
          DefaultAttrsIntrinsic<[llvm_v16i32_ty],
          [llvm_v16f32_ty, llvm_v16i32_ty,  llvm_i16_ty,  llvm_i32_ty],
          [IntrNoMem, ImmArg<ArgIndex<3>>]>;

  def int_x86_avx512_mask_cvttps2qq_128 :
        ClangBuiltin<"__builtin_ia32_cvttps2qq128_mask">,
          DefaultAttrsIntrinsic<[llvm_v2i64_ty],
          [llvm_v4f32_ty, llvm_v2i64_ty,  llvm_i8_ty],
          [IntrNoMem]>;

  def int_x86_avx512_mask_cvttps2qq_256 :
        ClangBuiltin<"__builtin_ia32_cvttps2qq256_mask">,
          DefaultAttrsIntrinsic<[llvm_v4i64_ty],
          [llvm_v4f32_ty, llvm_v4i64_ty,  llvm_i8_ty],
          [IntrNoMem]>;

  def int_x86_avx512_mask_cvttps2qq_512 :
        ClangBuiltin<"__builtin_ia32_cvttps2qq512_mask">,
          DefaultAttrsIntrinsic<[llvm_v8i64_ty],
          [llvm_v8f32_ty, llvm_v8i64_ty,  llvm_i8_ty,  llvm_i32_ty],
          [IntrNoMem, ImmArg<ArgIndex<3>>]>;

  def int_x86_avx512_mask_cvttps2udq_128 :
        ClangBuiltin<"__builtin_ia32_cvttps2udq128_mask">,
          DefaultAttrsIntrinsic<[llvm_v4i32_ty],
          [llvm_v4f32_ty, llvm_v4i32_ty,  llvm_i8_ty],
          [IntrNoMem]>;

  def int_x86_avx512_mask_cvttps2udq_256 :
        ClangBuiltin<"__builtin_ia32_cvttps2udq256_mask">,
          DefaultAttrsIntrinsic<[llvm_v8i32_ty],
          [llvm_v8f32_ty, llvm_v8i32_ty,  llvm_i8_ty],
          [IntrNoMem]>;

  def int_x86_avx512_mask_cvttps2udq_512 :
        ClangBuiltin<"__builtin_ia32_cvttps2udq512_mask">,
          DefaultAttrsIntrinsic<[llvm_v16i32_ty],
          [llvm_v16f32_ty, llvm_v16i32_ty,  llvm_i16_ty,  llvm_i32_ty],
          [IntrNoMem, ImmArg<ArgIndex<3>>]>;

  def int_x86_avx512_mask_cvttps2uqq_128 :
        ClangBuiltin<"__builtin_ia32_cvttps2uqq128_mask">,
          DefaultAttrsIntrinsic<[llvm_v2i64_ty],
          [llvm_v4f32_ty, llvm_v2i64_ty,  llvm_i8_ty],
          [IntrNoMem]>;

  def int_x86_avx512_mask_cvttps2uqq_256 :
        ClangBuiltin<"__builtin_ia32_cvttps2uqq256_mask">,
          DefaultAttrsIntrinsic<[llvm_v4i64_ty],
          [llvm_v4f32_ty, llvm_v4i64_ty,  llvm_i8_ty],
          [IntrNoMem]>;

  def int_x86_avx512_mask_cvttps2uqq_512 :
        ClangBuiltin<"__builtin_ia32_cvttps2uqq512_mask">,
          DefaultAttrsIntrinsic<[llvm_v8i64_ty],
          [llvm_v8f32_ty, llvm_v8i64_ty,  llvm_i8_ty,  llvm_i32_ty],
          [IntrNoMem, ImmArg<ArgIndex<3>>]>;

  def int_x86_avx512_mask_cvtuqq2ps_128 :
        ClangBuiltin<"__builtin_ia32_cvtuqq2ps128_mask">,
          DefaultAttrsIntrinsic<[llvm_v4f32_ty],
          [llvm_v2i64_ty, llvm_v4f32_ty,  llvm_i8_ty],
          [IntrNoMem]>;

  def int_x86_avx512_mask_rndscale_pd_128 : ClangBuiltin<"__builtin_ia32_rndscalepd_128_mask">,
      DefaultAttrsIntrinsic<[llvm_v2f64_ty],
                            [llvm_v2f64_ty, llvm_i32_ty, llvm_v2f64_ty,
                             llvm_i8_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx512_mask_rndscale_pd_256 : ClangBuiltin<"__builtin_ia32_rndscalepd_256_mask">,
      DefaultAttrsIntrinsic<[llvm_v4f64_ty],
                            [llvm_v4f64_ty, llvm_i32_ty, llvm_v4f64_ty,
                             llvm_i8_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx512_mask_rndscale_pd_512 : ClangBuiltin<"__builtin_ia32_rndscalepd_mask">,
      DefaultAttrsIntrinsic<[llvm_v8f64_ty],
                            [llvm_v8f64_ty, llvm_i32_ty, llvm_v8f64_ty,
                             llvm_i8_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>,
                             ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_mask_rndscale_ps_128 : ClangBuiltin<"__builtin_ia32_rndscaleps_128_mask">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty],
                            [llvm_v4f32_ty, llvm_i32_ty, llvm_v4f32_ty,
                             llvm_i8_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx512_mask_rndscale_ps_256 : ClangBuiltin<"__builtin_ia32_rndscaleps_256_mask">,
      DefaultAttrsIntrinsic<[llvm_v8f32_ty],
                            [llvm_v8f32_ty, llvm_i32_ty, llvm_v8f32_ty,
                             llvm_i8_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx512_mask_rndscale_ps_512 : ClangBuiltin<"__builtin_ia32_rndscaleps_mask">,
      DefaultAttrsIntrinsic<[llvm_v16f32_ty],
                            [llvm_v16f32_ty, llvm_i32_ty, llvm_v16f32_ty,
                             llvm_i16_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>,
                             ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_mask_reduce_pd_128 : ClangBuiltin<"__builtin_ia32_reducepd128_mask">,
      DefaultAttrsIntrinsic<[llvm_v2f64_ty],
                            [llvm_v2f64_ty, llvm_i32_ty, llvm_v2f64_ty,
                             llvm_i8_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx512_mask_reduce_pd_256 : ClangBuiltin<"__builtin_ia32_reducepd256_mask">,
      DefaultAttrsIntrinsic<[llvm_v4f64_ty],
                            [llvm_v4f64_ty, llvm_i32_ty, llvm_v4f64_ty,
                             llvm_i8_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx512_mask_reduce_pd_512 : ClangBuiltin<"__builtin_ia32_reducepd512_mask">,
      DefaultAttrsIntrinsic<[llvm_v8f64_ty],
                            [llvm_v8f64_ty, llvm_i32_ty, llvm_v8f64_ty,
                             llvm_i8_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>,
                             ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_mask_reduce_ps_128 : ClangBuiltin<"__builtin_ia32_reduceps128_mask">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty],
                            [llvm_v4f32_ty, llvm_i32_ty, llvm_v4f32_ty,
                             llvm_i8_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx512_mask_reduce_ps_256 : ClangBuiltin<"__builtin_ia32_reduceps256_mask">,
      DefaultAttrsIntrinsic<[llvm_v8f32_ty],
                            [llvm_v8f32_ty, llvm_i32_ty, llvm_v8f32_ty,
                             llvm_i8_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx512_mask_reduce_ps_512 : ClangBuiltin<"__builtin_ia32_reduceps512_mask">,
      DefaultAttrsIntrinsic<[llvm_v16f32_ty],
                            [llvm_v16f32_ty, llvm_i32_ty, llvm_v16f32_ty,
                             llvm_i16_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>,
                             ImmArg<ArgIndex<4>>]>;
def int_x86_avx512_mask_range_pd_128 : ClangBuiltin<"__builtin_ia32_rangepd128_mask">,
    DefaultAttrsIntrinsic<[llvm_v2f64_ty],
                          [llvm_v2f64_ty, llvm_v2f64_ty, llvm_i32_ty,
                           llvm_v2f64_ty,  llvm_i8_ty],
                          [IntrNoMem, ImmArg<ArgIndex<2>>]>;
def int_x86_avx512_mask_range_pd_256 : ClangBuiltin<"__builtin_ia32_rangepd256_mask">,
    DefaultAttrsIntrinsic<[llvm_v4f64_ty],
                          [llvm_v4f64_ty, llvm_v4f64_ty, llvm_i32_ty,
                           llvm_v4f64_ty,  llvm_i8_ty],
                          [IntrNoMem, ImmArg<ArgIndex<2>>]>;
def int_x86_avx512_mask_range_pd_512 : ClangBuiltin<"__builtin_ia32_rangepd512_mask">,
    DefaultAttrsIntrinsic<[llvm_v8f64_ty],
                          [llvm_v8f64_ty, llvm_v8f64_ty, llvm_i32_ty,
                           llvm_v8f64_ty, llvm_i8_ty, llvm_i32_ty],
                          [IntrNoMem, ImmArg<ArgIndex<2>>,
                           ImmArg<ArgIndex<5>>]>;
def int_x86_avx512_mask_range_ps_128 : ClangBuiltin<"__builtin_ia32_rangeps128_mask">,
    DefaultAttrsIntrinsic<[llvm_v4f32_ty],
                          [llvm_v4f32_ty, llvm_v4f32_ty, llvm_i32_ty,
                           llvm_v4f32_ty,  llvm_i8_ty],
                          [IntrNoMem, ImmArg<ArgIndex<2>>]>;
def int_x86_avx512_mask_range_ps_256 : ClangBuiltin<"__builtin_ia32_rangeps256_mask">,
    DefaultAttrsIntrinsic<[llvm_v8f32_ty],
                          [llvm_v8f32_ty, llvm_v8f32_ty, llvm_i32_ty,
                           llvm_v8f32_ty,  llvm_i8_ty],
                          [IntrNoMem, ImmArg<ArgIndex<2>>]>;
def int_x86_avx512_mask_range_ps_512 : ClangBuiltin<"__builtin_ia32_rangeps512_mask">,
    DefaultAttrsIntrinsic<[llvm_v16f32_ty],
                          [llvm_v16f32_ty, llvm_v16f32_ty, llvm_i32_ty,
                           llvm_v16f32_ty, llvm_i16_ty, llvm_i32_ty],
                          [IntrNoMem, ImmArg<ArgIndex<2>>,
                           ImmArg<ArgIndex<5>>]>;
}

// Vector broadcast from mask
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".
   def int_x86_avx512_broadcastmw_512 :
       ClangBuiltin<"__builtin_ia32_broadcastmw512">,
       DefaultAttrsIntrinsic<[llvm_v16i32_ty], [llvm_i16_ty], [IntrNoMem]>;
   def int_x86_avx512_broadcastmw_256 :
       ClangBuiltin<"__builtin_ia32_broadcastmw256">,
       DefaultAttrsIntrinsic<[llvm_v8i32_ty], [llvm_i16_ty], [IntrNoMem]>;
   def int_x86_avx512_broadcastmw_128 :
       ClangBuiltin<"__builtin_ia32_broadcastmw128">,
       DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_i16_ty], [IntrNoMem]>;
   def int_x86_avx512_broadcastmb_512 :
       ClangBuiltin<"__builtin_ia32_broadcastmb512">,
       DefaultAttrsIntrinsic<[llvm_v8i64_ty], [llvm_i8_ty], [IntrNoMem]>;
   def int_x86_avx512_broadcastmb_256 :
       ClangBuiltin<"__builtin_ia32_broadcastmb256">,
       DefaultAttrsIntrinsic<[llvm_v4i64_ty], [llvm_i8_ty], [IntrNoMem]>;
   def int_x86_avx512_broadcastmb_128 :
       ClangBuiltin<"__builtin_ia32_broadcastmb128">,
       DefaultAttrsIntrinsic<[llvm_v2i64_ty], [llvm_i8_ty], [IntrNoMem]>;
}

// Arithmetic ops
let TargetPrefix = "x86" in {  // All intrinsics start with "llvm.x86.".

  def int_x86_avx512_add_ps_512 : ClangBuiltin<"__builtin_ia32_addps512">,
      DefaultAttrsIntrinsic<[llvm_v16f32_ty], [llvm_v16f32_ty, llvm_v16f32_ty,
                             llvm_i32_ty], [IntrNoMem, ImmArg<ArgIndex<2>>]>;
  def int_x86_avx512_add_pd_512 : ClangBuiltin<"__builtin_ia32_addpd512">,
      DefaultAttrsIntrinsic<[llvm_v8f64_ty], [llvm_v8f64_ty, llvm_v8f64_ty,
                             llvm_i32_ty], [IntrNoMem, ImmArg<ArgIndex<2>>]>;
  def int_x86_avx512_sub_ps_512 : ClangBuiltin<"__builtin_ia32_subps512">,
      DefaultAttrsIntrinsic<[llvm_v16f32_ty], [llvm_v16f32_ty, llvm_v16f32_ty,
                             llvm_i32_ty], [IntrNoMem, ImmArg<ArgIndex<2>>]>;
  def int_x86_avx512_sub_pd_512 : ClangBuiltin<"__builtin_ia32_subpd512">,
      DefaultAttrsIntrinsic<[llvm_v8f64_ty], [llvm_v8f64_ty, llvm_v8f64_ty,
                             llvm_i32_ty], [IntrNoMem, ImmArg<ArgIndex<2>>]>;
  def int_x86_avx512_mul_ps_512 : ClangBuiltin<"__builtin_ia32_mulps512">,
      DefaultAttrsIntrinsic<[llvm_v16f32_ty], [llvm_v16f32_ty, llvm_v16f32_ty,
                             llvm_i32_ty], [IntrNoMem, ImmArg<ArgIndex<2>>]>;
  def int_x86_avx512_mul_pd_512 : ClangBuiltin<"__builtin_ia32_mulpd512">,
      DefaultAttrsIntrinsic<[llvm_v8f64_ty], [llvm_v8f64_ty, llvm_v8f64_ty,
                             llvm_i32_ty], [IntrNoMem, ImmArg<ArgIndex<2>>]>;
  def int_x86_avx512_div_ps_512 : ClangBuiltin<"__builtin_ia32_divps512">,
      DefaultAttrsIntrinsic<[llvm_v16f32_ty], [llvm_v16f32_ty, llvm_v16f32_ty,
                             llvm_i32_ty], [IntrNoMem, ImmArg<ArgIndex<2>>]>;
  def int_x86_avx512_div_pd_512 : ClangBuiltin<"__builtin_ia32_divpd512">,
      DefaultAttrsIntrinsic<[llvm_v8f64_ty], [llvm_v8f64_ty, llvm_v8f64_ty,
                             llvm_i32_ty], [IntrNoMem, ImmArg<ArgIndex<2>>]>;

  def int_x86_avx512_max_ps_512 : ClangBuiltin<"__builtin_ia32_maxps512">,
      DefaultAttrsIntrinsic<[llvm_v16f32_ty], [llvm_v16f32_ty, llvm_v16f32_ty,
                             llvm_i32_ty], [IntrNoMem, ImmArg<ArgIndex<2>>]>;
  def int_x86_avx512_max_pd_512 : ClangBuiltin<"__builtin_ia32_maxpd512">,
      DefaultAttrsIntrinsic<[llvm_v8f64_ty], [llvm_v8f64_ty, llvm_v8f64_ty,
                             llvm_i32_ty], [IntrNoMem, ImmArg<ArgIndex<2>>]>;
  def int_x86_avx512_min_ps_512 : ClangBuiltin<"__builtin_ia32_minps512">,
      DefaultAttrsIntrinsic<[llvm_v16f32_ty], [llvm_v16f32_ty, llvm_v16f32_ty,
                             llvm_i32_ty], [IntrNoMem, ImmArg<ArgIndex<2>>]>;
  def int_x86_avx512_min_pd_512 : ClangBuiltin<"__builtin_ia32_minpd512">,
      DefaultAttrsIntrinsic<[llvm_v8f64_ty], [llvm_v8f64_ty, llvm_v8f64_ty,
                             llvm_i32_ty], [IntrNoMem, ImmArg<ArgIndex<2>>]>;

  def int_x86_avx512_mask_add_ss_round : ClangBuiltin<"__builtin_ia32_addss_round_mask">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty],
                            [llvm_v4f32_ty, llvm_v4f32_ty, llvm_v4f32_ty,
                             llvm_i8_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_mask_div_ss_round : ClangBuiltin<"__builtin_ia32_divss_round_mask">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty],
                            [llvm_v4f32_ty, llvm_v4f32_ty, llvm_v4f32_ty,
                             llvm_i8_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_mask_mul_ss_round : ClangBuiltin<"__builtin_ia32_mulss_round_mask">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty],
                            [llvm_v4f32_ty, llvm_v4f32_ty, llvm_v4f32_ty,
                             llvm_i8_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_mask_sub_ss_round : ClangBuiltin<"__builtin_ia32_subss_round_mask">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty],
                            [llvm_v4f32_ty, llvm_v4f32_ty, llvm_v4f32_ty,
                             llvm_i8_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_mask_max_ss_round : ClangBuiltin<"__builtin_ia32_maxss_round_mask">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty],
                            [llvm_v4f32_ty, llvm_v4f32_ty, llvm_v4f32_ty,
                             llvm_i8_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_mask_min_ss_round : ClangBuiltin<"__builtin_ia32_minss_round_mask">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty],
                            [llvm_v4f32_ty, llvm_v4f32_ty, llvm_v4f32_ty,
                             llvm_i8_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_mask_add_sd_round : ClangBuiltin<"__builtin_ia32_addsd_round_mask">,
      DefaultAttrsIntrinsic<[llvm_v2f64_ty],
                            [llvm_v2f64_ty, llvm_v2f64_ty, llvm_v2f64_ty,
                             llvm_i8_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_mask_div_sd_round : ClangBuiltin<"__builtin_ia32_divsd_round_mask">,
      DefaultAttrsIntrinsic<[llvm_v2f64_ty],
                            [llvm_v2f64_ty, llvm_v2f64_ty, llvm_v2f64_ty,
                             llvm_i8_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_mask_mul_sd_round : ClangBuiltin<"__builtin_ia32_mulsd_round_mask">,
      DefaultAttrsIntrinsic<[llvm_v2f64_ty],
                            [llvm_v2f64_ty, llvm_v2f64_ty, llvm_v2f64_ty,
                             llvm_i8_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_mask_sub_sd_round : ClangBuiltin<"__builtin_ia32_subsd_round_mask">,
      DefaultAttrsIntrinsic<[llvm_v2f64_ty],
                            [llvm_v2f64_ty, llvm_v2f64_ty, llvm_v2f64_ty,
                             llvm_i8_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_mask_max_sd_round : ClangBuiltin<"__builtin_ia32_maxsd_round_mask">,
      DefaultAttrsIntrinsic<[llvm_v2f64_ty],
                            [llvm_v2f64_ty, llvm_v2f64_ty, llvm_v2f64_ty,
                             llvm_i8_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_mask_min_sd_round : ClangBuiltin<"__builtin_ia32_minsd_round_mask">,
      DefaultAttrsIntrinsic<[llvm_v2f64_ty],
                            [llvm_v2f64_ty, llvm_v2f64_ty, llvm_v2f64_ty,
                             llvm_i8_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_mask_rndscale_ss : ClangBuiltin<"__builtin_ia32_rndscaless_round_mask">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty],
                            [llvm_v4f32_ty, llvm_v4f32_ty, llvm_v4f32_ty,
                             llvm_i8_ty, llvm_i32_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<4>>,
                             ImmArg<ArgIndex<5>>]>;
  def int_x86_avx512_mask_rndscale_sd : ClangBuiltin<"__builtin_ia32_rndscalesd_round_mask">,
      DefaultAttrsIntrinsic<[llvm_v2f64_ty],
                            [llvm_v2f64_ty, llvm_v2f64_ty, llvm_v2f64_ty,
                             llvm_i8_ty, llvm_i32_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<4>>,
                             ImmArg<ArgIndex<5>>]>;
  def int_x86_avx512_mask_range_ss : ClangBuiltin<"__builtin_ia32_rangess128_round_mask">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty],
                            [llvm_v4f32_ty, llvm_v4f32_ty, llvm_v4f32_ty,
                             llvm_i8_ty, llvm_i32_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<4>>,
                             ImmArg<ArgIndex<5>>]>;
  def int_x86_avx512_mask_range_sd : ClangBuiltin<"__builtin_ia32_rangesd128_round_mask">,
      DefaultAttrsIntrinsic<[llvm_v2f64_ty],
                            [llvm_v2f64_ty, llvm_v2f64_ty, llvm_v2f64_ty,
                             llvm_i8_ty, llvm_i32_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<4>>,
                             ImmArg<ArgIndex<5>>]>;
  def int_x86_avx512_mask_reduce_ss : ClangBuiltin<"__builtin_ia32_reducess_mask">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty],
                            [llvm_v4f32_ty, llvm_v4f32_ty, llvm_v4f32_ty,
                             llvm_i8_ty, llvm_i32_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<4>>,
                             ImmArg<ArgIndex<5>>]>;
  def int_x86_avx512_mask_reduce_sd : ClangBuiltin<"__builtin_ia32_reducesd_mask">,
      DefaultAttrsIntrinsic<[llvm_v2f64_ty],
                            [llvm_v2f64_ty, llvm_v2f64_ty, llvm_v2f64_ty,
                             llvm_i8_ty, llvm_i32_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<4>>,
                             ImmArg<ArgIndex<5>>]>;
  def int_x86_avx512_mask_scalef_sd : ClangBuiltin<"__builtin_ia32_scalefsd_round_mask">,
      DefaultAttrsIntrinsic<[llvm_v2f64_ty],
                            [llvm_v2f64_ty, llvm_v2f64_ty, llvm_v2f64_ty,
                             llvm_i8_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_mask_scalef_ss : ClangBuiltin<"__builtin_ia32_scalefss_round_mask">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty],
                            [llvm_v4f32_ty, llvm_v4f32_ty, llvm_v4f32_ty,
                             llvm_i8_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_mask_scalef_pd_128 : ClangBuiltin<"__builtin_ia32_scalefpd128_mask">,
      DefaultAttrsIntrinsic<[llvm_v2f64_ty], [llvm_v2f64_ty, llvm_v2f64_ty,
                             llvm_v2f64_ty, llvm_i8_ty], [IntrNoMem]>;
  def int_x86_avx512_mask_scalef_pd_256 : ClangBuiltin<"__builtin_ia32_scalefpd256_mask">,
      DefaultAttrsIntrinsic<[llvm_v4f64_ty],
                            [llvm_v4f64_ty, llvm_v4f64_ty, llvm_v4f64_ty,
                             llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_scalef_pd_512 : ClangBuiltin<"__builtin_ia32_scalefpd512_mask">,
      DefaultAttrsIntrinsic<[llvm_v8f64_ty],
                            [llvm_v8f64_ty, llvm_v8f64_ty, llvm_v8f64_ty,
                             llvm_i8_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_mask_scalef_ps_128 : ClangBuiltin<"__builtin_ia32_scalefps128_mask">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty], [llvm_v4f32_ty, llvm_v4f32_ty,
                             llvm_v4f32_ty, llvm_i8_ty], [IntrNoMem]>;
  def int_x86_avx512_mask_scalef_ps_256 : ClangBuiltin<"__builtin_ia32_scalefps256_mask">,
      DefaultAttrsIntrinsic<[llvm_v8f32_ty], [llvm_v8f32_ty, llvm_v8f32_ty,
                             llvm_v8f32_ty, llvm_i8_ty], [IntrNoMem]>;
  def int_x86_avx512_mask_scalef_ps_512 : ClangBuiltin<"__builtin_ia32_scalefps512_mask">,
      DefaultAttrsIntrinsic<[llvm_v16f32_ty],
                            [llvm_v16f32_ty, llvm_v16f32_ty, llvm_v16f32_ty,
                             llvm_i16_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_mask_sqrt_ss :
      DefaultAttrsIntrinsic<[llvm_v4f32_ty],
                            [llvm_v4f32_ty, llvm_v4f32_ty, llvm_v4f32_ty,
                             llvm_i8_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_mask_sqrt_sd :
      DefaultAttrsIntrinsic<[llvm_v2f64_ty],
                            [llvm_v2f64_ty, llvm_v2f64_ty, llvm_v2f64_ty,
                             llvm_i8_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_sqrt_pd_512 :
      DefaultAttrsIntrinsic<[llvm_v8f64_ty], [llvm_v8f64_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx512_sqrt_ps_512 :
      DefaultAttrsIntrinsic<[llvm_v16f32_ty], [llvm_v16f32_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx512_mask_fixupimm_pd_128 :
         ClangBuiltin<"__builtin_ia32_fixupimmpd128_mask">,
          DefaultAttrsIntrinsic<[llvm_v2f64_ty],
          [llvm_v2f64_ty, llvm_v2f64_ty, llvm_v2i64_ty, llvm_i32_ty, llvm_i8_ty],
          [IntrNoMem, ImmArg<ArgIndex<3>>]>;
  def int_x86_avx512_maskz_fixupimm_pd_128 :
         ClangBuiltin<"__builtin_ia32_fixupimmpd128_maskz">,
          DefaultAttrsIntrinsic<[llvm_v2f64_ty],
          [llvm_v2f64_ty, llvm_v2f64_ty, llvm_v2i64_ty, llvm_i32_ty, llvm_i8_ty],
          [IntrNoMem, ImmArg<ArgIndex<3>>]>;
  def int_x86_avx512_mask_fixupimm_pd_256 :
         ClangBuiltin<"__builtin_ia32_fixupimmpd256_mask">,
          DefaultAttrsIntrinsic<[llvm_v4f64_ty],
          [llvm_v4f64_ty, llvm_v4f64_ty, llvm_v4i64_ty, llvm_i32_ty, llvm_i8_ty],
          [IntrNoMem, ImmArg<ArgIndex<3>>]>;
  def int_x86_avx512_maskz_fixupimm_pd_256 :
         ClangBuiltin<"__builtin_ia32_fixupimmpd256_maskz">,
          DefaultAttrsIntrinsic<[llvm_v4f64_ty],
          [llvm_v4f64_ty, llvm_v4f64_ty, llvm_v4i64_ty, llvm_i32_ty, llvm_i8_ty],
          [IntrNoMem, ImmArg<ArgIndex<3>>]>;
  def int_x86_avx512_mask_fixupimm_pd_512 :
         ClangBuiltin<"__builtin_ia32_fixupimmpd512_mask">,
          DefaultAttrsIntrinsic<[llvm_v8f64_ty],
          [llvm_v8f64_ty, llvm_v8f64_ty, llvm_v8i64_ty, llvm_i32_ty, llvm_i8_ty,
          llvm_i32_ty], [IntrNoMem, ImmArg<ArgIndex<3>>, ImmArg<ArgIndex<5>>]>;
  def int_x86_avx512_maskz_fixupimm_pd_512 :
         ClangBuiltin<"__builtin_ia32_fixupimmpd512_maskz">,
          DefaultAttrsIntrinsic<[llvm_v8f64_ty],
          [llvm_v8f64_ty, llvm_v8f64_ty, llvm_v8i64_ty, llvm_i32_ty, llvm_i8_ty,
          llvm_i32_ty], [IntrNoMem, ImmArg<ArgIndex<3>>, ImmArg<ArgIndex<5>>]>;
  def int_x86_avx512_mask_fixupimm_ps_128 :
         ClangBuiltin<"__builtin_ia32_fixupimmps128_mask">,
          DefaultAttrsIntrinsic<[llvm_v4f32_ty],
          [llvm_v4f32_ty, llvm_v4f32_ty, llvm_v4i32_ty, llvm_i32_ty, llvm_i8_ty],
          [IntrNoMem, ImmArg<ArgIndex<3>>]>;
  def int_x86_avx512_maskz_fixupimm_ps_128 :
         ClangBuiltin<"__builtin_ia32_fixupimmps128_maskz">,
          DefaultAttrsIntrinsic<[llvm_v4f32_ty],
          [llvm_v4f32_ty, llvm_v4f32_ty, llvm_v4i32_ty, llvm_i32_ty, llvm_i8_ty],
          [IntrNoMem, ImmArg<ArgIndex<3>>]>;
  def int_x86_avx512_mask_fixupimm_ps_256 :
         ClangBuiltin<"__builtin_ia32_fixupimmps256_mask">,
          DefaultAttrsIntrinsic<[llvm_v8f32_ty],
          [llvm_v8f32_ty, llvm_v8f32_ty, llvm_v8i32_ty, llvm_i32_ty, llvm_i8_ty],
          [IntrNoMem, ImmArg<ArgIndex<3>>]>;
  def int_x86_avx512_maskz_fixupimm_ps_256 :
         ClangBuiltin<"__builtin_ia32_fixupimmps256_maskz">,
          DefaultAttrsIntrinsic<[llvm_v8f32_ty],
          [llvm_v8f32_ty, llvm_v8f32_ty, llvm_v8i32_ty, llvm_i32_ty, llvm_i8_ty],
          [IntrNoMem, ImmArg<ArgIndex<3>>]>;
  def int_x86_avx512_mask_fixupimm_ps_512 :
         ClangBuiltin<"__builtin_ia32_fixupimmps512_mask">,
          DefaultAttrsIntrinsic<[llvm_v16f32_ty],
          [llvm_v16f32_ty, llvm_v16f32_ty, llvm_v16i32_ty, llvm_i32_ty,
          llvm_i16_ty, llvm_i32_ty], [IntrNoMem, ImmArg<ArgIndex<3>>, ImmArg<ArgIndex<5>>]>;
  def int_x86_avx512_maskz_fixupimm_ps_512 :
         ClangBuiltin<"__builtin_ia32_fixupimmps512_maskz">,
          DefaultAttrsIntrinsic<[llvm_v16f32_ty],
          [llvm_v16f32_ty, llvm_v16f32_ty, llvm_v16i32_ty, llvm_i32_ty,
          llvm_i16_ty, llvm_i32_ty], [IntrNoMem, ImmArg<ArgIndex<3>>, ImmArg<ArgIndex<5>>]>;
  def int_x86_avx512_mask_fixupimm_sd :
         ClangBuiltin<"__builtin_ia32_fixupimmsd_mask">,
          DefaultAttrsIntrinsic<[llvm_v2f64_ty],
          [llvm_v2f64_ty, llvm_v2f64_ty, llvm_v2i64_ty, llvm_i32_ty, llvm_i8_ty,
          llvm_i32_ty], [IntrNoMem, ImmArg<ArgIndex<3>>, ImmArg<ArgIndex<5>>]>;
  def int_x86_avx512_maskz_fixupimm_sd :
         ClangBuiltin<"__builtin_ia32_fixupimmsd_maskz">,
          DefaultAttrsIntrinsic<[llvm_v2f64_ty],
          [llvm_v2f64_ty, llvm_v2f64_ty, llvm_v2i64_ty, llvm_i32_ty, llvm_i8_ty,
          llvm_i32_ty], [IntrNoMem, ImmArg<ArgIndex<3>>, ImmArg<ArgIndex<5>>]>;
  def int_x86_avx512_mask_fixupimm_ss :
         ClangBuiltin<"__builtin_ia32_fixupimmss_mask">,
          DefaultAttrsIntrinsic<[llvm_v4f32_ty],
          [llvm_v4f32_ty, llvm_v4f32_ty, llvm_v4i32_ty, llvm_i32_ty, llvm_i8_ty,
          llvm_i32_ty], [IntrNoMem, ImmArg<ArgIndex<3>>, ImmArg<ArgIndex<5>>]>;
  def int_x86_avx512_maskz_fixupimm_ss :
         ClangBuiltin<"__builtin_ia32_fixupimmss_maskz">,
          DefaultAttrsIntrinsic<[llvm_v4f32_ty],
          [llvm_v4f32_ty, llvm_v4f32_ty, llvm_v4i32_ty, llvm_i32_ty, llvm_i8_ty,
          llvm_i32_ty], [IntrNoMem, ImmArg<ArgIndex<3>>, ImmArg<ArgIndex<5>>]>;
  def int_x86_avx512_mask_getexp_pd_128 : ClangBuiltin<"__builtin_ia32_getexppd128_mask">,
      DefaultAttrsIntrinsic<[llvm_v2f64_ty],
                            [llvm_v2f64_ty, llvm_v2f64_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_getexp_pd_256 : ClangBuiltin<"__builtin_ia32_getexppd256_mask">,
      DefaultAttrsIntrinsic<[llvm_v4f64_ty],
                            [llvm_v4f64_ty, llvm_v4f64_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_getexp_pd_512 : ClangBuiltin<"__builtin_ia32_getexppd512_mask">,
      DefaultAttrsIntrinsic<[llvm_v8f64_ty],
                            [llvm_v8f64_ty, llvm_v8f64_ty, llvm_i8_ty,
                             llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<3>>]>;
  def int_x86_avx512_mask_getexp_ps_128 : ClangBuiltin<"__builtin_ia32_getexpps128_mask">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty],
                            [llvm_v4f32_ty, llvm_v4f32_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_getexp_ps_256 : ClangBuiltin<"__builtin_ia32_getexpps256_mask">,
      DefaultAttrsIntrinsic<[llvm_v8f32_ty],
                            [llvm_v8f32_ty, llvm_v8f32_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_getexp_ps_512 : ClangBuiltin<"__builtin_ia32_getexpps512_mask">,
      DefaultAttrsIntrinsic<[llvm_v16f32_ty],
                            [llvm_v16f32_ty, llvm_v16f32_ty, llvm_i16_ty,
                             llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<3>>]>;

  def int_x86_avx512_mask_getexp_ss : ClangBuiltin<"__builtin_ia32_getexpss128_round_mask">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty],
                            [llvm_v4f32_ty, llvm_v4f32_ty, llvm_v4f32_ty,
                             llvm_i8_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_mask_getexp_sd : ClangBuiltin<"__builtin_ia32_getexpsd128_round_mask">,
      DefaultAttrsIntrinsic<[llvm_v2f64_ty],
                            [llvm_v2f64_ty, llvm_v2f64_ty, llvm_v2f64_ty,
                             llvm_i8_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_mask_getmant_pd_128 :
         ClangBuiltin<"__builtin_ia32_getmantpd128_mask">,
          DefaultAttrsIntrinsic<[llvm_v2f64_ty],
          [llvm_v2f64_ty,llvm_i32_ty, llvm_v2f64_ty,  llvm_i8_ty],
          [IntrNoMem, ImmArg<ArgIndex<1>>]>;

  def int_x86_avx512_mask_getmant_pd_256 :
         ClangBuiltin<"__builtin_ia32_getmantpd256_mask">,
          DefaultAttrsIntrinsic<[llvm_v4f64_ty],
          [llvm_v4f64_ty,llvm_i32_ty, llvm_v4f64_ty,  llvm_i8_ty],
          [IntrNoMem, ImmArg<ArgIndex<1>>]>;

  def int_x86_avx512_mask_getmant_pd_512 :
         ClangBuiltin<"__builtin_ia32_getmantpd512_mask">,
          DefaultAttrsIntrinsic<[llvm_v8f64_ty],
          [llvm_v8f64_ty,llvm_i32_ty, llvm_v8f64_ty,  llvm_i8_ty,llvm_i32_ty ],
          [IntrNoMem, ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_mask_getmant_ps_128 :
         ClangBuiltin<"__builtin_ia32_getmantps128_mask">,
          DefaultAttrsIntrinsic<[llvm_v4f32_ty],
          [llvm_v4f32_ty, llvm_i32_ty, llvm_v4f32_ty,  llvm_i8_ty],
          [IntrNoMem, ImmArg<ArgIndex<1>>]>;

  def int_x86_avx512_mask_getmant_ps_256 :
         ClangBuiltin<"__builtin_ia32_getmantps256_mask">,
          DefaultAttrsIntrinsic<[llvm_v8f32_ty],
          [llvm_v8f32_ty, llvm_i32_ty, llvm_v8f32_ty,  llvm_i8_ty],
          [IntrNoMem, ImmArg<ArgIndex<1>>]>;

  def int_x86_avx512_mask_getmant_ps_512 :
         ClangBuiltin<"__builtin_ia32_getmantps512_mask">,
          DefaultAttrsIntrinsic<[llvm_v16f32_ty],
          [llvm_v16f32_ty,llvm_i32_ty, llvm_v16f32_ty,llvm_i16_ty,llvm_i32_ty],
          [IntrNoMem, ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_mask_getmant_ss :
         ClangBuiltin<"__builtin_ia32_getmantss_round_mask">,
          DefaultAttrsIntrinsic<[llvm_v4f32_ty],
          [llvm_v4f32_ty, llvm_v4f32_ty, llvm_i32_ty, llvm_v4f32_ty,
           llvm_i8_ty, llvm_i32_ty], [IntrNoMem, ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<5>>]>;

  def int_x86_avx512_mask_getmant_sd :
         ClangBuiltin<"__builtin_ia32_getmantsd_round_mask">,
          DefaultAttrsIntrinsic<[llvm_v2f64_ty],
          [llvm_v2f64_ty, llvm_v2f64_ty, llvm_i32_ty, llvm_v2f64_ty,
           llvm_i8_ty, llvm_i32_ty], [IntrNoMem, ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<5>>]>;

  def int_x86_avx512_rsqrt14_ss : ClangBuiltin<"__builtin_ia32_rsqrt14ss_mask">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty],
                            [llvm_v4f32_ty, llvm_v4f32_ty, llvm_v4f32_ty,
                             llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_rsqrt14_sd : ClangBuiltin<"__builtin_ia32_rsqrt14sd_mask">,
      DefaultAttrsIntrinsic<[llvm_v2f64_ty],
                            [llvm_v2f64_ty, llvm_v2f64_ty, llvm_v2f64_ty,
                             llvm_i8_ty],
                            [IntrNoMem]>;

  def int_x86_avx512_rsqrt14_pd_128 : ClangBuiltin<"__builtin_ia32_rsqrt14pd128_mask">,
      DefaultAttrsIntrinsic<[llvm_v2f64_ty],
                            [llvm_v2f64_ty, llvm_v2f64_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_rsqrt14_pd_256 : ClangBuiltin<"__builtin_ia32_rsqrt14pd256_mask">,
      DefaultAttrsIntrinsic<[llvm_v4f64_ty],
                            [llvm_v4f64_ty, llvm_v4f64_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_rsqrt14_pd_512 : ClangBuiltin<"__builtin_ia32_rsqrt14pd512_mask">,
      DefaultAttrsIntrinsic<[llvm_v8f64_ty],
                            [llvm_v8f64_ty, llvm_v8f64_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_rsqrt14_ps_128 : ClangBuiltin<"__builtin_ia32_rsqrt14ps128_mask">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty],
                            [llvm_v4f32_ty, llvm_v4f32_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_rsqrt14_ps_256 : ClangBuiltin<"__builtin_ia32_rsqrt14ps256_mask">,
      DefaultAttrsIntrinsic<[llvm_v8f32_ty],
                            [llvm_v8f32_ty, llvm_v8f32_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_rsqrt14_ps_512 : ClangBuiltin<"__builtin_ia32_rsqrt14ps512_mask">,
      DefaultAttrsIntrinsic<[llvm_v16f32_ty],
                            [llvm_v16f32_ty, llvm_v16f32_ty, llvm_i16_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_rcp14_ss : ClangBuiltin<"__builtin_ia32_rcp14ss_mask">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty],
                            [llvm_v4f32_ty, llvm_v4f32_ty, llvm_v4f32_ty,
                             llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_rcp14_sd : ClangBuiltin<"__builtin_ia32_rcp14sd_mask">,
      DefaultAttrsIntrinsic<[llvm_v2f64_ty],
                            [llvm_v2f64_ty, llvm_v2f64_ty, llvm_v2f64_ty,
                             llvm_i8_ty],
                            [IntrNoMem]>;

  def int_x86_avx512_rcp14_pd_128 : ClangBuiltin<"__builtin_ia32_rcp14pd128_mask">,
      DefaultAttrsIntrinsic<[llvm_v2f64_ty],
                            [llvm_v2f64_ty, llvm_v2f64_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_rcp14_pd_256 : ClangBuiltin<"__builtin_ia32_rcp14pd256_mask">,
      DefaultAttrsIntrinsic<[llvm_v4f64_ty],
                            [llvm_v4f64_ty, llvm_v4f64_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_rcp14_pd_512 : ClangBuiltin<"__builtin_ia32_rcp14pd512_mask">,
      DefaultAttrsIntrinsic<[llvm_v8f64_ty],
                            [llvm_v8f64_ty, llvm_v8f64_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_rcp14_ps_128 : ClangBuiltin<"__builtin_ia32_rcp14ps128_mask">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty],
                            [llvm_v4f32_ty, llvm_v4f32_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_rcp14_ps_256 : ClangBuiltin<"__builtin_ia32_rcp14ps256_mask">,
      DefaultAttrsIntrinsic<[llvm_v8f32_ty],
                            [llvm_v8f32_ty, llvm_v8f32_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_rcp14_ps_512 : ClangBuiltin<"__builtin_ia32_rcp14ps512_mask">,
      DefaultAttrsIntrinsic<[llvm_v16f32_ty],
                            [llvm_v16f32_ty, llvm_v16f32_ty, llvm_i16_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_psad_bw_512 : ClangBuiltin<"__builtin_ia32_psadbw512">,
      DefaultAttrsIntrinsic<[llvm_v8i64_ty], [llvm_v64i8_ty, llvm_v64i8_ty],
                            [IntrNoMem, Commutative]>;
}
// Integer arithmetic ops
let TargetPrefix = "x86" in {
  def int_x86_avx512_pmulhu_w_512 : ClangBuiltin<"__builtin_ia32_pmulhuw512">,
      DefaultAttrsIntrinsic<[llvm_v32i16_ty], [llvm_v32i16_ty, llvm_v32i16_ty],
                            [IntrNoMem, Commutative]>;
  def int_x86_avx512_pmulh_w_512 : ClangBuiltin<"__builtin_ia32_pmulhw512">,
      DefaultAttrsIntrinsic<[llvm_v32i16_ty], [llvm_v32i16_ty, llvm_v32i16_ty],
                            [IntrNoMem, Commutative]>;
  def int_x86_avx512_pavg_b_512 : ClangBuiltin<"__builtin_ia32_pavgb512">,
      DefaultAttrsIntrinsic<[llvm_v64i8_ty], [llvm_v64i8_ty, llvm_v64i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_pavg_w_512 : ClangBuiltin<"__builtin_ia32_pavgw512">,
      DefaultAttrsIntrinsic<[llvm_v32i16_ty], [llvm_v32i16_ty, llvm_v32i16_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_pmaddw_d_512 : ClangBuiltin<"__builtin_ia32_pmaddwd512">,
      DefaultAttrsIntrinsic<[llvm_v16i32_ty], [llvm_v32i16_ty, llvm_v32i16_ty],
                            [IntrNoMem, Commutative]>;
  def int_x86_avx512_pmaddubs_w_512 : ClangBuiltin<"__builtin_ia32_pmaddubsw512">,
      DefaultAttrsIntrinsic<[llvm_v32i16_ty], [llvm_v64i8_ty, llvm_v64i8_ty],
                            [IntrNoMem]>;

  def int_x86_avx512_dbpsadbw_128 :
      ClangBuiltin<"__builtin_ia32_dbpsadbw128">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty],
                            [llvm_v16i8_ty, llvm_v16i8_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<2>>]>;

  def int_x86_avx512_dbpsadbw_256 :
      ClangBuiltin<"__builtin_ia32_dbpsadbw256">,
      DefaultAttrsIntrinsic<[llvm_v16i16_ty],
                            [llvm_v32i8_ty, llvm_v32i8_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<2>>]>;

  def int_x86_avx512_dbpsadbw_512 :
      ClangBuiltin<"__builtin_ia32_dbpsadbw512">,
      DefaultAttrsIntrinsic<[llvm_v32i16_ty],
                            [llvm_v64i8_ty, llvm_v64i8_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<2>>]>;
}

// Gather and Scatter ops
let TargetPrefix = "x86" in {
  // NOTE: These are deprecated in favor of the versions that take a vXi1 mask.
  // NOTE: These can't be ArgMemOnly because you can put the address completely
  // in the index register.
  def int_x86_avx512_gather_dpd_512  :
      DefaultAttrsIntrinsic<[llvm_v8f64_ty], [llvm_v8f64_ty, llvm_ptr_ty,
                             llvm_v8i32_ty, llvm_i8_ty, llvm_i32_ty],
                            [IntrReadMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_gather_dps_512  :
      DefaultAttrsIntrinsic<[llvm_v16f32_ty], [llvm_v16f32_ty, llvm_ptr_ty,
                             llvm_v16i32_ty, llvm_i16_ty, llvm_i32_ty],
                            [IntrReadMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_gather_qpd_512  :
      DefaultAttrsIntrinsic<[llvm_v8f64_ty], [llvm_v8f64_ty, llvm_ptr_ty,
                             llvm_v8i64_ty, llvm_i8_ty, llvm_i32_ty],
                            [IntrReadMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_gather_qps_512  :
      DefaultAttrsIntrinsic<[llvm_v8f32_ty], [llvm_v8f32_ty, llvm_ptr_ty,
                             llvm_v8i64_ty, llvm_i8_ty, llvm_i32_ty],
                            [IntrReadMem, ImmArg<ArgIndex<4>>]>;


  def int_x86_avx512_gather_dpq_512  :
      DefaultAttrsIntrinsic<[llvm_v8i64_ty], [llvm_v8i64_ty, llvm_ptr_ty,
                             llvm_v8i32_ty, llvm_i8_ty, llvm_i32_ty],
                            [IntrReadMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_gather_dpi_512  :
      DefaultAttrsIntrinsic<[llvm_v16i32_ty], [llvm_v16i32_ty, llvm_ptr_ty,
                             llvm_v16i32_ty, llvm_i16_ty, llvm_i32_ty],
                            [IntrReadMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_gather_qpq_512  :
      DefaultAttrsIntrinsic<[llvm_v8i64_ty], [llvm_v8i64_ty, llvm_ptr_ty,
                             llvm_v8i64_ty, llvm_i8_ty, llvm_i32_ty],
                            [IntrReadMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_gather_qpi_512  :
      DefaultAttrsIntrinsic<[llvm_v8i32_ty], [llvm_v8i32_ty, llvm_ptr_ty,
                             llvm_v8i64_ty, llvm_i8_ty, llvm_i32_ty],
                            [IntrReadMem, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_gather3div2_df :
      DefaultAttrsIntrinsic<[llvm_v2f64_ty],
          [llvm_v2f64_ty, llvm_ptr_ty, llvm_v2i64_ty, llvm_i8_ty, llvm_i32_ty],
          [IntrReadMem, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_gather3div2_di :
      DefaultAttrsIntrinsic<[llvm_v2i64_ty],
          [llvm_v2i64_ty, llvm_ptr_ty, llvm_v2i64_ty, llvm_i8_ty, llvm_i32_ty],
          [IntrReadMem, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_gather3div4_df :
      DefaultAttrsIntrinsic<[llvm_v4f64_ty],
          [llvm_v4f64_ty, llvm_ptr_ty, llvm_v4i64_ty, llvm_i8_ty, llvm_i32_ty],
          [IntrReadMem, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_gather3div4_di :
      DefaultAttrsIntrinsic<[llvm_v4i64_ty],
          [llvm_v4i64_ty, llvm_ptr_ty, llvm_v4i64_ty, llvm_i8_ty, llvm_i32_ty],
          [IntrReadMem, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_gather3div4_sf :
      DefaultAttrsIntrinsic<[llvm_v4f32_ty],
          [llvm_v4f32_ty, llvm_ptr_ty, llvm_v2i64_ty, llvm_i8_ty, llvm_i32_ty],
          [IntrReadMem, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_gather3div4_si :
      DefaultAttrsIntrinsic<[llvm_v4i32_ty],
          [llvm_v4i32_ty, llvm_ptr_ty, llvm_v2i64_ty, llvm_i8_ty, llvm_i32_ty],
          [IntrReadMem, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_gather3div8_sf :
      DefaultAttrsIntrinsic<[llvm_v4f32_ty],
          [llvm_v4f32_ty, llvm_ptr_ty, llvm_v4i64_ty, llvm_i8_ty, llvm_i32_ty],
          [IntrReadMem, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_gather3div8_si :
      DefaultAttrsIntrinsic<[llvm_v4i32_ty],
          [llvm_v4i32_ty, llvm_ptr_ty, llvm_v4i64_ty, llvm_i8_ty, llvm_i32_ty],
          [IntrReadMem, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_gather3siv2_df :
      DefaultAttrsIntrinsic<[llvm_v2f64_ty],
          [llvm_v2f64_ty, llvm_ptr_ty, llvm_v4i32_ty, llvm_i8_ty, llvm_i32_ty],
          [IntrReadMem, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_gather3siv2_di:
      DefaultAttrsIntrinsic<[llvm_v2i64_ty],
          [llvm_v2i64_ty, llvm_ptr_ty, llvm_v4i32_ty, llvm_i8_ty, llvm_i32_ty],
          [IntrReadMem, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_gather3siv4_df :
      DefaultAttrsIntrinsic<[llvm_v4f64_ty],
          [llvm_v4f64_ty, llvm_ptr_ty, llvm_v4i32_ty, llvm_i8_ty, llvm_i32_ty],
          [IntrReadMem, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_gather3siv4_di :
      DefaultAttrsIntrinsic<[llvm_v4i64_ty],
          [llvm_v4i64_ty, llvm_ptr_ty, llvm_v4i32_ty, llvm_i8_ty, llvm_i32_ty],
          [IntrReadMem, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_gather3siv4_sf :
      DefaultAttrsIntrinsic<[llvm_v4f32_ty],
          [llvm_v4f32_ty, llvm_ptr_ty, llvm_v4i32_ty, llvm_i8_ty, llvm_i32_ty],
          [IntrReadMem, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_gather3siv4_si :
      DefaultAttrsIntrinsic<[llvm_v4i32_ty],
          [llvm_v4i32_ty, llvm_ptr_ty, llvm_v4i32_ty, llvm_i8_ty, llvm_i32_ty],
          [IntrReadMem, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_gather3siv8_sf :
      DefaultAttrsIntrinsic<[llvm_v8f32_ty],
          [llvm_v8f32_ty, llvm_ptr_ty, llvm_v8i32_ty, llvm_i8_ty, llvm_i32_ty],
          [IntrReadMem, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_gather3siv8_si :
      DefaultAttrsIntrinsic<[llvm_v8i32_ty],
          [llvm_v8i32_ty, llvm_ptr_ty, llvm_v8i32_ty, llvm_i8_ty, llvm_i32_ty],
          [IntrReadMem, ImmArg<ArgIndex<4>>]>;

// scatter
  // NOTE: These are deprecated in favor of the versions that take a vXi1 mask.
  // NOTE: These can't be ArgMemOnly because you can put the address completely
  // in the index register.
  def int_x86_avx512_scatter_dpd_512  :
          Intrinsic<[], [llvm_ptr_ty, llvm_i8_ty,
                        llvm_v8i32_ty, llvm_v8f64_ty, llvm_i32_ty],
                    [ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_scatter_dps_512  :
          Intrinsic<[], [llvm_ptr_ty, llvm_i16_ty,
                       llvm_v16i32_ty, llvm_v16f32_ty, llvm_i32_ty],
                    [ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_scatter_qpd_512  :
          Intrinsic<[], [llvm_ptr_ty, llvm_i8_ty,
                     llvm_v8i64_ty, llvm_v8f64_ty, llvm_i32_ty],
                    [ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_scatter_qps_512  :
          Intrinsic<[], [llvm_ptr_ty, llvm_i8_ty,
                     llvm_v8i64_ty, llvm_v8f32_ty, llvm_i32_ty],
                    [ImmArg<ArgIndex<4>>]>;


  def int_x86_avx512_scatter_dpq_512  :
          Intrinsic<[], [llvm_ptr_ty, llvm_i8_ty,
                         llvm_v8i32_ty, llvm_v8i64_ty, llvm_i32_ty],
                    [ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_scatter_dpi_512  :
          Intrinsic<[], [llvm_ptr_ty, llvm_i16_ty,
                     llvm_v16i32_ty, llvm_v16i32_ty, llvm_i32_ty],
                    [ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_scatter_qpq_512  :
          Intrinsic<[], [llvm_ptr_ty, llvm_i8_ty,llvm_v8i64_ty, llvm_v8i64_ty,
                         llvm_i32_ty],
                    [ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_scatter_qpi_512  :
          Intrinsic<[], [llvm_ptr_ty, llvm_i8_ty, llvm_v8i64_ty, llvm_v8i32_ty,
                         llvm_i32_ty],
                    [ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_scatterdiv2_df :
        Intrinsic<[],
        [llvm_ptr_ty, llvm_i8_ty, llvm_v2i64_ty, llvm_v2f64_ty, llvm_i32_ty],
        [ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_scatterdiv2_di :
          Intrinsic<[],
          [llvm_ptr_ty, llvm_i8_ty, llvm_v2i64_ty, llvm_v2i64_ty, llvm_i32_ty],
          [ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_scatterdiv4_df :
          Intrinsic<[],
          [llvm_ptr_ty, llvm_i8_ty, llvm_v4i64_ty, llvm_v4f64_ty, llvm_i32_ty],
          [ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_scatterdiv4_di :
          Intrinsic<[],
          [llvm_ptr_ty, llvm_i8_ty, llvm_v4i64_ty, llvm_v4i64_ty, llvm_i32_ty],
          [ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_scatterdiv4_sf :
          Intrinsic<[],
          [llvm_ptr_ty, llvm_i8_ty, llvm_v2i64_ty, llvm_v4f32_ty, llvm_i32_ty],
          [ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_scatterdiv4_si :
          Intrinsic<[],
          [llvm_ptr_ty, llvm_i8_ty, llvm_v2i64_ty, llvm_v4i32_ty, llvm_i32_ty],
          [ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_scatterdiv8_sf :
          Intrinsic<[],
          [llvm_ptr_ty, llvm_i8_ty, llvm_v4i64_ty, llvm_v4f32_ty, llvm_i32_ty],
          [ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_scatterdiv8_si :
          Intrinsic<[],
          [llvm_ptr_ty, llvm_i8_ty, llvm_v4i64_ty, llvm_v4i32_ty, llvm_i32_ty],
          [ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_scattersiv2_df :
          Intrinsic<[],
          [llvm_ptr_ty, llvm_i8_ty, llvm_v4i32_ty, llvm_v2f64_ty, llvm_i32_ty],
          [ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_scattersiv2_di :
          Intrinsic<[],
          [llvm_ptr_ty, llvm_i8_ty, llvm_v4i32_ty, llvm_v2i64_ty, llvm_i32_ty],
          [ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_scattersiv4_df :
          Intrinsic<[],
          [llvm_ptr_ty, llvm_i8_ty, llvm_v4i32_ty, llvm_v4f64_ty, llvm_i32_ty],
          [ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_scattersiv4_di :
          Intrinsic<[],
          [llvm_ptr_ty, llvm_i8_ty, llvm_v4i32_ty, llvm_v4i64_ty, llvm_i32_ty],
          [ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_scattersiv4_sf :
          Intrinsic<[],
          [llvm_ptr_ty, llvm_i8_ty, llvm_v4i32_ty, llvm_v4f32_ty, llvm_i32_ty],
          [ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_scattersiv4_si :
          Intrinsic<[],
          [llvm_ptr_ty, llvm_i8_ty, llvm_v4i32_ty, llvm_v4i32_ty, llvm_i32_ty],
          [ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_scattersiv8_sf :
          Intrinsic<[],
          [llvm_ptr_ty, llvm_i8_ty, llvm_v8i32_ty, llvm_v8f32_ty, llvm_i32_ty],
          [ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_scattersiv8_si :
          Intrinsic<[],
          [llvm_ptr_ty, llvm_i8_ty, llvm_v8i32_ty, llvm_v8i32_ty, llvm_i32_ty],
          [ImmArg<ArgIndex<4>>]>;
}

// AVX512 gather/scatter intrinsics that use vXi1 masks.
let TargetPrefix = "x86" in {
  // NOTE: These can't be ArgMemOnly because you can put the address completely
  // in the index register.
  def int_x86_avx512_mask_gather_dpd_512  :
      DefaultAttrsIntrinsic<[llvm_v8f64_ty], [llvm_v8f64_ty, llvm_ptr_ty,
                             llvm_v8i32_ty, llvm_v8i1_ty, llvm_i32_ty],
                            [IntrReadMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_mask_gather_dps_512  :
      DefaultAttrsIntrinsic<[llvm_v16f32_ty], [llvm_v16f32_ty, llvm_ptr_ty,
                             llvm_v16i32_ty, llvm_v16i1_ty, llvm_i32_ty],
                            [IntrReadMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_mask_gather_qpd_512  :
      DefaultAttrsIntrinsic<[llvm_v8f64_ty], [llvm_v8f64_ty, llvm_ptr_ty,
                             llvm_v8i64_ty, llvm_v8i1_ty, llvm_i32_ty],
                            [IntrReadMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_mask_gather_qps_512  :
      DefaultAttrsIntrinsic<[llvm_v8f32_ty], [llvm_v8f32_ty, llvm_ptr_ty,
                             llvm_v8i64_ty, llvm_v8i1_ty, llvm_i32_ty],
                            [IntrReadMem, ImmArg<ArgIndex<4>>]>;


  def int_x86_avx512_mask_gather_dpq_512  :
      DefaultAttrsIntrinsic<[llvm_v8i64_ty], [llvm_v8i64_ty, llvm_ptr_ty,
                             llvm_v8i32_ty, llvm_v8i1_ty, llvm_i32_ty],
                            [IntrReadMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_mask_gather_dpi_512  :
      DefaultAttrsIntrinsic<[llvm_v16i32_ty], [llvm_v16i32_ty, llvm_ptr_ty,
                             llvm_v16i32_ty, llvm_v16i1_ty, llvm_i32_ty],
                            [IntrReadMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_mask_gather_qpq_512  :
      DefaultAttrsIntrinsic<[llvm_v8i64_ty], [llvm_v8i64_ty, llvm_ptr_ty,
                             llvm_v8i64_ty, llvm_v8i1_ty, llvm_i32_ty],
                            [IntrReadMem, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_mask_gather_qpi_512  :
      DefaultAttrsIntrinsic<[llvm_v8i32_ty], [llvm_v8i32_ty, llvm_ptr_ty,
                             llvm_v8i64_ty, llvm_v8i1_ty, llvm_i32_ty],
                            [IntrReadMem, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_mask_gather3div2_df :
      DefaultAttrsIntrinsic<[llvm_v2f64_ty],
          [llvm_v2f64_ty, llvm_ptr_ty, llvm_v2i64_ty, llvm_v2i1_ty, llvm_i32_ty],
          [IntrReadMem, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_mask_gather3div2_di :
      DefaultAttrsIntrinsic<[llvm_v2i64_ty],
          [llvm_v2i64_ty, llvm_ptr_ty, llvm_v2i64_ty, llvm_v2i1_ty, llvm_i32_ty],
          [IntrReadMem, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_mask_gather3div4_df :
      DefaultAttrsIntrinsic<[llvm_v4f64_ty],
          [llvm_v4f64_ty, llvm_ptr_ty, llvm_v4i64_ty, llvm_v4i1_ty, llvm_i32_ty],
          [IntrReadMem, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_mask_gather3div4_di :
      DefaultAttrsIntrinsic<[llvm_v4i64_ty],
          [llvm_v4i64_ty, llvm_ptr_ty, llvm_v4i64_ty, llvm_v4i1_ty, llvm_i32_ty],
          [IntrReadMem, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_mask_gather3div4_sf :
      DefaultAttrsIntrinsic<[llvm_v4f32_ty],
          [llvm_v4f32_ty, llvm_ptr_ty, llvm_v2i64_ty, llvm_v2i1_ty, llvm_i32_ty],
          [IntrReadMem, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_mask_gather3div4_si :
      DefaultAttrsIntrinsic<[llvm_v4i32_ty],
          [llvm_v4i32_ty, llvm_ptr_ty, llvm_v2i64_ty, llvm_v2i1_ty, llvm_i32_ty],
          [IntrReadMem, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_mask_gather3div8_sf :
      DefaultAttrsIntrinsic<[llvm_v4f32_ty],
          [llvm_v4f32_ty, llvm_ptr_ty, llvm_v4i64_ty, llvm_v4i1_ty, llvm_i32_ty],
          [IntrReadMem, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_mask_gather3div8_si :
      DefaultAttrsIntrinsic<[llvm_v4i32_ty],
          [llvm_v4i32_ty, llvm_ptr_ty, llvm_v4i64_ty, llvm_v4i1_ty, llvm_i32_ty],
          [IntrReadMem, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_mask_gather3siv2_df :
      DefaultAttrsIntrinsic<[llvm_v2f64_ty],
          [llvm_v2f64_ty, llvm_ptr_ty, llvm_v4i32_ty, llvm_v2i1_ty, llvm_i32_ty],
          [IntrReadMem, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_mask_gather3siv2_di :
      DefaultAttrsIntrinsic<[llvm_v2i64_ty],
          [llvm_v2i64_ty, llvm_ptr_ty, llvm_v4i32_ty, llvm_v2i1_ty, llvm_i32_ty],
          [IntrReadMem, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_mask_gather3siv4_df :
      DefaultAttrsIntrinsic<[llvm_v4f64_ty],
          [llvm_v4f64_ty, llvm_ptr_ty, llvm_v4i32_ty, llvm_v4i1_ty, llvm_i32_ty],
          [IntrReadMem, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_mask_gather3siv4_di :
      DefaultAttrsIntrinsic<[llvm_v4i64_ty],
          [llvm_v4i64_ty, llvm_ptr_ty, llvm_v4i32_ty, llvm_v4i1_ty, llvm_i32_ty],
          [IntrReadMem, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_mask_gather3siv4_sf :
      DefaultAttrsIntrinsic<[llvm_v4f32_ty],
          [llvm_v4f32_ty, llvm_ptr_ty, llvm_v4i32_ty, llvm_v4i1_ty, llvm_i32_ty],
          [IntrReadMem, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_mask_gather3siv4_si :
      DefaultAttrsIntrinsic<[llvm_v4i32_ty],
          [llvm_v4i32_ty, llvm_ptr_ty, llvm_v4i32_ty, llvm_v4i1_ty, llvm_i32_ty],
          [IntrReadMem, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_mask_gather3siv8_sf :
      DefaultAttrsIntrinsic<[llvm_v8f32_ty],
          [llvm_v8f32_ty, llvm_ptr_ty, llvm_v8i32_ty, llvm_v8i1_ty, llvm_i32_ty],
          [IntrReadMem, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_mask_gather3siv8_si :
      DefaultAttrsIntrinsic<[llvm_v8i32_ty],
          [llvm_v8i32_ty, llvm_ptr_ty, llvm_v8i32_ty, llvm_v8i1_ty, llvm_i32_ty],
          [IntrReadMem, ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_mask_scatter_dpd_512  :
          Intrinsic<[], [llvm_ptr_ty, llvm_v8i1_ty,
                        llvm_v8i32_ty, llvm_v8f64_ty, llvm_i32_ty],
                    [ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_mask_scatter_dps_512  :
          Intrinsic<[], [llvm_ptr_ty, llvm_v16i1_ty,
                       llvm_v16i32_ty, llvm_v16f32_ty, llvm_i32_ty],
                    [ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_mask_scatter_qpd_512  :
          Intrinsic<[], [llvm_ptr_ty, llvm_v8i1_ty,
                     llvm_v8i64_ty, llvm_v8f64_ty, llvm_i32_ty],
                    [ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_mask_scatter_qps_512  :
          Intrinsic<[], [llvm_ptr_ty, llvm_v8i1_ty,
                     llvm_v8i64_ty, llvm_v8f32_ty, llvm_i32_ty],
                    [ImmArg<ArgIndex<4>>]>;


  // NOTE: These can't be ArgMemOnly because you can put the address completely
  // in the index register.
  def int_x86_avx512_mask_scatter_dpq_512  :
          Intrinsic<[], [llvm_ptr_ty, llvm_v8i1_ty,
                         llvm_v8i32_ty, llvm_v8i64_ty, llvm_i32_ty],
                    [ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_mask_scatter_dpi_512  :
          Intrinsic<[], [llvm_ptr_ty, llvm_v16i1_ty,
                     llvm_v16i32_ty, llvm_v16i32_ty, llvm_i32_ty],
                    [ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_mask_scatter_qpq_512  :
          Intrinsic<[], [llvm_ptr_ty, llvm_v8i1_ty,llvm_v8i64_ty, llvm_v8i64_ty,
                         llvm_i32_ty],
                    [ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_mask_scatter_qpi_512  :
          Intrinsic<[], [llvm_ptr_ty, llvm_v8i1_ty, llvm_v8i64_ty, llvm_v8i32_ty,
                         llvm_i32_ty],
                    [ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_mask_scatterdiv2_df :
        Intrinsic<[],
        [llvm_ptr_ty, llvm_v2i1_ty, llvm_v2i64_ty, llvm_v2f64_ty, llvm_i32_ty],
        [ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_mask_scatterdiv2_di :
          Intrinsic<[],
          [llvm_ptr_ty, llvm_v2i1_ty, llvm_v2i64_ty, llvm_v2i64_ty, llvm_i32_ty],
          [ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_mask_scatterdiv4_df :
          Intrinsic<[],
          [llvm_ptr_ty, llvm_v4i1_ty, llvm_v4i64_ty, llvm_v4f64_ty, llvm_i32_ty],
          [ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_mask_scatterdiv4_di :
          Intrinsic<[],
          [llvm_ptr_ty, llvm_v4i1_ty, llvm_v4i64_ty, llvm_v4i64_ty, llvm_i32_ty],
          [ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_mask_scatterdiv4_sf :
          Intrinsic<[],
          [llvm_ptr_ty, llvm_v2i1_ty, llvm_v2i64_ty, llvm_v4f32_ty, llvm_i32_ty],
          [ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_mask_scatterdiv4_si :
          Intrinsic<[],
          [llvm_ptr_ty, llvm_v2i1_ty, llvm_v2i64_ty, llvm_v4i32_ty, llvm_i32_ty],
          [ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_mask_scatterdiv8_sf :
          Intrinsic<[],
          [llvm_ptr_ty, llvm_v4i1_ty, llvm_v4i64_ty, llvm_v4f32_ty, llvm_i32_ty],
          [ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_mask_scatterdiv8_si :
          Intrinsic<[],
          [llvm_ptr_ty, llvm_v4i1_ty, llvm_v4i64_ty, llvm_v4i32_ty, llvm_i32_ty],
          [ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_mask_scattersiv2_df :
          Intrinsic<[],
          [llvm_ptr_ty, llvm_v2i1_ty, llvm_v4i32_ty, llvm_v2f64_ty, llvm_i32_ty],
          [ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_mask_scattersiv2_di :
          Intrinsic<[],
          [llvm_ptr_ty, llvm_v2i1_ty, llvm_v4i32_ty, llvm_v2i64_ty, llvm_i32_ty],
          [ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_mask_scattersiv4_df :
          Intrinsic<[],
          [llvm_ptr_ty, llvm_v4i1_ty, llvm_v4i32_ty, llvm_v4f64_ty, llvm_i32_ty],
          [ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_mask_scattersiv4_di :
          Intrinsic<[],
          [llvm_ptr_ty, llvm_v4i1_ty, llvm_v4i32_ty, llvm_v4i64_ty, llvm_i32_ty],
          [ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_mask_scattersiv4_sf :
          Intrinsic<[],
          [llvm_ptr_ty, llvm_v4i1_ty, llvm_v4i32_ty, llvm_v4f32_ty, llvm_i32_ty],
          [ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_mask_scattersiv4_si :
          Intrinsic<[],
          [llvm_ptr_ty, llvm_v4i1_ty, llvm_v4i32_ty, llvm_v4i32_ty, llvm_i32_ty],
          [ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_mask_scattersiv8_sf :
          Intrinsic<[],
          [llvm_ptr_ty, llvm_v8i1_ty, llvm_v8i32_ty, llvm_v8f32_ty, llvm_i32_ty],
          [ImmArg<ArgIndex<4>>]>;

  def int_x86_avx512_mask_scattersiv8_si :
          Intrinsic<[],
          [llvm_ptr_ty, llvm_v8i1_ty, llvm_v8i32_ty, llvm_v8i32_ty, llvm_i32_ty],
          [ImmArg<ArgIndex<4>>]>;
}

// AVX-512 conflict detection instruction
// Instructions that count the number of leading zero bits
let TargetPrefix = "x86" in {
  def int_x86_avx512_conflict_d_128 :
          ClangBuiltin<"__builtin_ia32_vpconflictsi_128">,
          DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v4i32_ty], [IntrNoMem]>;
  def int_x86_avx512_conflict_d_256 :
          ClangBuiltin<"__builtin_ia32_vpconflictsi_256">,
          DefaultAttrsIntrinsic<[llvm_v8i32_ty], [llvm_v8i32_ty], [IntrNoMem]>;
  def int_x86_avx512_conflict_d_512 :
          ClangBuiltin<"__builtin_ia32_vpconflictsi_512">,
          DefaultAttrsIntrinsic<[llvm_v16i32_ty], [llvm_v16i32_ty],
                                [IntrNoMem]>;

  def int_x86_avx512_conflict_q_128 :
          ClangBuiltin<"__builtin_ia32_vpconflictdi_128">,
          DefaultAttrsIntrinsic<[llvm_v2i64_ty], [llvm_v2i64_ty], [IntrNoMem]>;
  def int_x86_avx512_conflict_q_256 :
          ClangBuiltin<"__builtin_ia32_vpconflictdi_256">,
          DefaultAttrsIntrinsic<[llvm_v4i64_ty], [llvm_v4i64_ty], [IntrNoMem]>;
  def int_x86_avx512_conflict_q_512 :
          ClangBuiltin<"__builtin_ia32_vpconflictdi_512">,
          DefaultAttrsIntrinsic<[llvm_v8i64_ty], [llvm_v8i64_ty], [IntrNoMem]>;
}

// Compares
let TargetPrefix = "x86" in {
  // 512-bit
  def int_x86_avx512_vcomi_sd : ClangBuiltin<"__builtin_ia32_vcomisd">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v2f64_ty,
                             llvm_v2f64_ty, llvm_i32_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<2>>,
                             ImmArg<ArgIndex<3>>]>;
  def int_x86_avx512_vcomi_ss : ClangBuiltin<"__builtin_ia32_vcomiss">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v4f32_ty,
                             llvm_v4f32_ty, llvm_i32_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<2>>,
                             ImmArg<ArgIndex<3>>]>;
}

// Native compact-memory operations retain zero-mask and dead-result effects.
// The address is a native-width offset before the constant segment override.
// Integer vector carriers transport raw bits; kind selects B/W/D/Q/PS/PD.
let TargetPrefix = "x86" in {
  def int_x86_avx512_compressstore128_native :
      Intrinsic<[], [llvm_ptr_ty, llvm_i64_ty, llvm_v4i32_ty, llvm_i32_ty,
                     llvm_i32_ty],
                [ImmArg<ArgIndex<3>>, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_expandload128_native :
      Intrinsic<[llvm_v4i32_ty],
                [llvm_ptr_ty, llvm_i64_ty, llvm_v4i32_ty, llvm_i32_ty,
                 llvm_i32_ty, llvm_i32_ty],
                [ImmArg<ArgIndex<3>>, ImmArg<ArgIndex<4>>,
                 ImmArg<ArgIndex<5>>]>;
  def int_x86_avx512_compressstore256_native :
      Intrinsic<[], [llvm_ptr_ty, llvm_i64_ty, llvm_v8i32_ty, llvm_i32_ty,
                     llvm_i32_ty],
                [ImmArg<ArgIndex<3>>, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_expandload256_native :
      Intrinsic<[llvm_v8i32_ty],
                [llvm_ptr_ty, llvm_i64_ty, llvm_v8i32_ty, llvm_i32_ty,
                 llvm_i32_ty, llvm_i32_ty],
                [ImmArg<ArgIndex<3>>, ImmArg<ArgIndex<4>>,
                 ImmArg<ArgIndex<5>>]>;
  def int_x86_avx512_compressstore512_native :
      Intrinsic<[], [llvm_ptr_ty, llvm_i64_ty, llvm_v16i32_ty, llvm_i32_ty,
                     llvm_i32_ty],
                [ImmArg<ArgIndex<3>>, ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_expandload512_native :
      Intrinsic<[llvm_v16i32_ty],
                [llvm_ptr_ty, llvm_i64_ty, llvm_v16i32_ty, llvm_i32_ty,
                 llvm_i32_ty, llvm_i32_ty],
                [ImmArg<ArgIndex<3>>, ImmArg<ArgIndex<4>>,
                 ImmArg<ArgIndex<5>>]>;
}

// Four-register source groups are explicit SSA inputs. Memory, mask suppression
// and the four sequential arithmetic/exception steps belong to one instruction.
let TargetPrefix = "x86" in {
  class X86FourSourceNativeIntrinsic<LLVMType V> :
      Intrinsic<[V], [llvm_ptr_ty, V, V, V, V, V, llvm_i16_ty,
                      llvm_i32_ty, llvm_i32_ty],
                [ImmArg<ArgIndex<7>>, ImmArg<ArgIndex<8>>]>;
  def int_x86_avx512_v4fmaddps_native :
      X86FourSourceNativeIntrinsic<llvm_v16i32_ty>;
  def int_x86_avx512_v4fnmaddps_native :
      X86FourSourceNativeIntrinsic<llvm_v16i32_ty>;
  def int_x86_avx512_v4fmaddss_native :
      X86FourSourceNativeIntrinsic<llvm_v4i32_ty>;
  def int_x86_avx512_v4fnmaddss_native :
      X86FourSourceNativeIntrinsic<llvm_v4i32_ty>;
  def int_x86_avx512_vp4dpwssd_native :
      X86FourSourceNativeIntrinsic<llvm_v16i32_ty>;
  def int_x86_avx512_vp4dpwssds_native :
      X86FourSourceNativeIntrinsic<llvm_v16i32_ty>;
}

// Compress, Expand
let TargetPrefix = "x86" in {
  def int_x86_avx512_mask_compress :
      DefaultAttrsIntrinsic<[llvm_anyvector_ty],
                            [LLVMMatchType<0>, LLVMMatchType<0>,
                             LLVMScalarOrSameVectorWidth<0, llvm_i1_ty>],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_expand :
      DefaultAttrsIntrinsic<[llvm_anyvector_ty],
                            [LLVMMatchType<0>, LLVMMatchType<0>,
                             LLVMScalarOrSameVectorWidth<0, llvm_i1_ty>],
                            [IntrNoMem]>;
}

// truncate
let TargetPrefix = "x86" in {
  def int_x86_avx512_mask_pmov_qb_128 :
      ClangBuiltin<"__builtin_ia32_pmovqb128_mask">,
      DefaultAttrsIntrinsic<[llvm_v16i8_ty],
                            [llvm_v2i64_ty, llvm_v16i8_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmov_qb_mem_128 :
      ClangBuiltin<"__builtin_ia32_pmovqb128mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v2i64_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmovs_qb_128 :
      ClangBuiltin<"__builtin_ia32_pmovsqb128_mask">,
      DefaultAttrsIntrinsic<[llvm_v16i8_ty],
                            [llvm_v2i64_ty, llvm_v16i8_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmovs_qb_mem_128 :
      ClangBuiltin<"__builtin_ia32_pmovsqb128mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v2i64_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmovus_qb_128 :
      ClangBuiltin<"__builtin_ia32_pmovusqb128_mask">,
      DefaultAttrsIntrinsic<[llvm_v16i8_ty],
                            [llvm_v2i64_ty, llvm_v16i8_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmovus_qb_mem_128 :
      ClangBuiltin<"__builtin_ia32_pmovusqb128mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v2i64_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmov_qb_256 :
      ClangBuiltin<"__builtin_ia32_pmovqb256_mask">,
      DefaultAttrsIntrinsic<[llvm_v16i8_ty],
                            [llvm_v4i64_ty, llvm_v16i8_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmov_qb_mem_256 :
      ClangBuiltin<"__builtin_ia32_pmovqb256mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v4i64_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmovs_qb_256 :
      ClangBuiltin<"__builtin_ia32_pmovsqb256_mask">,
      DefaultAttrsIntrinsic<[llvm_v16i8_ty],
                            [llvm_v4i64_ty, llvm_v16i8_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmovs_qb_mem_256 :
      ClangBuiltin<"__builtin_ia32_pmovsqb256mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v4i64_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmovus_qb_256 :
      ClangBuiltin<"__builtin_ia32_pmovusqb256_mask">,
      DefaultAttrsIntrinsic<[llvm_v16i8_ty],
                            [llvm_v4i64_ty, llvm_v16i8_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmovus_qb_mem_256 :
      ClangBuiltin<"__builtin_ia32_pmovusqb256mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v4i64_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmov_qb_512 :
      ClangBuiltin<"__builtin_ia32_pmovqb512_mask">,
      DefaultAttrsIntrinsic<[llvm_v16i8_ty],
                            [llvm_v8i64_ty, llvm_v16i8_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmov_qb_mem_512 :
      ClangBuiltin<"__builtin_ia32_pmovqb512mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v8i64_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmovs_qb_512 :
      ClangBuiltin<"__builtin_ia32_pmovsqb512_mask">,
      DefaultAttrsIntrinsic<[llvm_v16i8_ty],
                            [llvm_v8i64_ty, llvm_v16i8_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmovs_qb_mem_512 :
      ClangBuiltin<"__builtin_ia32_pmovsqb512mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v8i64_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmovus_qb_512 :
      ClangBuiltin<"__builtin_ia32_pmovusqb512_mask">,
      DefaultAttrsIntrinsic<[llvm_v16i8_ty],
                            [llvm_v8i64_ty, llvm_v16i8_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmovus_qb_mem_512 :
      ClangBuiltin<"__builtin_ia32_pmovusqb512mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v8i64_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmov_qw_128 :
      ClangBuiltin<"__builtin_ia32_pmovqw128_mask">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty],
                            [llvm_v2i64_ty, llvm_v8i16_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmov_qw_mem_128 :
      ClangBuiltin<"__builtin_ia32_pmovqw128mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v2i64_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmovs_qw_128 :
      ClangBuiltin<"__builtin_ia32_pmovsqw128_mask">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty],
                            [llvm_v2i64_ty, llvm_v8i16_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmovs_qw_mem_128 :
      ClangBuiltin<"__builtin_ia32_pmovsqw128mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v2i64_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmovus_qw_128 :
      ClangBuiltin<"__builtin_ia32_pmovusqw128_mask">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty],
                            [llvm_v2i64_ty, llvm_v8i16_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmovus_qw_mem_128 :
      ClangBuiltin<"__builtin_ia32_pmovusqw128mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v2i64_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmov_qw_256 :
      ClangBuiltin<"__builtin_ia32_pmovqw256_mask">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty],
                            [llvm_v4i64_ty, llvm_v8i16_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmov_qw_mem_256 :
      ClangBuiltin<"__builtin_ia32_pmovqw256mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v4i64_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmovs_qw_256 :
      ClangBuiltin<"__builtin_ia32_pmovsqw256_mask">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty],
                            [llvm_v4i64_ty, llvm_v8i16_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmovs_qw_mem_256 :
      ClangBuiltin<"__builtin_ia32_pmovsqw256mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v4i64_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmovus_qw_256 :
      ClangBuiltin<"__builtin_ia32_pmovusqw256_mask">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty],
                            [llvm_v4i64_ty, llvm_v8i16_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmovus_qw_mem_256 :
      ClangBuiltin<"__builtin_ia32_pmovusqw256mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v4i64_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmov_qw_512 :
      DefaultAttrsIntrinsic<[llvm_v8i16_ty],
                            [llvm_v8i64_ty, llvm_v8i16_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmov_qw_mem_512 :
      ClangBuiltin<"__builtin_ia32_pmovqw512mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v8i64_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmovs_qw_512 :
      ClangBuiltin<"__builtin_ia32_pmovsqw512_mask">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty],
                            [llvm_v8i64_ty, llvm_v8i16_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmovs_qw_mem_512 :
      ClangBuiltin<"__builtin_ia32_pmovsqw512mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v8i64_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmovus_qw_512 :
      ClangBuiltin<"__builtin_ia32_pmovusqw512_mask">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty],
                            [llvm_v8i64_ty, llvm_v8i16_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmovus_qw_mem_512 :
      ClangBuiltin<"__builtin_ia32_pmovusqw512mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v8i64_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmov_qd_128 :
      ClangBuiltin<"__builtin_ia32_pmovqd128_mask">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty],
                            [llvm_v2i64_ty, llvm_v4i32_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmov_qd_mem_128 :
      ClangBuiltin<"__builtin_ia32_pmovqd128mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v2i64_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmovs_qd_128 :
      ClangBuiltin<"__builtin_ia32_pmovsqd128_mask">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty],
                            [llvm_v2i64_ty, llvm_v4i32_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmovs_qd_mem_128 :
      ClangBuiltin<"__builtin_ia32_pmovsqd128mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v2i64_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmovus_qd_128 :
      ClangBuiltin<"__builtin_ia32_pmovusqd128_mask">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty],
                            [llvm_v2i64_ty, llvm_v4i32_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmovus_qd_mem_128 :
      ClangBuiltin<"__builtin_ia32_pmovusqd128mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v2i64_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmov_qd_mem_256 :
      ClangBuiltin<"__builtin_ia32_pmovqd256mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v4i64_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmovs_qd_256 :
      ClangBuiltin<"__builtin_ia32_pmovsqd256_mask">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty],
                            [llvm_v4i64_ty, llvm_v4i32_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmovs_qd_mem_256 :
      ClangBuiltin<"__builtin_ia32_pmovsqd256mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v4i64_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmovus_qd_256 :
      ClangBuiltin<"__builtin_ia32_pmovusqd256_mask">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty],
                            [llvm_v4i64_ty, llvm_v4i32_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmovus_qd_mem_256 :
      ClangBuiltin<"__builtin_ia32_pmovusqd256mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v4i64_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmov_qd_mem_512 :
      ClangBuiltin<"__builtin_ia32_pmovqd512mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v8i64_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmovs_qd_512 :
      ClangBuiltin<"__builtin_ia32_pmovsqd512_mask">,
      DefaultAttrsIntrinsic<[llvm_v8i32_ty],
                            [llvm_v8i64_ty, llvm_v8i32_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmovs_qd_mem_512 :
      ClangBuiltin<"__builtin_ia32_pmovsqd512mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v8i64_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmovus_qd_512 :
      ClangBuiltin<"__builtin_ia32_pmovusqd512_mask">,
      DefaultAttrsIntrinsic<[llvm_v8i32_ty],
                            [llvm_v8i64_ty, llvm_v8i32_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmovus_qd_mem_512 :
      ClangBuiltin<"__builtin_ia32_pmovusqd512mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v8i64_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmov_db_128 :
      ClangBuiltin<"__builtin_ia32_pmovdb128_mask">,
      DefaultAttrsIntrinsic<[llvm_v16i8_ty],
                            [llvm_v4i32_ty, llvm_v16i8_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmov_db_mem_128 :
      ClangBuiltin<"__builtin_ia32_pmovdb128mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v4i32_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmovs_db_128 :
      ClangBuiltin<"__builtin_ia32_pmovsdb128_mask">,
      DefaultAttrsIntrinsic<[llvm_v16i8_ty],
                            [llvm_v4i32_ty, llvm_v16i8_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmovs_db_mem_128 :
      ClangBuiltin<"__builtin_ia32_pmovsdb128mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v4i32_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmovus_db_128 :
      ClangBuiltin<"__builtin_ia32_pmovusdb128_mask">,
      DefaultAttrsIntrinsic<[llvm_v16i8_ty],
                            [llvm_v4i32_ty, llvm_v16i8_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmovus_db_mem_128 :
      ClangBuiltin<"__builtin_ia32_pmovusdb128mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v4i32_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmov_db_256 :
      ClangBuiltin<"__builtin_ia32_pmovdb256_mask">,
      DefaultAttrsIntrinsic<[llvm_v16i8_ty],
                            [llvm_v8i32_ty, llvm_v16i8_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmov_db_mem_256 :
      ClangBuiltin<"__builtin_ia32_pmovdb256mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v8i32_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmovs_db_256 :
      ClangBuiltin<"__builtin_ia32_pmovsdb256_mask">,
      DefaultAttrsIntrinsic<[llvm_v16i8_ty],
                            [llvm_v8i32_ty, llvm_v16i8_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmovs_db_mem_256 :
      ClangBuiltin<"__builtin_ia32_pmovsdb256mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v8i32_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmovus_db_256 :
      ClangBuiltin<"__builtin_ia32_pmovusdb256_mask">,
      DefaultAttrsIntrinsic<[llvm_v16i8_ty],
                            [llvm_v8i32_ty, llvm_v16i8_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmovus_db_mem_256 :
      ClangBuiltin<"__builtin_ia32_pmovusdb256mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v8i32_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmov_db_512 :
      DefaultAttrsIntrinsic<[llvm_v16i8_ty],
                            [llvm_v16i32_ty, llvm_v16i8_ty, llvm_i16_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmov_db_mem_512 :
      ClangBuiltin<"__builtin_ia32_pmovdb512mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v16i32_ty, llvm_i16_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmovs_db_512 :
      ClangBuiltin<"__builtin_ia32_pmovsdb512_mask">,
      DefaultAttrsIntrinsic<[llvm_v16i8_ty],
                            [llvm_v16i32_ty, llvm_v16i8_ty, llvm_i16_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmovs_db_mem_512 :
      ClangBuiltin<"__builtin_ia32_pmovsdb512mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v16i32_ty, llvm_i16_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmovus_db_512 :
      ClangBuiltin<"__builtin_ia32_pmovusdb512_mask">,
      DefaultAttrsIntrinsic<[llvm_v16i8_ty],
                            [llvm_v16i32_ty, llvm_v16i8_ty, llvm_i16_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmovus_db_mem_512 :
      ClangBuiltin<"__builtin_ia32_pmovusdb512mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v16i32_ty, llvm_i16_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmov_dw_128 :
      ClangBuiltin<"__builtin_ia32_pmovdw128_mask">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty],
                            [llvm_v4i32_ty, llvm_v8i16_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmov_dw_mem_128 :
      ClangBuiltin<"__builtin_ia32_pmovdw128mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v4i32_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmovs_dw_128 :
      ClangBuiltin<"__builtin_ia32_pmovsdw128_mask">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty],
                            [llvm_v4i32_ty, llvm_v8i16_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmovs_dw_mem_128 :
      ClangBuiltin<"__builtin_ia32_pmovsdw128mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v4i32_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmovus_dw_128 :
      ClangBuiltin<"__builtin_ia32_pmovusdw128_mask">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty],
                            [llvm_v4i32_ty, llvm_v8i16_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmovus_dw_mem_128 :
      ClangBuiltin<"__builtin_ia32_pmovusdw128mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v4i32_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmov_dw_256 :
      ClangBuiltin<"__builtin_ia32_pmovdw256_mask">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty],
                            [llvm_v8i32_ty, llvm_v8i16_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmov_dw_mem_256 :
      ClangBuiltin<"__builtin_ia32_pmovdw256mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v8i32_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmovs_dw_256 :
      ClangBuiltin<"__builtin_ia32_pmovsdw256_mask">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty],
                            [llvm_v8i32_ty, llvm_v8i16_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmovs_dw_mem_256 :
      ClangBuiltin<"__builtin_ia32_pmovsdw256mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v8i32_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmovus_dw_256 :
      ClangBuiltin<"__builtin_ia32_pmovusdw256_mask">,
      DefaultAttrsIntrinsic<[llvm_v8i16_ty],
                            [llvm_v8i32_ty, llvm_v8i16_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmovus_dw_mem_256 :
      ClangBuiltin<"__builtin_ia32_pmovusdw256mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v8i32_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmov_dw_512 :
      DefaultAttrsIntrinsic<[llvm_v16i16_ty],
                            [llvm_v16i32_ty, llvm_v16i16_ty, llvm_i16_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmov_dw_mem_512 :
      ClangBuiltin<"__builtin_ia32_pmovdw512mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v16i32_ty, llvm_i16_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmovs_dw_512 :
      ClangBuiltin<"__builtin_ia32_pmovsdw512_mask">,
      DefaultAttrsIntrinsic<[llvm_v16i16_ty],
                            [llvm_v16i32_ty, llvm_v16i16_ty, llvm_i16_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmovs_dw_mem_512 :
      ClangBuiltin<"__builtin_ia32_pmovsdw512mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v16i32_ty, llvm_i16_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmovus_dw_512 :
      ClangBuiltin<"__builtin_ia32_pmovusdw512_mask">,
      DefaultAttrsIntrinsic<[llvm_v16i16_ty],
                            [llvm_v16i32_ty, llvm_v16i16_ty, llvm_i16_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmovus_dw_mem_512 :
      ClangBuiltin<"__builtin_ia32_pmovusdw512mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v16i32_ty, llvm_i16_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmov_wb_128 :
      ClangBuiltin<"__builtin_ia32_pmovwb128_mask">,
      DefaultAttrsIntrinsic<[llvm_v16i8_ty],
                            [llvm_v8i16_ty, llvm_v16i8_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmov_wb_mem_128 :
      ClangBuiltin<"__builtin_ia32_pmovwb128mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v8i16_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmovs_wb_128 :
      ClangBuiltin<"__builtin_ia32_pmovswb128_mask">,
      DefaultAttrsIntrinsic<[llvm_v16i8_ty],
                            [llvm_v8i16_ty, llvm_v16i8_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmovs_wb_mem_128 :
      ClangBuiltin<"__builtin_ia32_pmovswb128mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v8i16_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmovus_wb_128 :
      ClangBuiltin<"__builtin_ia32_pmovuswb128_mask">,
      DefaultAttrsIntrinsic<[llvm_v16i8_ty],
                            [llvm_v8i16_ty, llvm_v16i8_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmovus_wb_mem_128 :
      ClangBuiltin<"__builtin_ia32_pmovuswb128mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v8i16_ty, llvm_i8_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmov_wb_mem_256 :
      ClangBuiltin<"__builtin_ia32_pmovwb256mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v16i16_ty, llvm_i16_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmovs_wb_256 :
      ClangBuiltin<"__builtin_ia32_pmovswb256_mask">,
      DefaultAttrsIntrinsic<[llvm_v16i8_ty],
                            [llvm_v16i16_ty, llvm_v16i8_ty, llvm_i16_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmovs_wb_mem_256 :
      ClangBuiltin<"__builtin_ia32_pmovswb256mem_mask">,
      DefaultAttrsIntrinsic<[],
                          [llvm_ptr_ty, llvm_v16i16_ty, llvm_i16_ty],
                          [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmovus_wb_256 :
      ClangBuiltin<"__builtin_ia32_pmovuswb256_mask">,
      DefaultAttrsIntrinsic<[llvm_v16i8_ty],
                            [llvm_v16i16_ty, llvm_v16i8_ty, llvm_i16_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmovus_wb_mem_256 :
      ClangBuiltin<"__builtin_ia32_pmovuswb256mem_mask">,
      DefaultAttrsIntrinsic<[],
                          [llvm_ptr_ty, llvm_v16i16_ty, llvm_i16_ty],
                          [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmov_wb_mem_512 :
      ClangBuiltin<"__builtin_ia32_pmovwb512mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v32i16_ty, llvm_i32_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmovs_wb_512 :
      ClangBuiltin<"__builtin_ia32_pmovswb512_mask">,
      DefaultAttrsIntrinsic<[llvm_v32i8_ty],
                            [llvm_v32i16_ty, llvm_v32i8_ty, llvm_i32_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmovs_wb_mem_512 :
      ClangBuiltin<"__builtin_ia32_pmovswb512mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v32i16_ty, llvm_i32_ty],
                            [IntrArgMemOnly]>;
  def int_x86_avx512_mask_pmovus_wb_512 :
      ClangBuiltin<"__builtin_ia32_pmovuswb512_mask">,
      DefaultAttrsIntrinsic<[llvm_v32i8_ty],
                            [llvm_v32i16_ty, llvm_v32i8_ty, llvm_i32_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_mask_pmovus_wb_mem_512 :
      ClangBuiltin<"__builtin_ia32_pmovuswb512mem_mask">,
      DefaultAttrsIntrinsic<[],
                            [llvm_ptr_ty, llvm_v32i16_ty, llvm_i32_ty],
                            [IntrArgMemOnly]>;
}

// Bitwise ternary logic
let TargetPrefix = "x86" in {
  def int_x86_avx512_pternlog_d_128 :
      ClangBuiltin<"__builtin_ia32_pternlogd128">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty],
                            [llvm_v4i32_ty, llvm_v4i32_ty, llvm_v4i32_ty,
                             llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<3>>]>;

  def int_x86_avx512_pternlog_d_256 :
      ClangBuiltin<"__builtin_ia32_pternlogd256">,
      DefaultAttrsIntrinsic<[llvm_v8i32_ty],
                            [llvm_v8i32_ty, llvm_v8i32_ty, llvm_v8i32_ty,
                             llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<3>>]>;

  def int_x86_avx512_pternlog_d_512 :
      ClangBuiltin<"__builtin_ia32_pternlogd512">,
      DefaultAttrsIntrinsic<[llvm_v16i32_ty],
                            [llvm_v16i32_ty, llvm_v16i32_ty, llvm_v16i32_ty,
                             llvm_i32_ty], [IntrNoMem, ImmArg<ArgIndex<3>>]>;

  def int_x86_avx512_pternlog_q_128 :
      ClangBuiltin<"__builtin_ia32_pternlogq128">,
      DefaultAttrsIntrinsic<[llvm_v2i64_ty],
                            [llvm_v2i64_ty, llvm_v2i64_ty, llvm_v2i64_ty,
                             llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<3>>]>;

  def int_x86_avx512_pternlog_q_256 :
      ClangBuiltin<"__builtin_ia32_pternlogq256">,
      DefaultAttrsIntrinsic<[llvm_v4i64_ty],
                            [llvm_v4i64_ty, llvm_v4i64_ty, llvm_v4i64_ty,
                             llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<3>>]>;

  def int_x86_avx512_pternlog_q_512 :
      ClangBuiltin<"__builtin_ia32_pternlogq512">,
      DefaultAttrsIntrinsic<[llvm_v8i64_ty],
                            [llvm_v8i64_ty, llvm_v8i64_ty, llvm_v8i64_ty,
                             llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<3>>]>;
}

// vp2intersect
let TargetPrefix = "x86" in {
  def int_x86_avx512_vp2intersect_q_512 :
      DefaultAttrsIntrinsic<[llvm_v8i1_ty, llvm_v8i1_ty],
                            [llvm_v8i64_ty, llvm_v8i64_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_vp2intersect_q_256 :
      DefaultAttrsIntrinsic<[llvm_v4i1_ty, llvm_v4i1_ty],
                            [llvm_v4i64_ty, llvm_v4i64_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_vp2intersect_q_128 :
      DefaultAttrsIntrinsic<[llvm_v2i1_ty, llvm_v2i1_ty],
                            [llvm_v2i64_ty, llvm_v2i64_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_vp2intersect_d_512 :
      DefaultAttrsIntrinsic<[llvm_v16i1_ty, llvm_v16i1_ty],
                            [llvm_v16i32_ty, llvm_v16i32_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_vp2intersect_d_256 :
      DefaultAttrsIntrinsic<[llvm_v8i1_ty, llvm_v8i1_ty],
                            [llvm_v8i32_ty, llvm_v8i32_ty],
                            [IntrNoMem]>;
  def int_x86_avx512_vp2intersect_d_128 :
      DefaultAttrsIntrinsic<[llvm_v4i1_ty, llvm_v4i1_ty],
                            [llvm_v4i32_ty, llvm_v4i32_ty],
                            [IntrNoMem]>;
}

// Misc.
let TargetPrefix = "x86" in {
  // NOTE: These comparison intrinsics are not used by clang as long as the
  //       distinction in signaling behaviour is not implemented.
  def int_x86_avx512_mask_cmp_ps_512 :
      DefaultAttrsIntrinsic<[llvm_v16i1_ty], [llvm_v16f32_ty, llvm_v16f32_ty,
                             llvm_i32_ty, llvm_v16i1_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<2>>,
                             ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_mask_cmp_pd_512 :
      DefaultAttrsIntrinsic<[llvm_v8i1_ty], [llvm_v8f64_ty, llvm_v8f64_ty,
                             llvm_i32_ty, llvm_v8i1_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<2>>,
                             ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_mask_cmp_ps_256 :
      DefaultAttrsIntrinsic<[llvm_v8i1_ty], [llvm_v8f32_ty, llvm_v8f32_ty,
                             llvm_i32_ty, llvm_v8i1_ty],
                            [IntrNoMem, ImmArg<ArgIndex<2>>]>;
  def int_x86_avx512_mask_cmp_pd_256 :
      DefaultAttrsIntrinsic<[llvm_v4i1_ty], [llvm_v4f64_ty, llvm_v4f64_ty,
                             llvm_i32_ty, llvm_v4i1_ty],
                            [IntrNoMem, ImmArg<ArgIndex<2>>]>;
  def int_x86_avx512_mask_cmp_ps_128 :
      DefaultAttrsIntrinsic<[llvm_v4i1_ty], [llvm_v4f32_ty, llvm_v4f32_ty,
                             llvm_i32_ty, llvm_v4i1_ty],
                            [IntrNoMem, ImmArg<ArgIndex<2>>]>;
  def int_x86_avx512_mask_cmp_pd_128 :
      DefaultAttrsIntrinsic<[llvm_v2i1_ty], [llvm_v2f64_ty, llvm_v2f64_ty,
                             llvm_i32_ty, llvm_v2i1_ty],
                            [IntrNoMem, ImmArg<ArgIndex<2>>]>;

  def int_x86_avx512_mask_cmp_ss :
      ClangBuiltin<"__builtin_ia32_cmpss_mask">,
      DefaultAttrsIntrinsic<[llvm_i8_ty], [llvm_v4f32_ty, llvm_v4f32_ty,
                             llvm_i32_ty, llvm_i8_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<2>>,
                             ImmArg<ArgIndex<4>>]>;
  def int_x86_avx512_mask_cmp_sd :
      ClangBuiltin<"__builtin_ia32_cmpsd_mask">,
      DefaultAttrsIntrinsic<[llvm_i8_ty], [llvm_v2f64_ty, llvm_v2f64_ty,
                             llvm_i32_ty, llvm_i8_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<2>>,
                             ImmArg<ArgIndex<4>>]>;
}

//===----------------------------------------------------------------------===//
// AVX10.2 intrinsics
let TargetPrefix = "x86" in {
  // VNNI FP16
  def int_x86_avx10_vdpphps_128 :
      ClangBuiltin<"__builtin_ia32_vdpphps128">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty],
                            [llvm_v4f32_ty, llvm_v8f16_ty, llvm_v8f16_ty],
                            [IntrNoMem]>;
  def int_x86_avx10_vdpphps_256 :
      ClangBuiltin<"__builtin_ia32_vdpphps256">,
      DefaultAttrsIntrinsic<[llvm_v8f32_ty],
                            [llvm_v8f32_ty, llvm_v16f16_ty, llvm_v16f16_ty],
                            [IntrNoMem]>;
  def int_x86_avx10_vdpphps_512 :
      ClangBuiltin<"__builtin_ia32_vdpphps512">,
      DefaultAttrsIntrinsic<[llvm_v16f32_ty],
                            [llvm_v16f32_ty, llvm_v32f16_ty, llvm_v32f16_ty],
                            [IntrNoMem]>;
  // VNNI INT8
  def int_x86_avx10_vpdpbssd_512 :
      ClangBuiltin<"__builtin_ia32_vpdpbssd512">,
      DefaultAttrsIntrinsic<[llvm_v16i32_ty],
                            [llvm_v16i32_ty, llvm_v64i8_ty, llvm_v64i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx10_vpdpbssds_512 :
      ClangBuiltin<"__builtin_ia32_vpdpbssds512">,
      DefaultAttrsIntrinsic<[llvm_v16i32_ty],
                            [llvm_v16i32_ty, llvm_v64i8_ty, llvm_v64i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx10_vpdpbsud_512 :
      ClangBuiltin<"__builtin_ia32_vpdpbsud512">,
      DefaultAttrsIntrinsic<[llvm_v16i32_ty],
                            [llvm_v16i32_ty, llvm_v64i8_ty, llvm_v64i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx10_vpdpbsuds_512 :
      ClangBuiltin<"__builtin_ia32_vpdpbsuds512">,
      DefaultAttrsIntrinsic<[llvm_v16i32_ty],
                            [llvm_v16i32_ty, llvm_v64i8_ty, llvm_v64i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx10_vpdpbuud_512 :
      ClangBuiltin<"__builtin_ia32_vpdpbuud512">,
      DefaultAttrsIntrinsic<[llvm_v16i32_ty],
                            [llvm_v16i32_ty, llvm_v64i8_ty, llvm_v64i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx10_vpdpbuuds_512 :
      ClangBuiltin<"__builtin_ia32_vpdpbuuds512">,
      DefaultAttrsIntrinsic<[llvm_v16i32_ty],
                            [llvm_v16i32_ty, llvm_v64i8_ty, llvm_v64i8_ty],
                            [IntrNoMem]>;
  // VNNI INT16
  def int_x86_avx10_vpdpwsud_512 :
      ClangBuiltin<"__builtin_ia32_vpdpwsud512">,
      DefaultAttrsIntrinsic<[llvm_v16i32_ty],
                            [llvm_v16i32_ty, llvm_v32i16_ty, llvm_v32i16_ty],
                            [IntrNoMem]>;
  def int_x86_avx10_vpdpwsuds_512 :
      ClangBuiltin<"__builtin_ia32_vpdpwsuds512">,
      DefaultAttrsIntrinsic<[llvm_v16i32_ty],
                            [llvm_v16i32_ty, llvm_v32i16_ty, llvm_v32i16_ty],
                            [IntrNoMem]>;
  def int_x86_avx10_vpdpwusd_512 :
      ClangBuiltin<"__builtin_ia32_vpdpwusd512">,
      DefaultAttrsIntrinsic<[llvm_v16i32_ty],
                            [llvm_v16i32_ty, llvm_v32i16_ty, llvm_v32i16_ty],
                            [IntrNoMem]>;
  def int_x86_avx10_vpdpwusds_512 :
      ClangBuiltin<"__builtin_ia32_vpdpwusds512">,
      DefaultAttrsIntrinsic<[llvm_v16i32_ty],
                            [llvm_v16i32_ty, llvm_v32i16_ty, llvm_v32i16_ty],
                            [IntrNoMem]>;
  def int_x86_avx10_vpdpwuud_512 :
      ClangBuiltin<"__builtin_ia32_vpdpwuud512">,
      DefaultAttrsIntrinsic<[llvm_v16i32_ty],
                            [llvm_v16i32_ty, llvm_v32i16_ty, llvm_v32i16_ty],
                            [IntrNoMem]>;
  def int_x86_avx10_vpdpwuuds_512 :
      ClangBuiltin<"__builtin_ia32_vpdpwuuds512">,
      DefaultAttrsIntrinsic<[llvm_v16i32_ty],
                            [llvm_v16i32_ty, llvm_v32i16_ty, llvm_v32i16_ty],
                            [IntrNoMem]>;

  // VMPSADBW
  def int_x86_avx10_vmpsadbw_512 :
      ClangBuiltin<"__builtin_ia32_mpsadbw512">,
      DefaultAttrsIntrinsic<[llvm_v32i16_ty],
                            [llvm_v64i8_ty, llvm_v64i8_ty, llvm_i8_ty],
                            [IntrNoMem, ImmArg<ArgIndex<2>>]>;

  // YMM Rounding
  def int_x86_avx10_vaddpd256 :
      ClangBuiltin<"__builtin_ia32_vaddpd256_round">,
      DefaultAttrsIntrinsic<[llvm_v4f64_ty],
                            [llvm_v4f64_ty, llvm_v4f64_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<2>>]>;
  def int_x86_avx10_vaddph256 :
      ClangBuiltin<"__builtin_ia32_vaddph256_round">,
      DefaultAttrsIntrinsic<[llvm_v16f16_ty],
                            [llvm_v16f16_ty, llvm_v16f16_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<2>>]>;
  def int_x86_avx10_vaddps256 :
      ClangBuiltin<"__builtin_ia32_vaddps256_round">,
      DefaultAttrsIntrinsic<[llvm_v8f32_ty],
                            [llvm_v8f32_ty, llvm_v8f32_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<2>>]>;
}

// conversion with saturation
let TargetPrefix = "x86" in {
  def int_x86_avx10_vcvttss2sis : ClangBuiltin<"__builtin_ia32_vcvttss2sis32">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v4f32_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx10_vcvttss2sis64 : ClangBuiltin<"__builtin_ia32_vcvttss2sis64">,
      DefaultAttrsIntrinsic<[llvm_i64_ty], [llvm_v4f32_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx10_vcvttss2usis : ClangBuiltin<"__builtin_ia32_vcvttss2usis32">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v4f32_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx10_vcvttss2usis64 : ClangBuiltin<"__builtin_ia32_vcvttss2usis64">,
      DefaultAttrsIntrinsic<[llvm_i64_ty], [llvm_v4f32_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx10_vcvttsd2sis : ClangBuiltin<"__builtin_ia32_vcvttsd2sis32">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v2f64_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx10_vcvttsd2sis64 : ClangBuiltin<"__builtin_ia32_vcvttsd2sis64">,
      DefaultAttrsIntrinsic<[llvm_i64_ty], [llvm_v2f64_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx10_vcvttsd2usis : ClangBuiltin<"__builtin_ia32_vcvttsd2usis32">,
      DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v2f64_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx10_vcvttsd2usis64 : ClangBuiltin<"__builtin_ia32_vcvttsd2usis64">,
      DefaultAttrsIntrinsic<[llvm_i64_ty], [llvm_v2f64_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<1>>]>;
  def int_x86_avx10_mask_vcvttpd2dqs_128 : ClangBuiltin<"__builtin_ia32_vcvttpd2dqs128_mask">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v2f64_ty, llvm_v4i32_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx10_mask_vcvttpd2dqs_256: ClangBuiltin<"__builtin_ia32_vcvttpd2dqs256_mask">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v4f64_ty, llvm_v4i32_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx10_mask_vcvttpd2dqs_round_512 : ClangBuiltin<"__builtin_ia32_vcvttpd2dqs512_round_mask">,
      DefaultAttrsIntrinsic<[llvm_v8i32_ty], [llvm_v8f64_ty, llvm_v8i32_ty, llvm_i8_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<3>>]>;
  def int_x86_avx10_mask_vcvttpd2udqs_128 : ClangBuiltin<"__builtin_ia32_vcvttpd2udqs128_mask">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v2f64_ty,llvm_v4i32_ty, llvm_i8_ty],
                                        [IntrNoMem]>;
  def int_x86_avx10_mask_vcvttpd2udqs_256: ClangBuiltin<"__builtin_ia32_vcvttpd2udqs256_mask">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v4f64_ty, llvm_v4i32_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx10_mask_vcvttpd2udqs_round_512 : ClangBuiltin<"__builtin_ia32_vcvttpd2udqs512_round_mask">,
      DefaultAttrsIntrinsic<[llvm_v8i32_ty], [llvm_v8f64_ty, llvm_v8i32_ty, llvm_i8_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<3>>]>;
  def int_x86_avx10_mask_vcvttpd2qqs_128 : ClangBuiltin<"__builtin_ia32_vcvttpd2qqs128_mask">,
      DefaultAttrsIntrinsic<[llvm_v2i64_ty], [llvm_v2f64_ty,llvm_v2i64_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx10_mask_vcvttpd2qqs_256: ClangBuiltin<"__builtin_ia32_vcvttpd2qqs256_mask">,
      DefaultAttrsIntrinsic<[llvm_v4i64_ty], [llvm_v4f64_ty, llvm_v4i64_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx10_mask_vcvttpd2qqs_round_512 : ClangBuiltin<"__builtin_ia32_vcvttpd2qqs512_round_mask">,
      DefaultAttrsIntrinsic<[llvm_v8i64_ty], [llvm_v8f64_ty, llvm_v8i64_ty, llvm_i8_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<3>>]>;
  def int_x86_avx10_mask_vcvttpd2uqqs_128 : ClangBuiltin<"__builtin_ia32_vcvttpd2uqqs128_mask">,
      DefaultAttrsIntrinsic<[llvm_v2i64_ty], [llvm_v2f64_ty,llvm_v2i64_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx10_mask_vcvttpd2uqqs_256: ClangBuiltin<"__builtin_ia32_vcvttpd2uqqs256_mask">,
      DefaultAttrsIntrinsic<[llvm_v4i64_ty], [llvm_v4f64_ty, llvm_v4i64_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx10_mask_vcvttpd2uqqs_round_512 : ClangBuiltin<"__builtin_ia32_vcvttpd2uqqs512_round_mask">,
      DefaultAttrsIntrinsic<[llvm_v8i64_ty], [llvm_v8f64_ty, llvm_v8i64_ty, llvm_i8_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<3>>]>;
  def int_x86_avx10_mask_vcvttps2dqs_128 : ClangBuiltin<"__builtin_ia32_vcvttps2dqs128_mask">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v4f32_ty, llvm_v4i32_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx10_mask_vcvttps2dqs_256: ClangBuiltin<"__builtin_ia32_vcvttps2dqs256_mask">,
      DefaultAttrsIntrinsic<[llvm_v8i32_ty], [llvm_v8f32_ty, llvm_v8i32_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx10_mask_vcvttps2dqs_round_512 : ClangBuiltin<"__builtin_ia32_vcvttps2dqs512_round_mask">,
      DefaultAttrsIntrinsic<[llvm_v16i32_ty], [llvm_v16f32_ty, llvm_v16i32_ty, llvm_i16_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<3>>]>;
  def int_x86_avx10_mask_vcvttps2udqs_128 : ClangBuiltin<"__builtin_ia32_vcvttps2udqs128_mask">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v4f32_ty, llvm_v4i32_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx10_mask_vcvttps2udqs_256: ClangBuiltin<"__builtin_ia32_vcvttps2udqs256_mask">,
      DefaultAttrsIntrinsic<[llvm_v8i32_ty], [llvm_v8f32_ty, llvm_v8i32_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx10_mask_vcvttps2udqs_round_512 : ClangBuiltin<"__builtin_ia32_vcvttps2udqs512_round_mask">,
      DefaultAttrsIntrinsic<[llvm_v16i32_ty], [llvm_v16f32_ty, llvm_v16i32_ty, llvm_i16_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<3>>]>;
  def int_x86_avx10_mask_vcvttps2qqs_128 : ClangBuiltin<"__builtin_ia32_vcvttps2qqs128_mask">,
      DefaultAttrsIntrinsic<[llvm_v2i64_ty], [llvm_v4f32_ty, llvm_v2i64_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx10_mask_vcvttps2qqs_256: ClangBuiltin<"__builtin_ia32_vcvttps2qqs256_mask">,
      DefaultAttrsIntrinsic<[llvm_v4i64_ty], [llvm_v4f32_ty, llvm_v4i64_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx10_mask_vcvttps2qqs_round_512 : ClangBuiltin<"__builtin_ia32_vcvttps2qqs512_round_mask">,
      DefaultAttrsIntrinsic<[llvm_v8i64_ty], [llvm_v8f32_ty, llvm_v8i64_ty, llvm_i8_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<3>>]>;
  def int_x86_avx10_mask_vcvttps2uqqs_128 : ClangBuiltin<"__builtin_ia32_vcvttps2uqqs128_mask">,
      DefaultAttrsIntrinsic<[llvm_v2i64_ty], [llvm_v4f32_ty,llvm_v2i64_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx10_mask_vcvttps2uqqs_256: ClangBuiltin<"__builtin_ia32_vcvttps2uqqs256_mask">,
      DefaultAttrsIntrinsic<[llvm_v4i64_ty], [llvm_v4f32_ty, llvm_v4i64_ty, llvm_i8_ty],
                            [IntrNoMem]>;
  def int_x86_avx10_mask_vcvttps2uqqs_round_512 : ClangBuiltin<"__builtin_ia32_vcvttps2uqqs512_round_mask">,
      DefaultAttrsIntrinsic<[llvm_v8i64_ty], [llvm_v8f32_ty, llvm_v8i64_ty, llvm_i8_ty, llvm_i32_ty],
                            [IntrNoMem, ImmArg<ArgIndex<3>>]>;
}

//===----------------------------------------------------------------------===//
// SHA intrinsics
let TargetPrefix = "x86" in {
  def int_x86_sha1rnds4 : ClangBuiltin<"__builtin_ia32_sha1rnds4">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v4i32_ty, llvm_v4i32_ty,
                             llvm_i8_ty], [IntrNoMem, ImmArg<ArgIndex<2>>]>;
  def int_x86_sha1nexte : ClangBuiltin<"__builtin_ia32_sha1nexte">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v4i32_ty, llvm_v4i32_ty],
                            [IntrNoMem]>;
  def int_x86_sha1msg1 : ClangBuiltin<"__builtin_ia32_sha1msg1">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v4i32_ty, llvm_v4i32_ty],
                            [IntrNoMem]>;
  def int_x86_sha1msg2 : ClangBuiltin<"__builtin_ia32_sha1msg2">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v4i32_ty, llvm_v4i32_ty],
                            [IntrNoMem]>;
  def int_x86_sha256rnds2 : ClangBuiltin<"__builtin_ia32_sha256rnds2">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v4i32_ty, llvm_v4i32_ty,
                             llvm_v4i32_ty], [IntrNoMem]>;
  def int_x86_sha256msg1 : ClangBuiltin<"__builtin_ia32_sha256msg1">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v4i32_ty, llvm_v4i32_ty],
                            [IntrNoMem]>;
  def int_x86_sha256msg2 : ClangBuiltin<"__builtin_ia32_sha256msg2">,
      DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v4i32_ty, llvm_v4i32_ty],
                            [IntrNoMem]>;
}

//===----------------------------------------------------------------------===//
// SHA512 intrinsics
let TargetPrefix = "x86" in {
def int_x86_vsha512msg1 : ClangBuiltin<"__builtin_ia32_vsha512msg1">,
    DefaultAttrsIntrinsic<[llvm_v4i64_ty], [llvm_v4i64_ty, llvm_v2i64_ty],
                          [IntrNoMem]>;
def int_x86_vsha512msg2 : ClangBuiltin<"__builtin_ia32_vsha512msg2">,
    DefaultAttrsIntrinsic<[llvm_v4i64_ty], [llvm_v4i64_ty, llvm_v4i64_ty],
                          [IntrNoMem]>;
def int_x86_vsha512rnds2 : ClangBuiltin<"__builtin_ia32_vsha512rnds2">,
    DefaultAttrsIntrinsic<[llvm_v4i64_ty], [llvm_v4i64_ty, llvm_v4i64_ty, llvm_v2i64_ty],
                          [IntrNoMem]>;
}

//===----------------------------------------------------------------------===//
// Thread synchronization ops with timer.
let TargetPrefix = "x86" in {
  def int_x86_monitorx
      : ClangBuiltin<"__builtin_ia32_monitorx">,
        Intrinsic<[], [ llvm_ptr_ty, llvm_i32_ty, llvm_i32_ty ], []>;
  def int_x86_mwaitx
      : ClangBuiltin<"__builtin_ia32_mwaitx">,
        Intrinsic<[], [ llvm_i32_ty, llvm_i32_ty, llvm_i32_ty ], []>;
}

//===----------------------------------------------------------------------===//
// Cache-line zero
let TargetPrefix = "x86" in {
  def int_x86_clzero : ClangBuiltin<"__builtin_ia32_clzero">,
      Intrinsic<[], [llvm_ptr_ty], []>;
}

//===----------------------------------------------------------------------===//
// Cache write back intrinsics

let TargetPrefix = "x86" in {
  // Write back and invalidate
  def int_x86_wbinvd : ClangBuiltin<"__builtin_ia32_wbinvd">,
      Intrinsic<[], [], []>;

  // Write back no-invalidate
  def int_x86_wbnoinvd : ClangBuiltin<"__builtin_ia32_wbnoinvd">,
      Intrinsic<[], [], []>;
}

//===----------------------------------------------------------------------===//
// Cache-line demote

let TargetPrefix = "x86" in {
  def int_x86_cldemote : ClangBuiltin<"__builtin_ia32_cldemote">,
      Intrinsic<[], [llvm_ptr_ty], []>;
}

//===----------------------------------------------------------------------===//
// Wait and pause enhancements
let TargetPrefix = "x86" in {
  def int_x86_umonitor : ClangBuiltin<"__builtin_ia32_umonitor">,
              Intrinsic<[], [llvm_ptr_ty], []>;
  def int_x86_umwait : ClangBuiltin<"__builtin_ia32_umwait">,
              Intrinsic<[llvm_i8_ty], [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty], []>;
  def int_x86_tpause : ClangBuiltin<"__builtin_ia32_tpause">,
              Intrinsic<[llvm_i8_ty], [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty], []>;
}

//===----------------------------------------------------------------------===//
// Direct Move Instructions

let TargetPrefix = "x86" in {
  def int_x86_directstore32 : ClangBuiltin<"__builtin_ia32_directstore_u32">,
      Intrinsic<[], [llvm_ptr_ty, llvm_i32_ty], []>;
  def int_x86_directstore64 : ClangBuiltin<"__builtin_ia32_directstore_u64">,
      Intrinsic<[], [llvm_ptr_ty, llvm_i64_ty], []>;
  def int_x86_movdir64b : ClangBuiltin<"__builtin_ia32_movdir64b">,
      Intrinsic<[], [llvm_ptr_ty, llvm_ptr_ty], []>;
}

//===----------------------------------------------------------------------===//
// PTWrite - Write data to processor trace pocket

let TargetPrefix = "x86" in {
  def int_x86_ptwrite32 : ClangBuiltin<"__builtin_ia32_ptwrite32">,
              Intrinsic<[], [llvm_i32_ty], []>;
  def int_x86_ptwrite64 : ClangBuiltin<"__builtin_ia32_ptwrite64">,
              Intrinsic<[], [llvm_i64_ty], []>;
}

//===----------------------------------------------------------------------===//
// INVPCID - Invalidate Process-Context Identifier

let TargetPrefix = "x86" in {
  def int_x86_invpcid : ClangBuiltin<"__builtin_ia32_invpcid">,
              Intrinsic<[], [llvm_i32_ty, llvm_ptr_ty], []>;
}

let TargetPrefix = "x86" in {
  def int_x86_avx512bf16_cvtne2ps2bf16_128:
      ClangBuiltin<"__builtin_ia32_cvtne2ps2bf16_128">,
      DefaultAttrsIntrinsic<[llvm_v8bf16_ty], [llvm_v4f32_ty, llvm_v4f32_ty],
                            [IntrNoMem]>;
  def int_x86_avx512bf16_cvtne2ps2bf16_256:
      ClangBuiltin<"__builtin_ia32_cvtne2ps2bf16_256">,
      DefaultAttrsIntrinsic<[llvm_v16bf16_ty], [llvm_v8f32_ty, llvm_v8f32_ty],
                            [IntrNoMem]>;
  def int_x86_avx512bf16_cvtne2ps2bf16_512:
      ClangBuiltin<"__builtin_ia32_cvtne2ps2bf16_512">,
      DefaultAttrsIntrinsic<[llvm_v32bf16_ty], [llvm_v16f32_ty, llvm_v16f32_ty],
                            [IntrNoMem]>;
  // Intrinsic must be masked due to it producing less than 128 bits of results.
  def int_x86_avx512bf16_mask_cvtneps2bf16_128:
      DefaultAttrsIntrinsic<[llvm_v8bf16_ty],
                            [llvm_v4f32_ty, llvm_v8bf16_ty, llvm_v4i1_ty],
                            [IntrNoMem]>;
  def int_x86_avx512bf16_cvtneps2bf16_256:
      ClangBuiltin<"__builtin_ia32_cvtneps2bf16_256">,
      DefaultAttrsIntrinsic<[llvm_v8bf16_ty], [llvm_v8f32_ty], [IntrNoMem]>;
  def int_x86_avx512bf16_cvtneps2bf16_512:
      ClangBuiltin<"__builtin_ia32_cvtneps2bf16_512">,
      DefaultAttrsIntrinsic<[llvm_v16bf16_ty], [llvm_v16f32_ty], [IntrNoMem]>;
  def int_x86_avx512bf16_dpbf16ps_128:
      ClangBuiltin<"__builtin_ia32_dpbf16ps_128">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty],
                            [llvm_v4f32_ty, llvm_v8bf16_ty, llvm_v8bf16_ty],
                            [IntrNoMem]>;
  def int_x86_avx512bf16_dpbf16ps_256:
      ClangBuiltin<"__builtin_ia32_dpbf16ps_256">,
      DefaultAttrsIntrinsic<[llvm_v8f32_ty],
                            [llvm_v8f32_ty, llvm_v16bf16_ty, llvm_v16bf16_ty],
                            [IntrNoMem]>;
  def int_x86_avx512bf16_dpbf16ps_512:
      ClangBuiltin<"__builtin_ia32_dpbf16ps_512">,
      DefaultAttrsIntrinsic<[llvm_v16f32_ty],
                            [llvm_v16f32_ty, llvm_v32bf16_ty, llvm_v32bf16_ty],
                            [IntrNoMem]>;
}

//===----------------------------------------------------------------------===//
// ENQCMD - Enqueue Stores Instructions

let TargetPrefix = "x86" in {
  def int_x86_enqcmd : ClangBuiltin<"__builtin_ia32_enqcmd">,
              Intrinsic<[llvm_i8_ty], [llvm_ptr_ty, llvm_ptr_ty], []>;
  def int_x86_enqcmds : ClangBuiltin<"__builtin_ia32_enqcmds">,
              Intrinsic<[llvm_i8_ty], [llvm_ptr_ty, llvm_ptr_ty], []>;
}

//===----------------------------------------------------------------------===//
// SERIALIZE - Serialize instruction fetch and execution

let TargetPrefix = "x86" in {
  def int_x86_serialize : ClangBuiltin<"__builtin_ia32_serialize">,
              Intrinsic<[], [], []>;
}

//===----------------------------------------------------------------------===//
// TSXLDTRK - TSX Suspend Load Address Tracking

let TargetPrefix = "x86" in {
  def int_x86_xsusldtrk : ClangBuiltin<"__builtin_ia32_xsusldtrk">,
              Intrinsic<[], [], []>;
  def int_x86_xresldtrk : ClangBuiltin<"__builtin_ia32_xresldtrk">,
              Intrinsic<[], [], []>;
}

//===----------------------------------------------------------------------===//
// Key Locker
let TargetPrefix = "x86" in {
  def int_x86_loadiwkey : ClangBuiltin<"__builtin_ia32_loadiwkey">,
      Intrinsic<[], [llvm_v2i64_ty, llvm_v2i64_ty, llvm_v2i64_ty, llvm_i32_ty],
                []>;
  def int_x86_encodekey128 :
      Intrinsic<[llvm_i32_ty, llvm_v2i64_ty, llvm_v2i64_ty,
                 llvm_v2i64_ty, llvm_v2i64_ty, llvm_v2i64_ty, llvm_v2i64_ty],
                [llvm_i32_ty, llvm_v2i64_ty], []>;
  def int_x86_encodekey256 :
      Intrinsic<[llvm_i32_ty, llvm_v2i64_ty, llvm_v2i64_ty, llvm_v2i64_ty,
                 llvm_v2i64_ty, llvm_v2i64_ty, llvm_v2i64_ty, llvm_v2i64_ty],
                [llvm_i32_ty, llvm_v2i64_ty, llvm_v2i64_ty], []>;
  def int_x86_aesenc128kl :
      Intrinsic<[llvm_i8_ty, llvm_v2i64_ty], [llvm_v2i64_ty, llvm_ptr_ty], []>;
  def int_x86_aesdec128kl :
      Intrinsic<[llvm_i8_ty, llvm_v2i64_ty], [llvm_v2i64_ty, llvm_ptr_ty], []>;
  def int_x86_aesenc256kl :
      Intrinsic<[llvm_i8_ty, llvm_v2i64_ty], [llvm_v2i64_ty, llvm_ptr_ty], []>;
  def int_x86_aesdec256kl :
      Intrinsic<[llvm_i8_ty, llvm_v2i64_ty], [llvm_v2i64_ty, llvm_ptr_ty], []>;
  def int_x86_aesencwide128kl :
      Intrinsic<[llvm_i8_ty, llvm_v2i64_ty, llvm_v2i64_ty,
                 llvm_v2i64_ty, llvm_v2i64_ty, llvm_v2i64_ty,
                 llvm_v2i64_ty, llvm_v2i64_ty, llvm_v2i64_ty],
                [llvm_ptr_ty, llvm_v2i64_ty, llvm_v2i64_ty,
                 llvm_v2i64_ty, llvm_v2i64_ty, llvm_v2i64_ty,
                 llvm_v2i64_ty, llvm_v2i64_ty, llvm_v2i64_ty], []>;
  def int_x86_aesdecwide128kl :
      Intrinsic<[llvm_i8_ty, llvm_v2i64_ty, llvm_v2i64_ty,
                 llvm_v2i64_ty, llvm_v2i64_ty, llvm_v2i64_ty,
                 llvm_v2i64_ty, llvm_v2i64_ty, llvm_v2i64_ty],
                [llvm_ptr_ty, llvm_v2i64_ty, llvm_v2i64_ty,
                 llvm_v2i64_ty, llvm_v2i64_ty, llvm_v2i64_ty,
                 llvm_v2i64_ty, llvm_v2i64_ty, llvm_v2i64_ty], []>;
  def int_x86_aesencwide256kl :
      Intrinsic<[llvm_i8_ty, llvm_v2i64_ty, llvm_v2i64_ty,
                 llvm_v2i64_ty, llvm_v2i64_ty, llvm_v2i64_ty,
                 llvm_v2i64_ty, llvm_v2i64_ty, llvm_v2i64_ty],
                [llvm_ptr_ty, llvm_v2i64_ty, llvm_v2i64_ty,
                 llvm_v2i64_ty, llvm_v2i64_ty, llvm_v2i64_ty,
                 llvm_v2i64_ty, llvm_v2i64_ty, llvm_v2i64_ty], []>;
  def int_x86_aesdecwide256kl :
      Intrinsic<[llvm_i8_ty, llvm_v2i64_ty, llvm_v2i64_ty,
                 llvm_v2i64_ty, llvm_v2i64_ty, llvm_v2i64_ty,
                 llvm_v2i64_ty, llvm_v2i64_ty, llvm_v2i64_ty],
                [llvm_ptr_ty, llvm_v2i64_ty, llvm_v2i64_ty,
                 llvm_v2i64_ty, llvm_v2i64_ty, llvm_v2i64_ty,
                 llvm_v2i64_ty, llvm_v2i64_ty, llvm_v2i64_ty], []>;
}

//===----------------------------------------------------------------------===//
// AMX - Intel AMX extensions

let TargetPrefix = "x86" in {
  // Explicit native offsets, address size, segment byte and encoding (0 VEX,
  // 1 EVEX). The physical bank and fault/restart state stay instruction-owned.
  def int_x86_ldtilecfg_address : Intrinsic<[], [llvm_i64_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_sttilecfg_address : Intrinsic<[], [llvm_i64_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_tileloadd64_address : Intrinsic<[], [llvm_i8_ty, llvm_i64_ty, llvm_i64_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<3>>, ImmArg<ArgIndex<4>>, ImmArg<ArgIndex<5>>]>;
  def int_x86_tileloaddt164_address : Intrinsic<[], [llvm_i8_ty, llvm_i64_ty, llvm_i64_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<3>>, ImmArg<ArgIndex<4>>, ImmArg<ArgIndex<5>>]>;
  def int_x86_tileloaddrs64_address : Intrinsic<[], [llvm_i8_ty, llvm_i64_ty, llvm_i64_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<3>>, ImmArg<ArgIndex<4>>, ImmArg<ArgIndex<5>>]>;
  def int_x86_tileloaddrst164_address : Intrinsic<[], [llvm_i8_ty, llvm_i64_ty, llvm_i64_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<3>>, ImmArg<ArgIndex<4>>, ImmArg<ArgIndex<5>>]>;
  def int_x86_tilestored64_address : Intrinsic<[], [llvm_i8_ty, llvm_i64_ty, llvm_i64_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<3>>, ImmArg<ArgIndex<4>>, ImmArg<ArgIndex<5>>]>;
  def int_x86_tcvtrowd2ps_reg : Intrinsic<[llvm_v16f32_ty],
      [llvm_i8_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_tcvtrowps2bf16h_reg : Intrinsic<[llvm_v32bf16_ty],
      [llvm_i8_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_tcvtrowps2bf16l_reg : Intrinsic<[llvm_v32bf16_ty],
      [llvm_i8_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_tcvtrowps2phh_reg : Intrinsic<[llvm_v32f16_ty],
      [llvm_i8_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_tcvtrowps2phl_reg : Intrinsic<[llvm_v32f16_ty],
      [llvm_i8_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_tilemovrow_reg : Intrinsic<[llvm_v16i32_ty],
      [llvm_i8_ty, llvm_i32_ty, llvm_i32_ty],
      [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_ldtilecfg : ClangBuiltin<"__builtin_ia32_tile_loadconfig">,
              Intrinsic<[], [llvm_ptr_ty], []>;
  def int_x86_sttilecfg : ClangBuiltin<"__builtin_ia32_tile_storeconfig">,
              Intrinsic<[], [llvm_ptr_ty], []>;
  def int_x86_tilerelease : ClangBuiltin<"__builtin_ia32_tilerelease">,
              Intrinsic<[], [], []>;
  def int_x86_tilezero : ClangBuiltin<"__builtin_ia32_tilezero">,
              Intrinsic<[], [llvm_i8_ty], [ImmArg<ArgIndex<0>>]>;
  def int_x86_tileloadd64 : ClangBuiltin<"__builtin_ia32_tileloadd64">,
              Intrinsic<[], [llvm_i8_ty, llvm_ptr_ty, llvm_i64_ty],
                        [ImmArg<ArgIndex<0>>]>;
  def int_x86_tileloaddt164 : ClangBuiltin<"__builtin_ia32_tileloaddt164">,
              Intrinsic<[], [llvm_i8_ty, llvm_ptr_ty, llvm_i64_ty],
                        [ImmArg<ArgIndex<0>>]>;
  def int_x86_tilestored64 : ClangBuiltin<"__builtin_ia32_tilestored64">,
              Intrinsic<[], [llvm_i8_ty, llvm_ptr_ty, llvm_i64_ty],
                        [ImmArg<ArgIndex<0>>]>;
  def int_x86_tileloaddrs64 : ClangBuiltin<"__builtin_ia32_tileloaddrs64">,
              Intrinsic<[], [llvm_i8_ty, llvm_ptr_ty, llvm_i64_ty],
                        [ImmArg<ArgIndex<0>>]>;
  def int_x86_tileloaddrst164 : ClangBuiltin<"__builtin_ia32_tileloaddrst164">,
              Intrinsic<[], [llvm_i8_ty, llvm_ptr_ty, llvm_i64_ty],
                        [ImmArg<ArgIndex<0>>]>;
  def int_x86_tdpbssd : ClangBuiltin<"__builtin_ia32_tdpbssd">,
              Intrinsic<[], [llvm_i8_ty, llvm_i8_ty, llvm_i8_ty],
                        [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<1>>,
                         ImmArg<ArgIndex<2>>]>;
  def int_x86_tdpbsud : ClangBuiltin<"__builtin_ia32_tdpbsud">,
              Intrinsic<[], [llvm_i8_ty, llvm_i8_ty, llvm_i8_ty],
                        [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<1>>,
                         ImmArg<ArgIndex<2>>]>;
  def int_x86_tdpbusd : ClangBuiltin<"__builtin_ia32_tdpbusd">,
              Intrinsic<[], [llvm_i8_ty, llvm_i8_ty, llvm_i8_ty],
                        [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<1>>,
                         ImmArg<ArgIndex<2>>]>;
  def int_x86_tdpbuud : ClangBuiltin<"__builtin_ia32_tdpbuud">,
              Intrinsic<[], [llvm_i8_ty, llvm_i8_ty, llvm_i8_ty],
                        [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<1>>,
                         ImmArg<ArgIndex<2>>]>;
  def int_x86_tdpbf16ps : ClangBuiltin<"__builtin_ia32_tdpbf16ps">,
              Intrinsic<[], [llvm_i8_ty, llvm_i8_ty, llvm_i8_ty],
                        [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<1>>,
                         ImmArg<ArgIndex<2>>]>;
  // AMX-FP16 - Intel FP16 AMX extensions
  def int_x86_tdpfp16ps : ClangBuiltin<"__builtin_ia32_tdpfp16ps">,
              Intrinsic<[], [llvm_i8_ty, llvm_i8_ty, llvm_i8_ty],
                        [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<1>>,
                         ImmArg<ArgIndex<2>>]>;
  // AMX-COMPLEX
  def int_x86_tcmmimfp16ps : ClangBuiltin<"__builtin_ia32_tcmmimfp16ps">,
              Intrinsic<[], [llvm_i8_ty, llvm_i8_ty, llvm_i8_ty],
                        [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<1>>,
                         ImmArg<ArgIndex<2>>]>;
  def int_x86_tcmmrlfp16ps : ClangBuiltin<"__builtin_ia32_tcmmrlfp16ps">,
              Intrinsic<[], [llvm_i8_ty, llvm_i8_ty, llvm_i8_ty],
                        [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<1>>,
                         ImmArg<ArgIndex<2>>]>;

  // AMX-FP8
  def int_x86_tdpbf8ps : ClangBuiltin<"__builtin_ia32_tdpbf8ps">,
              Intrinsic<[], [llvm_i8_ty, llvm_i8_ty, llvm_i8_ty],
                        [ImmArg<ArgIndex<0>>,
                         ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_tdpbhf8ps : ClangBuiltin<"__builtin_ia32_tdpbhf8ps">,
              Intrinsic<[], [llvm_i8_ty, llvm_i8_ty, llvm_i8_ty],
                        [ImmArg<ArgIndex<0>>,
                         ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_tdphbf8ps : ClangBuiltin<"__builtin_ia32_tdphbf8ps">,
              Intrinsic<[], [llvm_i8_ty, llvm_i8_ty, llvm_i8_ty],
                        [ImmArg<ArgIndex<0>>,
                         ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;
  def int_x86_tdphf8ps : ClangBuiltin<"__builtin_ia32_tdphf8ps">,
              Intrinsic<[], [llvm_i8_ty, llvm_i8_ty, llvm_i8_ty],
                        [ImmArg<ArgIndex<0>>,
                        ImmArg<ArgIndex<1>>, ImmArg<ArgIndex<2>>]>;

  // AMX-AVX512
  def int_x86_tcvtrowd2ps : ClangBuiltin<"__builtin_ia32_tcvtrowd2ps">,
              Intrinsic<[llvm_v16f32_ty], [llvm_i8_ty, llvm_i32_ty],
                        [ImmArg<ArgIndex<0>>]>;
  def int_x86_tcvtrowps2bf16h : ClangBuiltin<"__builtin_ia32_tcvtrowps2bf16h">,
              Intrinsic<[llvm_v32bf16_ty], [llvm_i8_ty, llvm_i32_ty],
                        [ImmArg<ArgIndex<0>>]>;
  def int_x86_tcvtrowps2bf16l : ClangBuiltin<"__builtin_ia32_tcvtrowps2bf16l">,
              Intrinsic<[llvm_v32bf16_ty], [llvm_i8_ty, llvm_i32_ty],
                        [ImmArg<ArgIndex<0>>]>;
  def int_x86_tcvtrowps2phh : ClangBuiltin<"__builtin_ia32_tcvtrowps2phh">,
              Intrinsic<[llvm_v32f16_ty], [llvm_i8_ty, llvm_i32_ty],
                        [ImmArg<ArgIndex<0>>]>;
  def int_x86_tcvtrowps2phl : ClangBuiltin<"__builtin_ia32_tcvtrowps2phl">,
              Intrinsic<[llvm_v32f16_ty], [llvm_i8_ty, llvm_i32_ty],
                        [ImmArg<ArgIndex<0>>]>;
  def int_x86_tilemovrow : ClangBuiltin<"__builtin_ia32_tilemovrow">,
              Intrinsic<[llvm_v16i32_ty], [llvm_i8_ty, llvm_i32_ty],
                        [ImmArg<ArgIndex<0>>]>;
  def int_x86_tcvtrowd2psi : ClangBuiltin<"__builtin_ia32_tcvtrowd2psi">,
              Intrinsic<[llvm_v16f32_ty], [llvm_i8_ty, llvm_i32_ty],
                        [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<1>>]>;
  def int_x86_tcvtrowps2bf16hi : ClangBuiltin<"__builtin_ia32_tcvtrowps2bf16hi">,
              Intrinsic<[llvm_v32bf16_ty], [llvm_i8_ty, llvm_i32_ty],
                        [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<1>>]>;
  def int_x86_tcvtrowps2bf16li : ClangBuiltin<"__builtin_ia32_tcvtrowps2bf16li">,
              Intrinsic<[llvm_v32bf16_ty], [llvm_i8_ty, llvm_i32_ty],
                        [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<1>>]>;
  def int_x86_tcvtrowps2phhi : ClangBuiltin<"__builtin_ia32_tcvtrowps2phhi">,
              Intrinsic<[llvm_v32f16_ty], [llvm_i8_ty, llvm_i32_ty],
                        [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<1>>]>;
  def int_x86_tcvtrowps2phli : ClangBuiltin<"__builtin_ia32_tcvtrowps2phli">,
              Intrinsic<[llvm_v32f16_ty], [llvm_i8_ty, llvm_i32_ty],
                        [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<1>>]>;
  def int_x86_tilemovrowi : ClangBuiltin<"__builtin_ia32_tilemovrowi">,
              Intrinsic<[llvm_v16i32_ty], [llvm_i8_ty, llvm_i32_ty],
                        [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<1>>]>;

  // AMX - internal intrinsics
  def int_x86_ldtilecfg_internal :
              ClangBuiltin<"__builtin_ia32_tile_loadconfig_internal">,
              Intrinsic<[], [llvm_ptr_ty], []>;
  def int_x86_tileloadd64_internal :
              ClangBuiltin<"__builtin_ia32_tileloadd64_internal">,
              Intrinsic<[llvm_x86amx_ty],
                        [llvm_i16_ty, llvm_i16_ty, llvm_ptr_ty, llvm_i64_ty],
                        []>;
  def int_x86_tileloaddt164_internal :
              ClangBuiltin<"__builtin_ia32_tileloaddt164_internal">,
              Intrinsic<[llvm_x86amx_ty],
                        [llvm_i16_ty, llvm_i16_ty, llvm_ptr_ty, llvm_i64_ty],
                        []>;
  def int_x86_tileloaddrs64_internal :
              ClangBuiltin<"__builtin_ia32_tileloaddrs64_internal">,
              Intrinsic<[llvm_x86amx_ty],
                        [llvm_i16_ty, llvm_i16_ty, llvm_ptr_ty, llvm_i64_ty],
                        []>;
  def int_x86_tileloaddrst164_internal :
              ClangBuiltin<"__builtin_ia32_tileloaddrst164_internal">,
              Intrinsic<[llvm_x86amx_ty],
                        [llvm_i16_ty, llvm_i16_ty, llvm_ptr_ty, llvm_i64_ty],
                        []>;
  def int_x86_tdpbssd_internal :
              ClangBuiltin<"__builtin_ia32_tdpbssd_internal">,
              Intrinsic<[llvm_x86amx_ty],
                        [llvm_i16_ty, llvm_i16_ty, llvm_i16_ty,
                         llvm_x86amx_ty, llvm_x86amx_ty,
                         llvm_x86amx_ty], []>;
  def int_x86_tdpbsud_internal :
              ClangBuiltin<"__builtin_ia32_tdpbsud_internal">,
              Intrinsic<[llvm_x86amx_ty],
                        [llvm_i16_ty, llvm_i16_ty, llvm_i16_ty,
                         llvm_x86amx_ty, llvm_x86amx_ty,
                         llvm_x86amx_ty], []>;
  def int_x86_tdpbusd_internal :
              ClangBuiltin<"__builtin_ia32_tdpbusd_internal">,
              Intrinsic<[llvm_x86amx_ty],
                        [llvm_i16_ty, llvm_i16_ty, llvm_i16_ty,
                         llvm_x86amx_ty, llvm_x86amx_ty,
                         llvm_x86amx_ty], []>;
  def int_x86_tdpbuud_internal :
              ClangBuiltin<"__builtin_ia32_tdpbuud_internal">,
              Intrinsic<[llvm_x86amx_ty],
                        [llvm_i16_ty, llvm_i16_ty, llvm_i16_ty,
                         llvm_x86amx_ty, llvm_x86amx_ty,
                         llvm_x86amx_ty], []>;
  def int_x86_tilestored64_internal :
              ClangBuiltin<"__builtin_ia32_tilestored64_internal">,
              Intrinsic<[], [llvm_i16_ty, llvm_i16_ty, llvm_ptr_ty,
                             llvm_i64_ty, llvm_x86amx_ty], []>;
  def int_x86_tilezero_internal :
              ClangBuiltin<"__builtin_ia32_tilezero_internal">,
              Intrinsic<[llvm_x86amx_ty], [llvm_i16_ty, llvm_i16_ty],
                        []>;
  def int_x86_tdpbf16ps_internal :
              ClangBuiltin<"__builtin_ia32_tdpbf16ps_internal">,
              Intrinsic<[llvm_x86amx_ty],
                        [llvm_i16_ty, llvm_i16_ty, llvm_i16_ty,
                         llvm_x86amx_ty, llvm_x86amx_ty,
                         llvm_x86amx_ty], []>;
  def int_x86_tdpfp16ps_internal :
              ClangBuiltin<"__builtin_ia32_tdpfp16ps_internal">,
              Intrinsic<[llvm_x86amx_ty],
                        [llvm_i16_ty, llvm_i16_ty, llvm_i16_ty,
                         llvm_x86amx_ty, llvm_x86amx_ty,
                         llvm_x86amx_ty], []>;
  // the vector size can be smaller than AMX register size (1024 bytes)
  def int_x86_cast_vector_to_tile:
      DefaultAttrsIntrinsic<[llvm_x86amx_ty], [llvm_anyvector_ty], [IntrNoMem]>;
  // the vector size can be smaller than AMX register size (1024 bytes)
  def int_x86_cast_tile_to_vector:
      DefaultAttrsIntrinsic<[llvm_anyvector_ty], [llvm_x86amx_ty], [IntrNoMem]>;

  def int_x86_tcmmimfp16ps_internal :
              ClangBuiltin<"__builtin_ia32_tcmmimfp16ps_internal">,
              Intrinsic<[llvm_x86amx_ty],
                        [llvm_i16_ty, llvm_i16_ty, llvm_i16_ty,
                         llvm_x86amx_ty, llvm_x86amx_ty,
                         llvm_x86amx_ty], []>;
  def int_x86_tcmmrlfp16ps_internal :
              ClangBuiltin<"__builtin_ia32_tcmmrlfp16ps_internal">,
              Intrinsic<[llvm_x86amx_ty],
                        [llvm_i16_ty, llvm_i16_ty, llvm_i16_ty,
                         llvm_x86amx_ty, llvm_x86amx_ty,
                         llvm_x86amx_ty], []>;

  def int_x86_tcvtrowd2ps_internal :
              ClangBuiltin<"__builtin_ia32_tcvtrowd2ps_internal">,
              Intrinsic<[llvm_v16f32_ty],
                        [llvm_i16_ty, llvm_i16_ty, llvm_x86amx_ty, llvm_i32_ty],
                        []>;
  def int_x86_tcvtrowps2bf16h_internal :
              ClangBuiltin<"__builtin_ia32_tcvtrowps2bf16h_internal">,
              Intrinsic<[llvm_v32bf16_ty],
                        [llvm_i16_ty, llvm_i16_ty, llvm_x86amx_ty, llvm_i32_ty],
                        []>;
  def int_x86_tcvtrowps2bf16l_internal :
              ClangBuiltin<"__builtin_ia32_tcvtrowps2bf16l_internal">,
              Intrinsic<[llvm_v32bf16_ty],
                        [llvm_i16_ty, llvm_i16_ty, llvm_x86amx_ty, llvm_i32_ty],
                        []>;
  def int_x86_tcvtrowps2phh_internal :
              ClangBuiltin<"__builtin_ia32_tcvtrowps2phh_internal">,
              Intrinsic<[llvm_v32f16_ty],
                        [llvm_i16_ty, llvm_i16_ty, llvm_x86amx_ty, llvm_i32_ty],
                        []>;
  def int_x86_tcvtrowps2phl_internal :
              ClangBuiltin<"__builtin_ia32_tcvtrowps2phl_internal">,
              Intrinsic<[llvm_v32f16_ty],
                        [llvm_i16_ty, llvm_i16_ty, llvm_x86amx_ty, llvm_i32_ty],
                        []>;
  def int_x86_tilemovrow_internal :
              ClangBuiltin<"__builtin_ia32_tilemovrow_internal">,
              Intrinsic<[llvm_v16i32_ty],
                        [llvm_i16_ty, llvm_i16_ty, llvm_x86amx_ty, llvm_i32_ty],
                        []>;

  def int_x86_tmmultf32ps : ClangBuiltin<"__builtin_ia32_tmmultf32ps">,
              Intrinsic<[], [llvm_i8_ty, llvm_i8_ty, llvm_i8_ty],
                        [ImmArg<ArgIndex<0>>, ImmArg<ArgIndex<1>>,
                         ImmArg<ArgIndex<2>>]>;
  def int_x86_tmmultf32ps_internal :
              ClangBuiltin<"__builtin_ia32_tmmultf32ps_internal">,
              Intrinsic<[llvm_x86amx_ty],
                        [llvm_i16_ty, llvm_i16_ty, llvm_i16_ty, llvm_x86amx_ty,
                         llvm_x86amx_ty, llvm_x86amx_ty], []>;

  def int_x86_tdpbf8ps_internal :
                ClangBuiltin<"__builtin_ia32_tdpbf8ps_internal">,
                Intrinsic<[llvm_x86amx_ty],
                          [llvm_i16_ty, llvm_i16_ty, llvm_i16_ty,
                           llvm_x86amx_ty, llvm_x86amx_ty, llvm_x86amx_ty],
                          []>;
  def int_x86_tdpbhf8ps_internal :
                ClangBuiltin<"__builtin_ia32_tdpbhf8ps_internal">,
                Intrinsic<[llvm_x86amx_ty],
                          [llvm_i16_ty, llvm_i16_ty, llvm_i16_ty,
                           llvm_x86amx_ty, llvm_x86amx_ty, llvm_x86amx_ty],
                          []>;
  def int_x86_tdphbf8ps_internal :
                ClangBuiltin<"__builtin_ia32_tdphbf8ps_internal">,
                Intrinsic<[llvm_x86amx_ty],
                          [llvm_i16_ty, llvm_i16_ty, llvm_i16_ty,
                           llvm_x86amx_ty, llvm_x86amx_ty, llvm_x86amx_ty],
                          []>;
  def int_x86_tdphf8ps_internal :
                ClangBuiltin<"__builtin_ia32_tdphf8ps_internal">,
                Intrinsic<[llvm_x86amx_ty],
                          [llvm_i16_ty, llvm_i16_ty, llvm_i16_ty,
                           llvm_x86amx_ty, llvm_x86amx_ty, llvm_x86amx_ty],
                          []>;
}

//===----------------------------------------------------------------------===//
let TargetPrefix = "x86" in {
// CMPCCXADD
def int_x86_cmpccxadd32
    : ClangBuiltin<"__builtin_ia32_cmpccxadd32">,
      Intrinsic<[llvm_i32_ty],
                [llvm_ptr_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
                [IntrArgMemOnly, ImmArg<ArgIndex<3>>]>;

def int_x86_cmpccxadd64
    : ClangBuiltin<"__builtin_ia32_cmpccxadd64">,
      Intrinsic<[llvm_i64_ty],
                [llvm_ptr_ty, llvm_i64_ty, llvm_i64_ty, llvm_i32_ty],
                [IntrArgMemOnly, ImmArg<ArgIndex<3>>]>;

// AVX-NE-CONVERT
def int_x86_vbcstnebf162ps128
    : ClangBuiltin<"__builtin_ia32_vbcstnebf162ps128">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty], [llvm_ptr_ty],
                            [IntrReadMem, IntrArgMemOnly]>;
def int_x86_vbcstnebf162ps256
    : ClangBuiltin<"__builtin_ia32_vbcstnebf162ps256">,
      DefaultAttrsIntrinsic<[llvm_v8f32_ty], [llvm_ptr_ty],
                            [IntrReadMem, IntrArgMemOnly]>;
def int_x86_vbcstnesh2ps128
    : ClangBuiltin<"__builtin_ia32_vbcstnesh2ps128">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty], [llvm_ptr_ty],
                            [IntrReadMem, IntrArgMemOnly]>;
def int_x86_vbcstnesh2ps256
    : ClangBuiltin<"__builtin_ia32_vbcstnesh2ps256">,
      DefaultAttrsIntrinsic<[llvm_v8f32_ty], [llvm_ptr_ty],
                            [IntrReadMem, IntrArgMemOnly]>;
def int_x86_vcvtneebf162ps128
    : ClangBuiltin<"__builtin_ia32_vcvtneebf162ps128">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty], [llvm_ptr_ty],
                            [IntrReadMem, IntrArgMemOnly]>;
def int_x86_vcvtneebf162ps256
    : ClangBuiltin<"__builtin_ia32_vcvtneebf162ps256">,
      DefaultAttrsIntrinsic<[llvm_v8f32_ty], [llvm_ptr_ty],
                            [IntrReadMem, IntrArgMemOnly]>;
def int_x86_vcvtneeph2ps128
    : ClangBuiltin<"__builtin_ia32_vcvtneeph2ps128">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty], [llvm_ptr_ty],
                            [IntrReadMem, IntrArgMemOnly]>;
def int_x86_vcvtneeph2ps256
    : ClangBuiltin<"__builtin_ia32_vcvtneeph2ps256">,
      DefaultAttrsIntrinsic<[llvm_v8f32_ty], [llvm_ptr_ty],
                            [IntrReadMem, IntrArgMemOnly]>;
def int_x86_vcvtneobf162ps128
    : ClangBuiltin<"__builtin_ia32_vcvtneobf162ps128">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty], [llvm_ptr_ty],
                            [IntrReadMem, IntrArgMemOnly]>;
def int_x86_vcvtneobf162ps256
    : ClangBuiltin<"__builtin_ia32_vcvtneobf162ps256">,
      DefaultAttrsIntrinsic<[llvm_v8f32_ty], [llvm_ptr_ty],
                            [IntrReadMem, IntrArgMemOnly]>;
def int_x86_vcvtneoph2ps128
    : ClangBuiltin<"__builtin_ia32_vcvtneoph2ps128">,
      DefaultAttrsIntrinsic<[llvm_v4f32_ty], [llvm_ptr_ty],
                            [IntrReadMem, IntrArgMemOnly]>;
def int_x86_vcvtneoph2ps256
    : ClangBuiltin<"__builtin_ia32_vcvtneoph2ps256">,
      DefaultAttrsIntrinsic<[llvm_v8f32_ty], [llvm_ptr_ty],
                            [IntrReadMem, IntrArgMemOnly]>;
def int_x86_vcvtneps2bf16128
    : ClangBuiltin<"__builtin_ia32_vcvtneps2bf16128">,
      DefaultAttrsIntrinsic<[llvm_v8bf16_ty], [llvm_v4f32_ty], [IntrNoMem]>;
def int_x86_vcvtneps2bf16256
    : ClangBuiltin<"__builtin_ia32_vcvtneps2bf16256">,
      DefaultAttrsIntrinsic<[llvm_v8bf16_ty], [llvm_v8f32_ty], [IntrNoMem]>;
}
//===----------------------------------------------------------------------===//
// SM3 intrinsics
let TargetPrefix = "x86" in {
  def int_x86_vsm3msg1
      : ClangBuiltin<"__builtin_ia32_vsm3msg1">,
        DefaultAttrsIntrinsic<[llvm_v4i32_ty],
        [llvm_v4i32_ty, llvm_v4i32_ty, llvm_v4i32_ty],
        [IntrNoMem]>;
  def int_x86_vsm3msg2
      : ClangBuiltin<"__builtin_ia32_vsm3msg2">,
        DefaultAttrsIntrinsic<[llvm_v4i32_ty],
        [llvm_v4i32_ty, llvm_v4i32_ty, llvm_v4i32_ty],
        [IntrNoMem]>;
  def int_x86_vsm3rnds2
      : ClangBuiltin<"__builtin_ia32_vsm3rnds2">,
        DefaultAttrsIntrinsic<[llvm_v4i32_ty],
        [llvm_v4i32_ty, llvm_v4i32_ty, llvm_v4i32_ty, llvm_i32_ty],
        [ImmArg<ArgIndex<3>>, IntrNoMem]>;
}
//===----------------------------------------------------------------------===//
// SM4 intrinsics
let TargetPrefix = "x86" in {
  def int_x86_vsm4key4128
      : ClangBuiltin<"__builtin_ia32_vsm4key4128">,
        DefaultAttrsIntrinsic<[llvm_v4i32_ty],
        [llvm_v4i32_ty, llvm_v4i32_ty],
        [IntrNoMem]>;
  def int_x86_vsm4key4256
      : ClangBuiltin<"__builtin_ia32_vsm4key4256">,
        DefaultAttrsIntrinsic<[llvm_v8i32_ty],
        [llvm_v8i32_ty, llvm_v8i32_ty],
        [IntrNoMem]>;
  def int_x86_vsm4key4512
      : ClangBuiltin<"__builtin_ia32_vsm4key4512">,
        DefaultAttrsIntrinsic<[llvm_v16i32_ty],
        [llvm_v16i32_ty, llvm_v16i32_ty],
        [IntrNoMem]>;
  def int_x86_vsm4rnds4128
      : ClangBuiltin<"__builtin_ia32_vsm4rnds4128">,
        DefaultAttrsIntrinsic<[llvm_v4i32_ty],
        [llvm_v4i32_ty, llvm_v4i32_ty],
        [IntrNoMem]>;
  def int_x86_vsm4rnds4256
      : ClangBuiltin<"__builtin_ia32_vsm4rnds4256">,
        DefaultAttrsIntrinsic<[llvm_v8i32_ty],
        [llvm_v8i32_ty, llvm_v8i32_ty],
        [IntrNoMem]>;
  def int_x86_vsm4rnds4512
      : ClangBuiltin<"__builtin_ia32_vsm4rnds4512">,
        DefaultAttrsIntrinsic<[llvm_v16i32_ty],
        [llvm_v16i32_ty, llvm_v16i32_ty],
        [IntrNoMem]>;
}
//===----------------------------------------------------------------------===//
// RAO-INT intrinsics

// Explicit APX encoding and native offset/segment controls. Unknown memory
// and synchronization effects retain faults, failed conditional writes, and
// ordering even when the result is unused. Address width is 32 or 64.
let TargetPrefix = "x86" in {
  def int_x86_aadd32_address :
      Intrinsic<[], [llvm_i64_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
                [ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_aadd64_address :
      Intrinsic<[], [llvm_i64_ty, llvm_i64_ty, llvm_i32_ty, llvm_i32_ty],
                [ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_aand32_address :
      Intrinsic<[], [llvm_i64_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
                [ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_aand64_address :
      Intrinsic<[], [llvm_i64_ty, llvm_i64_ty, llvm_i32_ty, llvm_i32_ty],
                [ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_aor32_address :
      Intrinsic<[], [llvm_i64_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
                [ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_aor64_address :
      Intrinsic<[], [llvm_i64_ty, llvm_i64_ty, llvm_i32_ty, llvm_i32_ty],
                [ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_axor32_address :
      Intrinsic<[], [llvm_i64_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
                [ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_axor64_address :
      Intrinsic<[], [llvm_i64_ty, llvm_i64_ty, llvm_i32_ty, llvm_i32_ty],
                [ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_cmpccxadd32_address :
      Intrinsic<[llvm_i32_ty],
                [llvm_i64_ty, llvm_i32_ty, llvm_i32_ty,
                 llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
                [ImmArg<ArgIndex<3>>, ImmArg<ArgIndex<4>>,
                 ImmArg<ArgIndex<5>>]>;
  def int_x86_cmpccxadd64_address :
      Intrinsic<[llvm_i64_ty],
                [llvm_i64_ty, llvm_i64_ty, llvm_i64_ty,
                 llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
                [ImmArg<ArgIndex<3>>, ImmArg<ArgIndex<4>>,
                 ImmArg<ArgIndex<5>>]>;
}

// Preserve legacy RAO and VEX CMPccXADD encoding, including under APX
// register allocation. The address32 APIs select i386 code mode.
let TargetPrefix = "x86" in {
  def int_x86_aadd32_legacy_address :
      Intrinsic<[], [llvm_i64_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
                [ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_aadd64_legacy_address :
      Intrinsic<[], [llvm_i64_ty, llvm_i64_ty, llvm_i32_ty, llvm_i32_ty],
                [ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_aand32_legacy_address :
      Intrinsic<[], [llvm_i64_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
                [ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_aand64_legacy_address :
      Intrinsic<[], [llvm_i64_ty, llvm_i64_ty, llvm_i32_ty, llvm_i32_ty],
                [ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_aor32_legacy_address :
      Intrinsic<[], [llvm_i64_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
                [ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_aor64_legacy_address :
      Intrinsic<[], [llvm_i64_ty, llvm_i64_ty, llvm_i32_ty, llvm_i32_ty],
                [ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_axor32_legacy_address :
      Intrinsic<[], [llvm_i64_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
                [ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_axor64_legacy_address :
      Intrinsic<[], [llvm_i64_ty, llvm_i64_ty, llvm_i32_ty, llvm_i32_ty],
                [ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_cmpccxadd32_legacy_address :
      Intrinsic<[llvm_i32_ty],
                [llvm_i64_ty, llvm_i32_ty, llvm_i32_ty,
                 llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
                [ImmArg<ArgIndex<3>>, ImmArg<ArgIndex<4>>,
                 ImmArg<ArgIndex<5>>]>;
  def int_x86_cmpccxadd64_legacy_address :
      Intrinsic<[llvm_i64_ty],
                [llvm_i64_ty, llvm_i64_ty, llvm_i64_ty,
                 llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
                [ImmArg<ArgIndex<3>>, ImmArg<ArgIndex<4>>,
                 ImmArg<ArgIndex<5>>]>;
  def int_x86_aadd32_legacy_address32 :
      Intrinsic<[], [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
                [ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_aand32_legacy_address32 :
      Intrinsic<[], [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
                [ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_aor32_legacy_address32 :
      Intrinsic<[], [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
                [ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
  def int_x86_axor32_legacy_address32 :
      Intrinsic<[], [llvm_i32_ty, llvm_i32_ty, llvm_i32_ty, llvm_i32_ty],
                [ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<3>>]>;
}

let TargetPrefix = "x86" in {
  def int_x86_aadd32
      : ClangBuiltin<"__builtin_ia32_aadd32">,
        Intrinsic<[], [llvm_ptr_ty, llvm_i32_ty], [IntrArgMemOnly]>;
  def int_x86_aadd64
      : ClangBuiltin<"__builtin_ia32_aadd64">,
        Intrinsic<[], [llvm_ptr_ty, llvm_i64_ty], [IntrArgMemOnly]>;
  def int_x86_aand32
      : ClangBuiltin<"__builtin_ia32_aand32">,
        Intrinsic<[], [llvm_ptr_ty, llvm_i32_ty], [IntrArgMemOnly]>;
  def int_x86_aand64
      : ClangBuiltin<"__builtin_ia32_aand64">,
        Intrinsic<[], [llvm_ptr_ty, llvm_i64_ty], [IntrArgMemOnly]>;
  def int_x86_aor32
      : ClangBuiltin<"__builtin_ia32_aor32">,
        Intrinsic<[], [llvm_ptr_ty, llvm_i32_ty], [IntrArgMemOnly]>;
  def int_x86_aor64
      : ClangBuiltin<"__builtin_ia32_aor64">,
        Intrinsic<[], [llvm_ptr_ty, llvm_i64_ty], [IntrArgMemOnly]>;
  def int_x86_axor32
      : ClangBuiltin<"__builtin_ia32_axor32">,
        Intrinsic<[], [llvm_ptr_ty, llvm_i32_ty], [IntrArgMemOnly]>;
  def int_x86_axor64
      : ClangBuiltin<"__builtin_ia32_axor64">,
        Intrinsic<[], [llvm_ptr_ty, llvm_i64_ty], [IntrArgMemOnly]>;
}

//===----------------------------------------------------------------------===//
// UINTR - User Level Interrupt

let TargetPrefix = "x86" in {
  def int_x86_clui : ClangBuiltin<"__builtin_ia32_clui">,
              Intrinsic<[], [], []>;
  def int_x86_stui : ClangBuiltin<"__builtin_ia32_stui">,
              Intrinsic<[], [], []>;
  def int_x86_testui : ClangBuiltin<"__builtin_ia32_testui">,
              Intrinsic<[llvm_i8_ty], [], []>;
  def int_x86_senduipi : ClangBuiltin<"__builtin_ia32_senduipi">,
              Intrinsic<[], [llvm_i64_ty], []>;
}

let TargetPrefix = "x86" in {
def int_x86_urdmsr : ClangBuiltin<"__builtin_ia32_urdmsr">,
        Intrinsic<[llvm_i64_ty], [llvm_i64_ty],
                  [IntrInaccessibleMemOnly]>;
def int_x86_uwrmsr : ClangBuiltin<"__builtin_ia32_uwrmsr">,
        Intrinsic<[], [llvm_i64_ty, llvm_i64_ty],
                  [IntrInaccessibleMemOnly]>;
}

//===----------------------------------------------------------------------===//
let TargetPrefix = "x86" in {
  def int_x86_avx512fp16_add_ph_512
      : ClangBuiltin<"__builtin_ia32_addph512">,
        DefaultAttrsIntrinsic<[ llvm_v32f16_ty ],
                              [ llvm_v32f16_ty, llvm_v32f16_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<2>> ]>;
  def int_x86_avx512fp16_sub_ph_512
      : ClangBuiltin<"__builtin_ia32_subph512">,
        DefaultAttrsIntrinsic<[ llvm_v32f16_ty ],
                              [ llvm_v32f16_ty, llvm_v32f16_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<2>> ]>;
  def int_x86_avx512fp16_mul_ph_512
      : ClangBuiltin<"__builtin_ia32_mulph512">,
        DefaultAttrsIntrinsic<[ llvm_v32f16_ty ],
                              [ llvm_v32f16_ty, llvm_v32f16_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<2>> ]>;
  def int_x86_avx512fp16_div_ph_512
      : ClangBuiltin<"__builtin_ia32_divph512">,
        DefaultAttrsIntrinsic<[ llvm_v32f16_ty ],
                              [ llvm_v32f16_ty, llvm_v32f16_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<2>> ]>;
  def int_x86_avx512fp16_max_ph_128
      : ClangBuiltin<"__builtin_ia32_maxph128">,
        DefaultAttrsIntrinsic<[ llvm_v8f16_ty ],
                              [ llvm_v8f16_ty, llvm_v8f16_ty ], [ IntrNoMem ]>;
  def int_x86_avx512fp16_max_ph_256
      : ClangBuiltin<"__builtin_ia32_maxph256">,
        DefaultAttrsIntrinsic<[ llvm_v16f16_ty ],
                              [ llvm_v16f16_ty, llvm_v16f16_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_max_ph_512
      : ClangBuiltin<"__builtin_ia32_maxph512">,
        DefaultAttrsIntrinsic<[ llvm_v32f16_ty ],
                              [ llvm_v32f16_ty, llvm_v32f16_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<2>> ]>;
  def int_x86_avx512fp16_min_ph_128
      : ClangBuiltin<"__builtin_ia32_minph128">,
        DefaultAttrsIntrinsic<[ llvm_v8f16_ty ],
                              [ llvm_v8f16_ty, llvm_v8f16_ty ], [ IntrNoMem ]>;
  def int_x86_avx512fp16_min_ph_256
      : ClangBuiltin<"__builtin_ia32_minph256">,
        DefaultAttrsIntrinsic<[ llvm_v16f16_ty ],
                              [ llvm_v16f16_ty, llvm_v16f16_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_min_ph_512
      : ClangBuiltin<"__builtin_ia32_minph512">,
        DefaultAttrsIntrinsic<[ llvm_v32f16_ty ],
                              [ llvm_v32f16_ty, llvm_v32f16_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<2>> ]>;

  def int_x86_avx512fp16_mask_cmp_ph_512
      : DefaultAttrsIntrinsic<[ llvm_v32i1_ty ],
                              [ llvm_v32f16_ty, llvm_v32f16_ty, llvm_i32_ty,
                                llvm_v32i1_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<4>> ]>;
  def int_x86_avx512fp16_mask_cmp_ph_256
      : DefaultAttrsIntrinsic<[ llvm_v16i1_ty ],
                              [ llvm_v16f16_ty, llvm_v16f16_ty, llvm_i32_ty,
                                llvm_v16i1_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<2>> ]>;
  def int_x86_avx512fp16_mask_cmp_ph_128
      : DefaultAttrsIntrinsic<[ llvm_v8i1_ty ],
                              [ llvm_v8f16_ty, llvm_v8f16_ty, llvm_i32_ty,
                                llvm_v8i1_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<2>> ]>;

  def int_x86_avx512fp16_mask_add_sh_round
      : ClangBuiltin<"__builtin_ia32_addsh_round_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8f16_ty ],
                              [ llvm_v8f16_ty, llvm_v8f16_ty, llvm_v8f16_ty,
                                llvm_i8_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<4>> ]>;
  def int_x86_avx512fp16_mask_sub_sh_round
      : ClangBuiltin<"__builtin_ia32_subsh_round_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8f16_ty ],
                              [ llvm_v8f16_ty, llvm_v8f16_ty, llvm_v8f16_ty,
                                llvm_i8_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<4>> ]>;
  def int_x86_avx512fp16_mask_mul_sh_round
      : ClangBuiltin<"__builtin_ia32_mulsh_round_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8f16_ty ],
                              [ llvm_v8f16_ty, llvm_v8f16_ty, llvm_v8f16_ty,
                                llvm_i8_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<4>> ]>;
  def int_x86_avx512fp16_mask_div_sh_round
      : ClangBuiltin<"__builtin_ia32_divsh_round_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8f16_ty ],
                              [ llvm_v8f16_ty, llvm_v8f16_ty, llvm_v8f16_ty,
                                llvm_i8_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<4>> ]>;
  def int_x86_avx512fp16_mask_min_sh_round
      : ClangBuiltin<"__builtin_ia32_minsh_round_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8f16_ty ],
                              [ llvm_v8f16_ty, llvm_v8f16_ty, llvm_v8f16_ty,
                                llvm_i8_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<4>> ]>;
  def int_x86_avx512fp16_mask_max_sh_round
      : ClangBuiltin<"__builtin_ia32_maxsh_round_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8f16_ty ],
                              [ llvm_v8f16_ty, llvm_v8f16_ty, llvm_v8f16_ty,
                                llvm_i8_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<4>> ]>;
  def int_x86_avx512fp16_mask_cmp_sh
      : ClangBuiltin<"__builtin_ia32_cmpsh_mask">,
        DefaultAttrsIntrinsic<[ llvm_i8_ty ],
                              [ llvm_v8f16_ty, llvm_v8f16_ty, llvm_i32_ty,
                                llvm_i8_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<2>>,
                                ImmArg<ArgIndex<4>> ]>;
  def int_x86_avx512fp16_vcomi_sh
      : ClangBuiltin<"__builtin_ia32_vcomish">,
        DefaultAttrsIntrinsic<[ llvm_i32_ty ],
                              [ llvm_v8f16_ty, llvm_v8f16_ty, llvm_i32_ty,
                                llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<2>>,
                                ImmArg<ArgIndex<3>> ]>;

  def int_x86_avx512fp16_mask_vcvtph2psx_128
      : ClangBuiltin<"__builtin_ia32_vcvtph2psx128_mask">,
        DefaultAttrsIntrinsic<[ llvm_v4f32_ty ],
                              [ llvm_v8f16_ty, llvm_v4f32_ty, llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vcvtph2psx_256
      : ClangBuiltin<"__builtin_ia32_vcvtph2psx256_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8f32_ty ],
                              [ llvm_v8f16_ty, llvm_v8f32_ty, llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vcvtph2psx_512
      : ClangBuiltin<"__builtin_ia32_vcvtph2psx512_mask">,
        DefaultAttrsIntrinsic<[ llvm_v16f32_ty ],
                              [ llvm_v16f16_ty, llvm_v16f32_ty, llvm_i16_ty,
                                llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<3>> ]>;
  def int_x86_avx512fp16_mask_vcvtps2phx_128
      : ClangBuiltin<"__builtin_ia32_vcvtps2phx128_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8f16_ty ],
                              [ llvm_v4f32_ty, llvm_v8f16_ty, llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vcvtps2phx_256
      : ClangBuiltin<"__builtin_ia32_vcvtps2phx256_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8f16_ty ],
                              [ llvm_v8f32_ty, llvm_v8f16_ty, llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vcvtps2phx_512
      : ClangBuiltin<"__builtin_ia32_vcvtps2phx512_mask">,
        DefaultAttrsIntrinsic<[ llvm_v16f16_ty ],
                              [ llvm_v16f32_ty, llvm_v16f16_ty, llvm_i16_ty,
                                llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<3>> ]>;
  def int_x86_avx512fp16_mask_vcvtpd2ph_128
      : ClangBuiltin<"__builtin_ia32_vcvtpd2ph128_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8f16_ty ],
                              [ llvm_v2f64_ty, llvm_v8f16_ty, llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vcvtpd2ph_256
      : ClangBuiltin<"__builtin_ia32_vcvtpd2ph256_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8f16_ty ],
                              [ llvm_v4f64_ty, llvm_v8f16_ty, llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vcvtpd2ph_512
      : ClangBuiltin<"__builtin_ia32_vcvtpd2ph512_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8f16_ty ],
                              [ llvm_v8f64_ty, llvm_v8f16_ty, llvm_i8_ty,
                                llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<3>> ]>;
  def int_x86_avx512fp16_mask_vcvtph2pd_128
      : ClangBuiltin<"__builtin_ia32_vcvtph2pd128_mask">,
        DefaultAttrsIntrinsic<[ llvm_v2f64_ty ],
                              [ llvm_v8f16_ty, llvm_v2f64_ty, llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vcvtph2pd_256
      : ClangBuiltin<"__builtin_ia32_vcvtph2pd256_mask">,
        DefaultAttrsIntrinsic<[ llvm_v4f64_ty ],
                              [ llvm_v8f16_ty, llvm_v4f64_ty, llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vcvtph2pd_512
      : ClangBuiltin<"__builtin_ia32_vcvtph2pd512_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8f64_ty ],
                              [ llvm_v8f16_ty, llvm_v8f64_ty, llvm_i8_ty,
                                llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<3>> ]>;
  def int_x86_avx512fp16_mask_vcvtsh2ss_round
      : ClangBuiltin<"__builtin_ia32_vcvtsh2ss_round_mask">,
        DefaultAttrsIntrinsic<[ llvm_v4f32_ty ],
                              [ llvm_v4f32_ty, llvm_v8f16_ty, llvm_v4f32_ty,
                                llvm_i8_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<4>> ]>;
  def int_x86_avx512fp16_mask_vcvtss2sh_round
      : ClangBuiltin<"__builtin_ia32_vcvtss2sh_round_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8f16_ty ],
                              [ llvm_v8f16_ty, llvm_v4f32_ty, llvm_v8f16_ty,
                                llvm_i8_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<4>> ]>;
  def int_x86_avx512fp16_mask_vcvtsd2sh_round
      : ClangBuiltin<"__builtin_ia32_vcvtsd2sh_round_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8f16_ty ],
                              [ llvm_v8f16_ty, llvm_v2f64_ty, llvm_v8f16_ty,
                                llvm_i8_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<4>> ]>;
  def int_x86_avx512fp16_mask_vcvtsh2sd_round
      : ClangBuiltin<"__builtin_ia32_vcvtsh2sd_round_mask">,
        DefaultAttrsIntrinsic<[ llvm_v2f64_ty ],
                              [ llvm_v2f64_ty, llvm_v8f16_ty, llvm_v2f64_ty,
                                llvm_i8_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<4>> ]>;

  def int_x86_avx512fp16_mask_vcvtph2w_128
      : ClangBuiltin<"__builtin_ia32_vcvtph2w128_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8i16_ty ],
                              [ llvm_v8f16_ty, llvm_v8i16_ty, llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vcvtph2w_256
      : ClangBuiltin<"__builtin_ia32_vcvtph2w256_mask">,
        DefaultAttrsIntrinsic<[ llvm_v16i16_ty ],
                              [ llvm_v16f16_ty, llvm_v16i16_ty, llvm_i16_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vcvtph2w_512
      : ClangBuiltin<"__builtin_ia32_vcvtph2w512_mask">,
        DefaultAttrsIntrinsic<[ llvm_v32i16_ty ],
                              [ llvm_v32f16_ty, llvm_v32i16_ty, llvm_i32_ty,
                                llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<3>> ]>;
  def int_x86_avx512fp16_mask_vcvttph2w_128
      : ClangBuiltin<"__builtin_ia32_vcvttph2w128_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8i16_ty ],
                              [ llvm_v8f16_ty, llvm_v8i16_ty, llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vcvttph2w_256
      : ClangBuiltin<"__builtin_ia32_vcvttph2w256_mask">,
        DefaultAttrsIntrinsic<[ llvm_v16i16_ty ],
                              [ llvm_v16f16_ty, llvm_v16i16_ty, llvm_i16_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vcvttph2w_512
      : ClangBuiltin<"__builtin_ia32_vcvttph2w512_mask">,
        DefaultAttrsIntrinsic<[ llvm_v32i16_ty ],
                              [ llvm_v32f16_ty, llvm_v32i16_ty, llvm_i32_ty,
                                llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<3>> ]>;
  def int_x86_avx512fp16_mask_vcvtph2uw_128
      : ClangBuiltin<"__builtin_ia32_vcvtph2uw128_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8i16_ty ],
                              [ llvm_v8f16_ty, llvm_v8i16_ty, llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vcvtph2uw_256
      : ClangBuiltin<"__builtin_ia32_vcvtph2uw256_mask">,
        DefaultAttrsIntrinsic<[ llvm_v16i16_ty ],
                              [ llvm_v16f16_ty, llvm_v16i16_ty, llvm_i16_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vcvtph2uw_512
      : ClangBuiltin<"__builtin_ia32_vcvtph2uw512_mask">,
        DefaultAttrsIntrinsic<[ llvm_v32i16_ty ],
                              [ llvm_v32f16_ty, llvm_v32i16_ty, llvm_i32_ty,
                                llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<3>> ]>;
  def int_x86_avx512fp16_mask_vcvttph2uw_128
      : ClangBuiltin<"__builtin_ia32_vcvttph2uw128_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8i16_ty ],
                              [ llvm_v8f16_ty, llvm_v8i16_ty, llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vcvttph2uw_256
      : ClangBuiltin<"__builtin_ia32_vcvttph2uw256_mask">,
        DefaultAttrsIntrinsic<[ llvm_v16i16_ty ],
                              [ llvm_v16f16_ty, llvm_v16i16_ty, llvm_i16_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vcvttph2uw_512
      : ClangBuiltin<"__builtin_ia32_vcvttph2uw512_mask">,
        DefaultAttrsIntrinsic<[ llvm_v32i16_ty ],
                              [ llvm_v32f16_ty, llvm_v32i16_ty, llvm_i32_ty,
                                llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<3>> ]>;

  def int_x86_avx512fp16_mask_vcvtph2dq_128
      : ClangBuiltin<"__builtin_ia32_vcvtph2dq128_mask">,
        DefaultAttrsIntrinsic<[ llvm_v4i32_ty ],
                              [ llvm_v8f16_ty, llvm_v4i32_ty, llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vcvtph2dq_256
      : ClangBuiltin<"__builtin_ia32_vcvtph2dq256_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8i32_ty ],
                              [ llvm_v8f16_ty, llvm_v8i32_ty, llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vcvtph2dq_512
      : ClangBuiltin<"__builtin_ia32_vcvtph2dq512_mask">,
        DefaultAttrsIntrinsic<[ llvm_v16i32_ty ],
                              [ llvm_v16f16_ty, llvm_v16i32_ty, llvm_i16_ty,
                                llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<3>> ]>;
  def int_x86_avx512fp16_mask_vcvtph2udq_128
      : ClangBuiltin<"__builtin_ia32_vcvtph2udq128_mask">,
        DefaultAttrsIntrinsic<[ llvm_v4i32_ty ],
                              [ llvm_v8f16_ty, llvm_v4i32_ty, llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vcvtph2udq_256
      : ClangBuiltin<"__builtin_ia32_vcvtph2udq256_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8i32_ty ],
                              [ llvm_v8f16_ty, llvm_v8i32_ty, llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vcvtph2udq_512
      : ClangBuiltin<"__builtin_ia32_vcvtph2udq512_mask">,
        DefaultAttrsIntrinsic<[ llvm_v16i32_ty ],
                              [ llvm_v16f16_ty, llvm_v16i32_ty, llvm_i16_ty,
                                llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<3>> ]>;
  def int_x86_avx512fp16_mask_vcvtdq2ph_128
      : ClangBuiltin<"__builtin_ia32_vcvtdq2ph128_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8f16_ty ],
                              [ llvm_v4i32_ty, llvm_v8f16_ty, llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vcvtudq2ph_128
      : ClangBuiltin<"__builtin_ia32_vcvtudq2ph128_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8f16_ty ],
                              [ llvm_v4i32_ty, llvm_v8f16_ty, llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vcvttph2dq_128
      : ClangBuiltin<"__builtin_ia32_vcvttph2dq128_mask">,
        DefaultAttrsIntrinsic<[ llvm_v4i32_ty ],
                              [ llvm_v8f16_ty, llvm_v4i32_ty, llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vcvttph2dq_256
      : ClangBuiltin<"__builtin_ia32_vcvttph2dq256_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8i32_ty ],
                              [ llvm_v8f16_ty, llvm_v8i32_ty, llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vcvttph2dq_512
      : ClangBuiltin<"__builtin_ia32_vcvttph2dq512_mask">,
        DefaultAttrsIntrinsic<[ llvm_v16i32_ty ],
                              [ llvm_v16f16_ty, llvm_v16i32_ty, llvm_i16_ty,
                                llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<3>> ]>;
  def int_x86_avx512fp16_mask_vcvttph2udq_128
      : ClangBuiltin<"__builtin_ia32_vcvttph2udq128_mask">,
        DefaultAttrsIntrinsic<[ llvm_v4i32_ty ],
                              [ llvm_v8f16_ty, llvm_v4i32_ty, llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vcvttph2udq_256
      : ClangBuiltin<"__builtin_ia32_vcvttph2udq256_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8i32_ty ],
                              [ llvm_v8f16_ty, llvm_v8i32_ty, llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vcvttph2udq_512
      : ClangBuiltin<"__builtin_ia32_vcvttph2udq512_mask">,
        DefaultAttrsIntrinsic<[ llvm_v16i32_ty ],
                              [ llvm_v16f16_ty, llvm_v16i32_ty, llvm_i16_ty,
                                llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<3>> ]>;

  def int_x86_avx512fp16_mask_vcvtqq2ph_128
      : ClangBuiltin<"__builtin_ia32_vcvtqq2ph128_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8f16_ty ],
                              [ llvm_v2i64_ty, llvm_v8f16_ty, llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vcvtqq2ph_256
      : ClangBuiltin<"__builtin_ia32_vcvtqq2ph256_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8f16_ty ],
                              [ llvm_v4i64_ty, llvm_v8f16_ty, llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vcvtph2qq_128
      : ClangBuiltin<"__builtin_ia32_vcvtph2qq128_mask">,
        DefaultAttrsIntrinsic<[ llvm_v2i64_ty ],
                              [ llvm_v8f16_ty, llvm_v2i64_ty, llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vcvtph2qq_256
      : ClangBuiltin<"__builtin_ia32_vcvtph2qq256_mask">,
        DefaultAttrsIntrinsic<[ llvm_v4i64_ty ],
                              [ llvm_v8f16_ty, llvm_v4i64_ty, llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vcvtph2qq_512
      : ClangBuiltin<"__builtin_ia32_vcvtph2qq512_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8i64_ty ],
                              [ llvm_v8f16_ty, llvm_v8i64_ty, llvm_i8_ty,
                                llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<3>> ]>;
  def int_x86_avx512fp16_mask_vcvtuqq2ph_128
      : ClangBuiltin<"__builtin_ia32_vcvtuqq2ph128_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8f16_ty ],
                              [ llvm_v2i64_ty, llvm_v8f16_ty, llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vcvtuqq2ph_256
      : ClangBuiltin<"__builtin_ia32_vcvtuqq2ph256_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8f16_ty ],
                              [ llvm_v4i64_ty, llvm_v8f16_ty, llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vcvtph2uqq_128
      : ClangBuiltin<"__builtin_ia32_vcvtph2uqq128_mask">,
        DefaultAttrsIntrinsic<[ llvm_v2i64_ty ],
                              [ llvm_v8f16_ty, llvm_v2i64_ty, llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vcvtph2uqq_256
      : ClangBuiltin<"__builtin_ia32_vcvtph2uqq256_mask">,
        DefaultAttrsIntrinsic<[ llvm_v4i64_ty ],
                              [ llvm_v8f16_ty, llvm_v4i64_ty, llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vcvtph2uqq_512
      : ClangBuiltin<"__builtin_ia32_vcvtph2uqq512_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8i64_ty ],
                              [ llvm_v8f16_ty, llvm_v8i64_ty, llvm_i8_ty,
                                llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<3>> ]>;
  def int_x86_avx512fp16_mask_vcvttph2qq_128
      : ClangBuiltin<"__builtin_ia32_vcvttph2qq128_mask">,
        DefaultAttrsIntrinsic<[ llvm_v2i64_ty ],
                              [ llvm_v8f16_ty, llvm_v2i64_ty, llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vcvttph2qq_256
      : ClangBuiltin<"__builtin_ia32_vcvttph2qq256_mask">,
        DefaultAttrsIntrinsic<[ llvm_v4i64_ty ],
                              [ llvm_v8f16_ty, llvm_v4i64_ty, llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vcvttph2qq_512
      : ClangBuiltin<"__builtin_ia32_vcvttph2qq512_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8i64_ty ],
                              [ llvm_v8f16_ty, llvm_v8i64_ty, llvm_i8_ty,
                                llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<3>> ]>;
  def int_x86_avx512fp16_mask_vcvttph2uqq_128
      : ClangBuiltin<"__builtin_ia32_vcvttph2uqq128_mask">,
        DefaultAttrsIntrinsic<[ llvm_v2i64_ty ],
                              [ llvm_v8f16_ty, llvm_v2i64_ty, llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vcvttph2uqq_256
      : ClangBuiltin<"__builtin_ia32_vcvttph2uqq256_mask">,
        DefaultAttrsIntrinsic<[ llvm_v4i64_ty ],
                              [ llvm_v8f16_ty, llvm_v4i64_ty, llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vcvttph2uqq_512
      : ClangBuiltin<"__builtin_ia32_vcvttph2uqq512_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8i64_ty ],
                              [ llvm_v8f16_ty, llvm_v8i64_ty, llvm_i8_ty,
                                llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<3>> ]>;

  def int_x86_avx512fp16_vcvtsh2si32
      : ClangBuiltin<"__builtin_ia32_vcvtsh2si32">,
        DefaultAttrsIntrinsic<[ llvm_i32_ty ], [ llvm_v8f16_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<1>> ]>;
  def int_x86_avx512fp16_vcvtsh2usi32
      : ClangBuiltin<"__builtin_ia32_vcvtsh2usi32">,
        DefaultAttrsIntrinsic<[ llvm_i32_ty ], [ llvm_v8f16_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<1>> ]>;
  def int_x86_avx512fp16_vcvtsh2si64
      : ClangBuiltin<"__builtin_ia32_vcvtsh2si64">,
        DefaultAttrsIntrinsic<[ llvm_i64_ty ], [ llvm_v8f16_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<1>> ]>;
  def int_x86_avx512fp16_vcvtsh2usi64
      : ClangBuiltin<"__builtin_ia32_vcvtsh2usi64">,
        DefaultAttrsIntrinsic<[ llvm_i64_ty ], [ llvm_v8f16_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<1>> ]>;
  def int_x86_avx512fp16_vcvtusi2sh
      : ClangBuiltin<"__builtin_ia32_vcvtusi2sh">,
        DefaultAttrsIntrinsic<[ llvm_v8f16_ty ],
                              [ llvm_v8f16_ty, llvm_i32_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<2>> ]>;
  def int_x86_avx512fp16_vcvtusi642sh
      : ClangBuiltin<"__builtin_ia32_vcvtusi642sh">,
        DefaultAttrsIntrinsic<[ llvm_v8f16_ty ],
                              [ llvm_v8f16_ty, llvm_i64_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<2>> ]>;
  def int_x86_avx512fp16_vcvtsi2sh
      : ClangBuiltin<"__builtin_ia32_vcvtsi2sh">,
        DefaultAttrsIntrinsic<[ llvm_v8f16_ty ],
                              [ llvm_v8f16_ty, llvm_i32_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<2>> ]>;
  def int_x86_avx512fp16_vcvtsi642sh
      : ClangBuiltin<"__builtin_ia32_vcvtsi642sh">,
        DefaultAttrsIntrinsic<[ llvm_v8f16_ty ],
                              [ llvm_v8f16_ty, llvm_i64_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<2>> ]>;
  def int_x86_avx512fp16_vcvttsh2si32
      : ClangBuiltin<"__builtin_ia32_vcvttsh2si32">,
        DefaultAttrsIntrinsic<[ llvm_i32_ty ], [ llvm_v8f16_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<1>> ]>;
  def int_x86_avx512fp16_vcvttsh2si64
      : ClangBuiltin<"__builtin_ia32_vcvttsh2si64">,
        DefaultAttrsIntrinsic<[ llvm_i64_ty ], [ llvm_v8f16_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<1>> ]>;
  def int_x86_avx512fp16_vcvttsh2usi32
      : ClangBuiltin<"__builtin_ia32_vcvttsh2usi32">,
        DefaultAttrsIntrinsic<[ llvm_i32_ty ], [ llvm_v8f16_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<1>> ]>;
  def int_x86_avx512fp16_vcvttsh2usi64
      : ClangBuiltin<"__builtin_ia32_vcvttsh2usi64">,
        DefaultAttrsIntrinsic<[ llvm_i64_ty ], [ llvm_v8f16_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<1>> ]>;

  def int_x86_avx512fp16_sqrt_ph_512
      : DefaultAttrsIntrinsic<[ llvm_v32f16_ty ],
                              [ llvm_v32f16_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<1>> ]>;
  def int_x86_avx512fp16_mask_sqrt_sh
      : DefaultAttrsIntrinsic<[ llvm_v8f16_ty ],
                              [ llvm_v8f16_ty, llvm_v8f16_ty, llvm_v8f16_ty,
                                llvm_i8_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<4>> ]>;
  def int_x86_avx512fp16_mask_rsqrt_ph_128
      : ClangBuiltin<"__builtin_ia32_rsqrtph128_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8f16_ty ],
                              [ llvm_v8f16_ty, llvm_v8f16_ty, llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_rsqrt_ph_256
      : ClangBuiltin<"__builtin_ia32_rsqrtph256_mask">,
        DefaultAttrsIntrinsic<[ llvm_v16f16_ty ],
                              [ llvm_v16f16_ty, llvm_v16f16_ty, llvm_i16_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_rsqrt_ph_512
      : ClangBuiltin<"__builtin_ia32_rsqrtph512_mask">,
        DefaultAttrsIntrinsic<[ llvm_v32f16_ty ],
                              [ llvm_v32f16_ty, llvm_v32f16_ty, llvm_i32_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_rsqrt_sh
      : ClangBuiltin<"__builtin_ia32_rsqrtsh_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8f16_ty ],
                              [ llvm_v8f16_ty, llvm_v8f16_ty, llvm_v8f16_ty,
                                llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_rcp_ph_128
      : ClangBuiltin<"__builtin_ia32_rcpph128_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8f16_ty ],
                              [ llvm_v8f16_ty, llvm_v8f16_ty, llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_rcp_ph_256
      : ClangBuiltin<"__builtin_ia32_rcpph256_mask">,
        DefaultAttrsIntrinsic<[ llvm_v16f16_ty ],
                              [ llvm_v16f16_ty, llvm_v16f16_ty, llvm_i16_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_rcp_ph_512
      : ClangBuiltin<"__builtin_ia32_rcpph512_mask">,
        DefaultAttrsIntrinsic<[ llvm_v32f16_ty ],
                              [ llvm_v32f16_ty, llvm_v32f16_ty, llvm_i32_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_rcp_sh
      : ClangBuiltin<"__builtin_ia32_rcpsh_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8f16_ty ],
                              [ llvm_v8f16_ty, llvm_v8f16_ty, llvm_v8f16_ty,
                                llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_reduce_ph_128
      : ClangBuiltin<"__builtin_ia32_reduceph128_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8f16_ty ],
                              [ llvm_v8f16_ty, llvm_i32_ty, llvm_v8f16_ty,
                                llvm_i8_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<1>> ]>;
  def int_x86_avx512fp16_mask_reduce_ph_256
      : ClangBuiltin<"__builtin_ia32_reduceph256_mask">,
        DefaultAttrsIntrinsic<[ llvm_v16f16_ty ],
                              [ llvm_v16f16_ty, llvm_i32_ty, llvm_v16f16_ty,
                                llvm_i16_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<1>> ]>;
  def int_x86_avx512fp16_mask_reduce_ph_512
      : ClangBuiltin<"__builtin_ia32_reduceph512_mask">,
        DefaultAttrsIntrinsic<[ llvm_v32f16_ty ],
                              [ llvm_v32f16_ty, llvm_i32_ty, llvm_v32f16_ty,
                                llvm_i32_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<1>>,
                                ImmArg<ArgIndex<4>> ]>;
  def int_x86_avx512fp16_mask_reduce_sh
      : ClangBuiltin<"__builtin_ia32_reducesh_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8f16_ty ],
                              [ llvm_v8f16_ty, llvm_v8f16_ty, llvm_v8f16_ty,
                                llvm_i8_ty, llvm_i32_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<4>>,
                                ImmArg<ArgIndex<5>> ]>;
  def int_x86_avx512fp16_fpclass_ph_128
      : DefaultAttrsIntrinsic<[ llvm_v8i1_ty ], [ llvm_v8f16_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<1>> ]>;
  def int_x86_avx512fp16_fpclass_ph_256
      : DefaultAttrsIntrinsic<[ llvm_v16i1_ty ],
                              [ llvm_v16f16_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<1>> ]>;
  def int_x86_avx512fp16_fpclass_ph_512
      : DefaultAttrsIntrinsic<[ llvm_v32i1_ty ],
                              [ llvm_v32f16_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<1>> ]>;
  def int_x86_avx512fp16_mask_fpclass_sh
      : ClangBuiltin<"__builtin_ia32_fpclasssh_mask">,
        DefaultAttrsIntrinsic<[ llvm_i8_ty ],
                              [ llvm_v8f16_ty, llvm_i32_ty, llvm_i8_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<1>> ]>;
  def int_x86_avx512fp16_mask_getexp_ph_128
      : ClangBuiltin<"__builtin_ia32_getexpph128_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8f16_ty ],
                              [ llvm_v8f16_ty, llvm_v8f16_ty, llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_getexp_ph_256
      : ClangBuiltin<"__builtin_ia32_getexpph256_mask">,
        DefaultAttrsIntrinsic<[ llvm_v16f16_ty ],
                              [ llvm_v16f16_ty, llvm_v16f16_ty, llvm_i16_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_getexp_ph_512
      : ClangBuiltin<"__builtin_ia32_getexpph512_mask">,
        DefaultAttrsIntrinsic<[ llvm_v32f16_ty ],
                              [ llvm_v32f16_ty, llvm_v32f16_ty, llvm_i32_ty,
                                llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<3>> ]>;
  def int_x86_avx512fp16_mask_getexp_sh
      : ClangBuiltin<"__builtin_ia32_getexpsh128_round_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8f16_ty ],
                              [ llvm_v8f16_ty, llvm_v8f16_ty, llvm_v8f16_ty,
                                llvm_i8_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<4>> ]>;
  def int_x86_avx512fp16_mask_getmant_ph_128
      : ClangBuiltin<"__builtin_ia32_getmantph128_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8f16_ty ],
                              [ llvm_v8f16_ty, llvm_i32_ty, llvm_v8f16_ty,
                                llvm_i8_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<1>> ]>;
  def int_x86_avx512fp16_mask_getmant_ph_256
      : ClangBuiltin<"__builtin_ia32_getmantph256_mask">,
        DefaultAttrsIntrinsic<[ llvm_v16f16_ty ],
                              [ llvm_v16f16_ty, llvm_i32_ty, llvm_v16f16_ty,
                                llvm_i16_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<1>> ]>;
  def int_x86_avx512fp16_mask_getmant_ph_512
      : ClangBuiltin<"__builtin_ia32_getmantph512_mask">,
        DefaultAttrsIntrinsic<[ llvm_v32f16_ty ],
                              [ llvm_v32f16_ty, llvm_i32_ty, llvm_v32f16_ty,
                                llvm_i32_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<1>>,
                                ImmArg<ArgIndex<4>> ]>;
  def int_x86_avx512fp16_mask_getmant_sh
      : ClangBuiltin<"__builtin_ia32_getmantsh_round_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8f16_ty ],
                              [ llvm_v8f16_ty, llvm_v8f16_ty, llvm_i32_ty,
                                llvm_v8f16_ty, llvm_i8_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<2>>,
                                ImmArg<ArgIndex<5>> ]>;
  def int_x86_avx512fp16_mask_rndscale_ph_128
      : ClangBuiltin<"__builtin_ia32_rndscaleph_128_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8f16_ty ],
                              [ llvm_v8f16_ty, llvm_i32_ty, llvm_v8f16_ty,
                                llvm_i8_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<1>> ]>;
  def int_x86_avx512fp16_mask_rndscale_ph_256
      : ClangBuiltin<"__builtin_ia32_rndscaleph_256_mask">,
        DefaultAttrsIntrinsic<[ llvm_v16f16_ty ],
                              [ llvm_v16f16_ty, llvm_i32_ty, llvm_v16f16_ty,
                                llvm_i16_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<1>> ]>;
  def int_x86_avx512fp16_mask_rndscale_ph_512
      : ClangBuiltin<"__builtin_ia32_rndscaleph_mask">,
        DefaultAttrsIntrinsic<[ llvm_v32f16_ty ],
                              [ llvm_v32f16_ty, llvm_i32_ty, llvm_v32f16_ty,
                                llvm_i32_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<1>>,
                                ImmArg<ArgIndex<4>> ]>;
  def int_x86_avx512fp16_mask_rndscale_sh
      : ClangBuiltin<"__builtin_ia32_rndscalesh_round_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8f16_ty ],
                              [ llvm_v8f16_ty, llvm_v8f16_ty, llvm_v8f16_ty,
                                llvm_i8_ty, llvm_i32_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<4>>,
                                ImmArg<ArgIndex<5>> ]>;
  def int_x86_avx512fp16_mask_scalef_ph_128
      : ClangBuiltin<"__builtin_ia32_scalefph128_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8f16_ty ],
                              [ llvm_v8f16_ty, llvm_v8f16_ty, llvm_v8f16_ty,
                                llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_scalef_ph_256
      : ClangBuiltin<"__builtin_ia32_scalefph256_mask">,
        DefaultAttrsIntrinsic<[ llvm_v16f16_ty ],
                              [ llvm_v16f16_ty, llvm_v16f16_ty, llvm_v16f16_ty,
                                llvm_i16_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_scalef_ph_512
      : ClangBuiltin<"__builtin_ia32_scalefph512_mask">,
        DefaultAttrsIntrinsic<[ llvm_v32f16_ty ],
                              [ llvm_v32f16_ty, llvm_v32f16_ty, llvm_v32f16_ty,
                                llvm_i32_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<4>> ]>;
  def int_x86_avx512fp16_mask_scalef_sh
      : ClangBuiltin<"__builtin_ia32_scalefsh_round_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8f16_ty ],
                              [ llvm_v8f16_ty, llvm_v8f16_ty, llvm_v8f16_ty,
                                llvm_i8_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<4>> ]>;

  def int_x86_avx512fp16_vfmadd_ph_512
      : DefaultAttrsIntrinsic<[ llvm_v32f16_ty ],
                              [ llvm_v32f16_ty, llvm_v32f16_ty, llvm_v32f16_ty,
                                llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<3>> ]>;
  def int_x86_avx512fp16_vfmaddsub_ph_128
      : ClangBuiltin<"__builtin_ia32_vfmaddsubph">,
        DefaultAttrsIntrinsic<[ llvm_v8f16_ty ],
                              [ llvm_v8f16_ty, llvm_v8f16_ty, llvm_v8f16_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_vfmaddsub_ph_256
      : ClangBuiltin<"__builtin_ia32_vfmaddsubph256">,
        DefaultAttrsIntrinsic<[ llvm_v16f16_ty ],
                              [ llvm_v16f16_ty, llvm_v16f16_ty,
                                llvm_v16f16_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_vfmaddsub_ph_512
      : DefaultAttrsIntrinsic<[ llvm_v32f16_ty ],
                              [ llvm_v32f16_ty, llvm_v32f16_ty, llvm_v32f16_ty,
                                llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<3>> ]>;
  def int_x86_avx512fp16_vfmadd_f16
      : DefaultAttrsIntrinsic<[ llvm_half_ty ],
                              [ llvm_half_ty, llvm_half_ty, llvm_half_ty,
                                llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<3>> ]>;

  def int_x86_avx512fp16_mask_vfcmadd_cph_128
      : ClangBuiltin<"__builtin_ia32_vfcmaddcph128_mask">,
        DefaultAttrsIntrinsic<[ llvm_v4f32_ty ],
                              [ llvm_v4f32_ty, llvm_v4f32_ty, llvm_v4f32_ty,
                                llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_maskz_vfcmadd_cph_128
      : ClangBuiltin<"__builtin_ia32_vfcmaddcph128_maskz">,
        DefaultAttrsIntrinsic<[ llvm_v4f32_ty ],
                              [ llvm_v4f32_ty, llvm_v4f32_ty, llvm_v4f32_ty,
                                llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vfcmadd_cph_256
      : ClangBuiltin<"__builtin_ia32_vfcmaddcph256_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8f32_ty ],
                              [ llvm_v8f32_ty, llvm_v8f32_ty, llvm_v8f32_ty,
                                llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_maskz_vfcmadd_cph_256
      : ClangBuiltin<"__builtin_ia32_vfcmaddcph256_maskz">,
        DefaultAttrsIntrinsic<[ llvm_v8f32_ty ],
                              [ llvm_v8f32_ty, llvm_v8f32_ty, llvm_v8f32_ty,
                                llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vfcmadd_cph_512
      : ClangBuiltin<"__builtin_ia32_vfcmaddcph512_mask3">,
        DefaultAttrsIntrinsic<[ llvm_v16f32_ty ],
                              [ llvm_v16f32_ty, llvm_v16f32_ty, llvm_v16f32_ty,
                                llvm_i16_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<4>> ]>;
  def int_x86_avx512fp16_maskz_vfcmadd_cph_512
      : ClangBuiltin<"__builtin_ia32_vfcmaddcph512_maskz">,
        DefaultAttrsIntrinsic<[ llvm_v16f32_ty ],
                              [ llvm_v16f32_ty, llvm_v16f32_ty, llvm_v16f32_ty,
                                llvm_i16_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<4>> ]>;
  def int_x86_avx512fp16_mask_vfmadd_cph_128
      : ClangBuiltin<"__builtin_ia32_vfmaddcph128_mask">,
        DefaultAttrsIntrinsic<[ llvm_v4f32_ty ],
                              [ llvm_v4f32_ty, llvm_v4f32_ty, llvm_v4f32_ty,
                                llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_maskz_vfmadd_cph_128
      : ClangBuiltin<"__builtin_ia32_vfmaddcph128_maskz">,
        DefaultAttrsIntrinsic<[ llvm_v4f32_ty ],
                              [ llvm_v4f32_ty, llvm_v4f32_ty, llvm_v4f32_ty,
                                llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vfmadd_cph_256
      : ClangBuiltin<"__builtin_ia32_vfmaddcph256_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8f32_ty ],
                              [ llvm_v8f32_ty, llvm_v8f32_ty, llvm_v8f32_ty,
                                llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_maskz_vfmadd_cph_256
      : ClangBuiltin<"__builtin_ia32_vfmaddcph256_maskz">,
        DefaultAttrsIntrinsic<[ llvm_v8f32_ty ],
                              [ llvm_v8f32_ty, llvm_v8f32_ty, llvm_v8f32_ty,
                                llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vfmadd_cph_512
      : ClangBuiltin<"__builtin_ia32_vfmaddcph512_mask3">,
        DefaultAttrsIntrinsic<[ llvm_v16f32_ty ],
                              [ llvm_v16f32_ty, llvm_v16f32_ty, llvm_v16f32_ty,
                                llvm_i16_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<4>> ]>;
  def int_x86_avx512fp16_maskz_vfmadd_cph_512
      : ClangBuiltin<"__builtin_ia32_vfmaddcph512_maskz">,
        DefaultAttrsIntrinsic<[ llvm_v16f32_ty ],
                              [ llvm_v16f32_ty, llvm_v16f32_ty, llvm_v16f32_ty,
                                llvm_i16_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<4>> ]>;
  def int_x86_avx512fp16_mask_vfmadd_csh
      : ClangBuiltin<"__builtin_ia32_vfmaddcsh_mask">,
        DefaultAttrsIntrinsic<[ llvm_v4f32_ty ],
                              [ llvm_v4f32_ty, llvm_v4f32_ty, llvm_v4f32_ty,
                                llvm_i8_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<4>> ]>;
  def int_x86_avx512fp16_maskz_vfmadd_csh
      : ClangBuiltin<"__builtin_ia32_vfmaddcsh_maskz">,
        DefaultAttrsIntrinsic<[ llvm_v4f32_ty ],
                              [ llvm_v4f32_ty, llvm_v4f32_ty, llvm_v4f32_ty,
                                llvm_i8_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<4>> ]>;
  def int_x86_avx512fp16_mask_vfcmadd_csh
      : ClangBuiltin<"__builtin_ia32_vfcmaddcsh_mask">,
        DefaultAttrsIntrinsic<[ llvm_v4f32_ty ],
                              [ llvm_v4f32_ty, llvm_v4f32_ty, llvm_v4f32_ty,
                                llvm_i8_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<4>> ]>;
  def int_x86_avx512fp16_maskz_vfcmadd_csh
      : ClangBuiltin<"__builtin_ia32_vfcmaddcsh_maskz">,
        DefaultAttrsIntrinsic<[ llvm_v4f32_ty ],
                              [ llvm_v4f32_ty, llvm_v4f32_ty, llvm_v4f32_ty,
                                llvm_i8_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<4>> ]>;
  def int_x86_avx512fp16_mask_vfmul_cph_128
      : ClangBuiltin<"__builtin_ia32_vfmulcph128_mask">,
        DefaultAttrsIntrinsic<[ llvm_v4f32_ty ],
                              [ llvm_v4f32_ty, llvm_v4f32_ty, llvm_v4f32_ty,
                                llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vfcmul_cph_128
      : ClangBuiltin<"__builtin_ia32_vfcmulcph128_mask">,
        DefaultAttrsIntrinsic<[ llvm_v4f32_ty ],
                              [ llvm_v4f32_ty, llvm_v4f32_ty, llvm_v4f32_ty,
                                llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vfmul_cph_256
      : ClangBuiltin<"__builtin_ia32_vfmulcph256_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8f32_ty ],
                              [ llvm_v8f32_ty, llvm_v8f32_ty, llvm_v8f32_ty,
                                llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vfcmul_cph_256
      : ClangBuiltin<"__builtin_ia32_vfcmulcph256_mask">,
        DefaultAttrsIntrinsic<[ llvm_v8f32_ty ],
                              [ llvm_v8f32_ty, llvm_v8f32_ty, llvm_v8f32_ty,
                                llvm_i8_ty ],
                              [ IntrNoMem ]>;
  def int_x86_avx512fp16_mask_vfmul_cph_512
      : ClangBuiltin<"__builtin_ia32_vfmulcph512_mask">,
        DefaultAttrsIntrinsic<[ llvm_v16f32_ty ],
                              [ llvm_v16f32_ty, llvm_v16f32_ty, llvm_v16f32_ty,
                                llvm_i16_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<4>> ]>;
  def int_x86_avx512fp16_mask_vfcmul_cph_512
      : ClangBuiltin<"__builtin_ia32_vfcmulcph512_mask">,
        DefaultAttrsIntrinsic<[ llvm_v16f32_ty ],
                              [ llvm_v16f32_ty, llvm_v16f32_ty, llvm_v16f32_ty,
                                llvm_i16_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<4>> ]>;
  def int_x86_avx512fp16_mask_vfmul_csh
      : ClangBuiltin<"__builtin_ia32_vfmulcsh_mask">,
        DefaultAttrsIntrinsic<[ llvm_v4f32_ty ],
                              [ llvm_v4f32_ty, llvm_v4f32_ty, llvm_v4f32_ty,
                                llvm_i8_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<4>> ]>;
  def int_x86_avx512fp16_mask_vfcmul_csh
      : ClangBuiltin<"__builtin_ia32_vfcmulcsh_mask">,
        DefaultAttrsIntrinsic<[ llvm_v4f32_ty ],
                              [ llvm_v4f32_ty, llvm_v4f32_ty, llvm_v4f32_ty,
                                llvm_i8_ty, llvm_i32_ty ],
                              [ IntrNoMem, ImmArg<ArgIndex<4>> ]>;
}

let TargetPrefix = "x86" in {
def int_x86_avx10_vminmaxbf16128 : ClangBuiltin<"__builtin_ia32_vminmaxbf16128">,
        DefaultAttrsIntrinsic<[llvm_v8bf16_ty], [llvm_v8bf16_ty, llvm_v8bf16_ty, llvm_i32_ty],
                  [IntrNoMem, ImmArg<ArgIndex<2>>]>;
def int_x86_avx10_vminmaxbf16256 : ClangBuiltin<"__builtin_ia32_vminmaxbf16256">,
        DefaultAttrsIntrinsic<[llvm_v16bf16_ty], [llvm_v16bf16_ty, llvm_v16bf16_ty, llvm_i32_ty],
                  [IntrNoMem, ImmArg<ArgIndex<2>>]>;
def int_x86_avx10_vminmaxbf16512 : ClangBuiltin<"__builtin_ia32_vminmaxbf16512">,
        DefaultAttrsIntrinsic<[llvm_v32bf16_ty], [llvm_v32bf16_ty, llvm_v32bf16_ty, llvm_i32_ty],
                  [IntrNoMem, ImmArg<ArgIndex<2>>]>;
def int_x86_avx10_vminmaxpd128 : ClangBuiltin<"__builtin_ia32_vminmaxpd128">,
        DefaultAttrsIntrinsic<[llvm_v2f64_ty], [llvm_v2f64_ty, llvm_v2f64_ty, llvm_i32_ty],
                  [IntrNoMem, ImmArg<ArgIndex<2>>]>;
def int_x86_avx10_mask_vminmaxpd128 : ClangBuiltin<"__builtin_ia32_vminmaxpd128_mask">,
        DefaultAttrsIntrinsic<[llvm_v2f64_ty], [llvm_v2f64_ty, llvm_v2f64_ty, llvm_i32_ty, llvm_v2f64_ty, llvm_i8_ty],
                  [IntrNoMem, ImmArg<ArgIndex<2>>]>;
def int_x86_avx10_vminmaxpd256 : ClangBuiltin<"__builtin_ia32_vminmaxpd256">,
        DefaultAttrsIntrinsic<[llvm_v4f64_ty], [llvm_v4f64_ty, llvm_v4f64_ty, llvm_i32_ty],
                  [IntrNoMem, ImmArg<ArgIndex<2>>]>;
def int_x86_avx10_mask_vminmaxpd256 : ClangBuiltin<"__builtin_ia32_vminmaxpd256_mask">,
        DefaultAttrsIntrinsic<[llvm_v4f64_ty], [llvm_v4f64_ty, llvm_v4f64_ty, llvm_i32_ty, llvm_v4f64_ty, llvm_i8_ty],
                  [IntrNoMem, ImmArg<ArgIndex<2>>]>;
def int_x86_avx10_mask_vminmaxpd_round : ClangBuiltin<"__builtin_ia32_vminmaxpd512_round_mask">,
        DefaultAttrsIntrinsic<[llvm_v8f64_ty], [llvm_v8f64_ty, llvm_v8f64_ty, llvm_i32_ty, llvm_v8f64_ty, llvm_i8_ty, llvm_i32_ty],
                  [IntrNoMem, ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<5>>]>;
def int_x86_avx10_vminmaxph128 : ClangBuiltin<"__builtin_ia32_vminmaxph128">,
        DefaultAttrsIntrinsic<[llvm_v8f16_ty], [llvm_v8f16_ty, llvm_v8f16_ty, llvm_i32_ty],
                  [IntrNoMem, ImmArg<ArgIndex<2>>]>;
def int_x86_avx10_mask_vminmaxph128 : ClangBuiltin<"__builtin_ia32_vminmaxph128_mask">,
        DefaultAttrsIntrinsic<[llvm_v8f16_ty], [llvm_v8f16_ty, llvm_v8f16_ty, llvm_i32_ty, llvm_v8f16_ty, llvm_i8_ty],
                  [IntrNoMem, ImmArg<ArgIndex<2>>]>;
def int_x86_avx10_vminmaxph256 : ClangBuiltin<"__builtin_ia32_vminmaxph256">,
        DefaultAttrsIntrinsic<[llvm_v16f16_ty], [llvm_v16f16_ty, llvm_v16f16_ty, llvm_i32_ty],
                  [IntrNoMem, ImmArg<ArgIndex<2>>]>;
def int_x86_avx10_mask_vminmaxph256 : ClangBuiltin<"__builtin_ia32_vminmaxph256_mask">,
        DefaultAttrsIntrinsic<[llvm_v16f16_ty], [llvm_v16f16_ty, llvm_v16f16_ty, llvm_i32_ty, llvm_v16f16_ty, llvm_i16_ty],
                  [IntrNoMem, ImmArg<ArgIndex<2>>]>;
def int_x86_avx10_mask_vminmaxph_round : ClangBuiltin<"__builtin_ia32_vminmaxph512_round_mask">,
        DefaultAttrsIntrinsic<[llvm_v32f16_ty], [llvm_v32f16_ty, llvm_v32f16_ty, llvm_i32_ty, llvm_v32f16_ty, llvm_i32_ty, llvm_i32_ty],
                  [IntrNoMem, ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<5>>]>;
def int_x86_avx10_vminmaxps128 : ClangBuiltin<"__builtin_ia32_vminmaxps128">,
        DefaultAttrsIntrinsic<[llvm_v4f32_ty], [llvm_v4f32_ty, llvm_v4f32_ty, llvm_i32_ty],
                  [IntrNoMem, ImmArg<ArgIndex<2>>]>;
def int_x86_avx10_mask_vminmaxps128 : ClangBuiltin<"__builtin_ia32_vminmaxps128_mask">,
        DefaultAttrsIntrinsic<[llvm_v4f32_ty], [llvm_v4f32_ty, llvm_v4f32_ty, llvm_i32_ty, llvm_v4f32_ty, llvm_i8_ty],
                  [IntrNoMem, ImmArg<ArgIndex<2>>]>;
def int_x86_avx10_vminmaxps256 : ClangBuiltin<"__builtin_ia32_vminmaxps256">,
        DefaultAttrsIntrinsic<[llvm_v8f32_ty], [llvm_v8f32_ty, llvm_v8f32_ty, llvm_i32_ty],
                  [IntrNoMem, ImmArg<ArgIndex<2>>]>;
def int_x86_avx10_mask_vminmaxps256 : ClangBuiltin<"__builtin_ia32_vminmaxps256_mask">,
        DefaultAttrsIntrinsic<[llvm_v8f32_ty], [llvm_v8f32_ty, llvm_v8f32_ty, llvm_i32_ty, llvm_v8f32_ty, llvm_i8_ty],
                  [IntrNoMem, ImmArg<ArgIndex<2>>]>;
def int_x86_avx10_mask_vminmaxps_round : ClangBuiltin<"__builtin_ia32_vminmaxps512_round_mask">,
        DefaultAttrsIntrinsic<[llvm_v16f32_ty], [llvm_v16f32_ty, llvm_v16f32_ty, llvm_i32_ty, llvm_v16f32_ty, llvm_i16_ty, llvm_i32_ty],
                  [IntrNoMem, ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<5>>]>;
def int_x86_avx10_mask_vminmaxsd_round : ClangBuiltin<"__builtin_ia32_vminmaxsd_round_mask">,
        DefaultAttrsIntrinsic<[llvm_v2f64_ty], [llvm_v2f64_ty, llvm_v2f64_ty, llvm_i32_ty, llvm_v2f64_ty, llvm_i8_ty, llvm_i32_ty],
                  [IntrNoMem, ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<5>>]>;
def int_x86_avx10_mask_vminmaxsh_round : ClangBuiltin<"__builtin_ia32_vminmaxsh_round_mask">,
        DefaultAttrsIntrinsic<[llvm_v8f16_ty], [llvm_v8f16_ty, llvm_v8f16_ty, llvm_i32_ty, llvm_v8f16_ty, llvm_i8_ty, llvm_i32_ty],
                  [IntrNoMem, ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<5>>]>;
def int_x86_avx10_mask_vminmaxss_round : ClangBuiltin<"__builtin_ia32_vminmaxss_round_mask">,
        DefaultAttrsIntrinsic<[llvm_v4f32_ty], [llvm_v4f32_ty, llvm_v4f32_ty, llvm_i32_ty, llvm_v4f32_ty, llvm_i8_ty, llvm_i32_ty],
                  [IntrNoMem, ImmArg<ArgIndex<2>>, ImmArg<ArgIndex<5>>]>;
}

//===----------------------------------------------------------------------===//
let TargetPrefix = "x86" in {
def int_x86_avx10_vcvtbf162ibs128 : ClangBuiltin<"__builtin_ia32_vcvtbf162ibs128">,
         DefaultAttrsIntrinsic<[llvm_v8i16_ty], [llvm_v8bf16_ty],
                   [IntrNoMem]>;
def int_x86_avx10_vcvtbf162ibs256 : ClangBuiltin<"__builtin_ia32_vcvtbf162ibs256">,
        DefaultAttrsIntrinsic<[llvm_v16i16_ty], [llvm_v16bf16_ty],
                  [IntrNoMem]>;
def int_x86_avx10_vcvtbf162ibs512 : ClangBuiltin<"__builtin_ia32_vcvtbf162ibs512">,
        DefaultAttrsIntrinsic<[llvm_v32i16_ty], [llvm_v32bf16_ty],
                  [IntrNoMem]>;
def int_x86_avx10_vcvtbf162iubs128 : ClangBuiltin<"__builtin_ia32_vcvtbf162iubs128">,
        DefaultAttrsIntrinsic<[llvm_v8i16_ty], [llvm_v8bf16_ty],
                   [IntrNoMem]>;
def int_x86_avx10_vcvtbf162iubs256 : ClangBuiltin<"__builtin_ia32_vcvtbf162iubs256">,
        DefaultAttrsIntrinsic<[llvm_v16i16_ty], [llvm_v16bf16_ty],
                  [IntrNoMem]>;
def int_x86_avx10_vcvtbf162iubs512 : ClangBuiltin<"__builtin_ia32_vcvtbf162iubs512">,
        DefaultAttrsIntrinsic<[llvm_v32i16_ty], [llvm_v32bf16_ty],
                  [IntrNoMem]>;
def int_x86_avx10_mask_vcvtph2ibs128 : ClangBuiltin<"__builtin_ia32_vcvtph2ibs128_mask">,
        DefaultAttrsIntrinsic<[llvm_v8i16_ty], [llvm_v8f16_ty, llvm_v8i16_ty, llvm_i8_ty],
                  [IntrNoMem]>;
def int_x86_avx10_mask_vcvtph2ibs256 : ClangBuiltin<"__builtin_ia32_vcvtph2ibs256_mask">,
        DefaultAttrsIntrinsic<[llvm_v16i16_ty], [llvm_v16f16_ty, llvm_v16i16_ty, llvm_i16_ty],
                  [IntrNoMem]>;
def int_x86_avx10_mask_vcvtph2ibs512 : ClangBuiltin<"__builtin_ia32_vcvtph2ibs512_mask">,
        DefaultAttrsIntrinsic<[llvm_v32i16_ty], [llvm_v32f16_ty, llvm_v32i16_ty, llvm_i32_ty, llvm_i32_ty],
                  [IntrNoMem, ImmArg<ArgIndex<3>>]>;
def int_x86_avx10_mask_vcvtph2iubs128 : ClangBuiltin<"__builtin_ia32_vcvtph2iubs128_mask">,
        DefaultAttrsIntrinsic<[llvm_v8i16_ty], [llvm_v8f16_ty, llvm_v8i16_ty, llvm_i8_ty],
                  [IntrNoMem]>;
def int_x86_avx10_mask_vcvtph2iubs256 : ClangBuiltin<"__builtin_ia32_vcvtph2iubs256_mask">,
        DefaultAttrsIntrinsic<[llvm_v16i16_ty], [llvm_v16f16_ty, llvm_v16i16_ty, llvm_i16_ty],
                  [IntrNoMem]>;
def int_x86_avx10_mask_vcvtph2iubs512 : ClangBuiltin<"__builtin_ia32_vcvtph2iubs512_mask">,
        DefaultAttrsIntrinsic<[llvm_v32i16_ty], [llvm_v32f16_ty, llvm_v32i16_ty, llvm_i32_ty, llvm_i32_ty],
                  [IntrNoMem, ImmArg<ArgIndex<3>>]>;
def int_x86_avx10_mask_vcvtps2ibs128 : ClangBuiltin<"__builtin_ia32_vcvtps2ibs128_mask">,
        DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v4f32_ty, llvm_v4i32_ty, llvm_i8_ty],
                  [IntrNoMem]>;
def int_x86_avx10_mask_vcvtps2ibs256 : ClangBuiltin<"__builtin_ia32_vcvtps2ibs256_mask">,
        DefaultAttrsIntrinsic<[llvm_v8i32_ty], [llvm_v8f32_ty, llvm_v8i32_ty, llvm_i8_ty],
                  [IntrNoMem]>;
def int_x86_avx10_mask_vcvtps2ibs512 : ClangBuiltin<"__builtin_ia32_vcvtps2ibs512_mask">,
        DefaultAttrsIntrinsic<[llvm_v16i32_ty], [llvm_v16f32_ty, llvm_v16i32_ty, llvm_i16_ty, llvm_i32_ty],
                  [IntrNoMem, ImmArg<ArgIndex<3>>]>;
def int_x86_avx10_mask_vcvtps2iubs128 : ClangBuiltin<"__builtin_ia32_vcvtps2iubs128_mask">,
        DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v4f32_ty, llvm_v4i32_ty, llvm_i8_ty],
                  [IntrNoMem]>;
def int_x86_avx10_mask_vcvtps2iubs256 : ClangBuiltin<"__builtin_ia32_vcvtps2iubs256_mask">,
        DefaultAttrsIntrinsic<[llvm_v8i32_ty], [llvm_v8f32_ty, llvm_v8i32_ty, llvm_i8_ty],
                  [IntrNoMem]>;
def int_x86_avx10_mask_vcvtps2iubs512 : ClangBuiltin<"__builtin_ia32_vcvtps2iubs512_mask">,
        DefaultAttrsIntrinsic<[llvm_v16i32_ty], [llvm_v16f32_ty, llvm_v16i32_ty, llvm_i16_ty, llvm_i32_ty],
                  [IntrNoMem, ImmArg<ArgIndex<3>>]>;
def int_x86_avx10_vcvttbf162ibs128 : ClangBuiltin<"__builtin_ia32_vcvttbf162ibs128">,
        DefaultAttrsIntrinsic<[llvm_v8i16_ty], [llvm_v8bf16_ty],
                  [IntrNoMem]>;
def int_x86_avx10_vcvttbf162ibs256 : ClangBuiltin<"__builtin_ia32_vcvttbf162ibs256">,
        DefaultAttrsIntrinsic<[llvm_v16i16_ty], [llvm_v16bf16_ty],
                  [IntrNoMem]>;
def int_x86_avx10_vcvttbf162ibs512 : ClangBuiltin<"__builtin_ia32_vcvttbf162ibs512">,
        DefaultAttrsIntrinsic<[llvm_v32i16_ty], [llvm_v32bf16_ty],
                  [IntrNoMem]>;
def int_x86_avx10_vcvttbf162iubs128 : ClangBuiltin<"__builtin_ia32_vcvttbf162iubs128">,
        DefaultAttrsIntrinsic<[llvm_v8i16_ty], [llvm_v8bf16_ty],
                  [IntrNoMem]>;
def int_x86_avx10_vcvttbf162iubs256 : ClangBuiltin<"__builtin_ia32_vcvttbf162iubs256">,
        DefaultAttrsIntrinsic<[llvm_v16i16_ty], [llvm_v16bf16_ty],
                  [IntrNoMem]>;
def int_x86_avx10_vcvttbf162iubs512 : ClangBuiltin<"__builtin_ia32_vcvttbf162iubs512">,
        DefaultAttrsIntrinsic<[llvm_v32i16_ty], [llvm_v32bf16_ty],
                  [IntrNoMem]>;
def int_x86_avx10_mask_vcvttph2ibs128 : ClangBuiltin<"__builtin_ia32_vcvttph2ibs128_mask">,
        DefaultAttrsIntrinsic<[llvm_v8i16_ty], [llvm_v8f16_ty, llvm_v8i16_ty, llvm_i8_ty],
                [IntrNoMem]>;
def int_x86_avx10_mask_vcvttph2ibs256 : ClangBuiltin<"__builtin_ia32_vcvttph2ibs256_mask">,
        DefaultAttrsIntrinsic<[llvm_v16i16_ty], [llvm_v16f16_ty, llvm_v16i16_ty, llvm_i16_ty],
                  [IntrNoMem]>;
def int_x86_avx10_mask_vcvttph2ibs512 : ClangBuiltin<"__builtin_ia32_vcvttph2ibs512_mask">,
        DefaultAttrsIntrinsic<[llvm_v32i16_ty], [llvm_v32f16_ty, llvm_v32i16_ty, llvm_i32_ty, llvm_i32_ty],
                  [IntrNoMem, ImmArg<ArgIndex<3>>]>;
def int_x86_avx10_mask_vcvttph2iubs128 : ClangBuiltin<"__builtin_ia32_vcvttph2iubs128_mask">,
        DefaultAttrsIntrinsic<[llvm_v8i16_ty], [llvm_v8f16_ty, llvm_v8i16_ty, llvm_i8_ty],
                   [IntrNoMem]>;
def int_x86_avx10_mask_vcvttph2iubs256 : ClangBuiltin<"__builtin_ia32_vcvttph2iubs256_mask">,
        DefaultAttrsIntrinsic<[llvm_v16i16_ty], [llvm_v16f16_ty, llvm_v16i16_ty, llvm_i16_ty],
                  [IntrNoMem]>;
def int_x86_avx10_mask_vcvttph2iubs512 : ClangBuiltin<"__builtin_ia32_vcvttph2iubs512_mask">,
        DefaultAttrsIntrinsic<[llvm_v32i16_ty], [llvm_v32f16_ty, llvm_v32i16_ty, llvm_i32_ty, llvm_i32_ty],
                  [IntrNoMem, ImmArg<ArgIndex<3>>]>;
def int_x86_avx10_mask_vcvttps2ibs128 : ClangBuiltin<"__builtin_ia32_vcvttps2ibs128_mask">,
        DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v4f32_ty, llvm_v4i32_ty, llvm_i8_ty],
                  [IntrNoMem]>;
def int_x86_avx10_mask_vcvttps2ibs256 : ClangBuiltin<"__builtin_ia32_vcvttps2ibs256_mask">,
        DefaultAttrsIntrinsic<[llvm_v8i32_ty], [llvm_v8f32_ty, llvm_v8i32_ty, llvm_i8_ty],
                  [IntrNoMem]>;
def int_x86_avx10_mask_vcvttps2ibs512 : ClangBuiltin<"__builtin_ia32_vcvttps2ibs512_mask">,
        DefaultAttrsIntrinsic<[llvm_v16i32_ty], [llvm_v16f32_ty, llvm_v16i32_ty, llvm_i16_ty, llvm_i32_ty],
                  [IntrNoMem, ImmArg<ArgIndex<3>>]>;
def int_x86_avx10_mask_vcvttps2iubs128 : ClangBuiltin<"__builtin_ia32_vcvttps2iubs128_mask">,
        DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_v4f32_ty, llvm_v4i32_ty, llvm_i8_ty],
                [IntrNoMem]>;
def int_x86_avx10_mask_vcvttps2iubs256 : ClangBuiltin<"__builtin_ia32_vcvttps2iubs256_mask">,
        DefaultAttrsIntrinsic<[llvm_v8i32_ty], [llvm_v8f32_ty, llvm_v8i32_ty, llvm_i8_ty],
                  [IntrNoMem]>;
def int_x86_avx10_mask_vcvttps2iubs512 : ClangBuiltin<"__builtin_ia32_vcvttps2iubs512_mask">,
        DefaultAttrsIntrinsic<[llvm_v16i32_ty], [llvm_v16f32_ty, llvm_v16i32_ty, llvm_i16_ty, llvm_i32_ty],
                  [IntrNoMem, ImmArg<ArgIndex<3>>]>;
}

//===----------------------------------------------------------------------===//
let TargetPrefix = "x86" in {
def int_x86_avx10_mask_vcvt2ps2phx_128 : ClangBuiltin<"__builtin_ia32_vcvt2ps2phx128_mask">,
        DefaultAttrsIntrinsic<[llvm_v8f16_ty], [llvm_v4f32_ty, llvm_v4f32_ty, llvm_v8f16_ty, llvm_i8_ty],
                              [IntrNoMem]>;
def int_x86_avx10_mask_vcvt2ps2phx_256 : ClangBuiltin<"__builtin_ia32_vcvt2ps2phx256_mask">,
        DefaultAttrsIntrinsic<[llvm_v16f16_ty], [llvm_v8f32_ty, llvm_v8f32_ty, llvm_v16f16_ty, llvm_i16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_mask_vcvt2ps2phx_512 : ClangBuiltin<"__builtin_ia32_vcvt2ps2phx512_mask">,
        DefaultAttrsIntrinsic<[llvm_v32f16_ty], [llvm_v16f32_ty, llvm_v16f32_ty, llvm_v32f16_ty, llvm_i32_ty, llvm_i32_ty],
                              [IntrNoMem, ImmArg<ArgIndex<4>>]>;
def int_x86_avx10_mask_vcvtbiasph2bf8128 : ClangBuiltin<"__builtin_ia32_vcvtbiasph2bf8_128_mask">,
        DefaultAttrsIntrinsic<[llvm_v16i8_ty], [llvm_v16i8_ty, llvm_v8f16_ty, llvm_v16i8_ty, llvm_i8_ty],
                              [IntrNoMem]>;
def int_x86_avx10_mask_vcvtbiasph2bf8256 : ClangBuiltin<"__builtin_ia32_vcvtbiasph2bf8_256_mask">,
        DefaultAttrsIntrinsic<[llvm_v16i8_ty], [llvm_v32i8_ty, llvm_v16f16_ty, llvm_v16i8_ty, llvm_i16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_mask_vcvtbiasph2bf8512 : ClangBuiltin<"__builtin_ia32_vcvtbiasph2bf8_512_mask">,
        DefaultAttrsIntrinsic<[llvm_v32i8_ty], [llvm_v64i8_ty, llvm_v32f16_ty, llvm_v32i8_ty, llvm_i32_ty],
                              [IntrNoMem]>;
def int_x86_avx10_mask_vcvtbiasph2bf8s128 : ClangBuiltin<"__builtin_ia32_vcvtbiasph2bf8s_128_mask">,
        DefaultAttrsIntrinsic<[llvm_v16i8_ty], [llvm_v16i8_ty, llvm_v8f16_ty, llvm_v16i8_ty, llvm_i8_ty],
                              [IntrNoMem]>;
def int_x86_avx10_mask_vcvtbiasph2bf8s256 : ClangBuiltin<"__builtin_ia32_vcvtbiasph2bf8s_256_mask">,
        DefaultAttrsIntrinsic<[llvm_v16i8_ty], [llvm_v32i8_ty, llvm_v16f16_ty, llvm_v16i8_ty, llvm_i16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_mask_vcvtbiasph2bf8s512 : ClangBuiltin<"__builtin_ia32_vcvtbiasph2bf8s_512_mask">,
        DefaultAttrsIntrinsic<[llvm_v32i8_ty], [llvm_v64i8_ty, llvm_v32f16_ty, llvm_v32i8_ty, llvm_i32_ty],
                              [IntrNoMem]>;
def int_x86_avx10_mask_vcvtbiasph2hf8128 : ClangBuiltin<"__builtin_ia32_vcvtbiasph2hf8_128_mask">,
        DefaultAttrsIntrinsic<[llvm_v16i8_ty], [llvm_v16i8_ty, llvm_v8f16_ty, llvm_v16i8_ty, llvm_i8_ty],
                              [IntrNoMem]>;
def int_x86_avx10_mask_vcvtbiasph2hf8256 : ClangBuiltin<"__builtin_ia32_vcvtbiasph2hf8_256_mask">,
        DefaultAttrsIntrinsic<[llvm_v16i8_ty], [llvm_v32i8_ty, llvm_v16f16_ty, llvm_v16i8_ty, llvm_i16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_mask_vcvtbiasph2hf8512 : ClangBuiltin<"__builtin_ia32_vcvtbiasph2hf8_512_mask">,
        DefaultAttrsIntrinsic<[llvm_v32i8_ty], [llvm_v64i8_ty, llvm_v32f16_ty, llvm_v32i8_ty, llvm_i32_ty],
                              [IntrNoMem]>;
def int_x86_avx10_mask_vcvtbiasph2hf8s128 : ClangBuiltin<"__builtin_ia32_vcvtbiasph2hf8s_128_mask">,
        DefaultAttrsIntrinsic<[llvm_v16i8_ty], [llvm_v16i8_ty, llvm_v8f16_ty, llvm_v16i8_ty, llvm_i8_ty],
                              [IntrNoMem]>;
def int_x86_avx10_mask_vcvtbiasph2hf8s256 : ClangBuiltin<"__builtin_ia32_vcvtbiasph2hf8s_256_mask">,
        DefaultAttrsIntrinsic<[llvm_v16i8_ty], [llvm_v32i8_ty, llvm_v16f16_ty, llvm_v16i8_ty, llvm_i16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_mask_vcvtbiasph2hf8s512 : ClangBuiltin<"__builtin_ia32_vcvtbiasph2hf8s_512_mask">,
        DefaultAttrsIntrinsic<[llvm_v32i8_ty], [llvm_v64i8_ty, llvm_v32f16_ty, llvm_v32i8_ty, llvm_i32_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vcvt2ph2bf8128 : ClangBuiltin<"__builtin_ia32_vcvt2ph2bf8_128">,
        DefaultAttrsIntrinsic<[llvm_v16i8_ty], [llvm_v8f16_ty, llvm_v8f16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vcvt2ph2bf8256 : ClangBuiltin<"__builtin_ia32_vcvt2ph2bf8_256">,
        DefaultAttrsIntrinsic<[llvm_v32i8_ty], [llvm_v16f16_ty, llvm_v16f16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vcvt2ph2bf8512 : ClangBuiltin<"__builtin_ia32_vcvt2ph2bf8_512">,
        DefaultAttrsIntrinsic<[llvm_v64i8_ty], [llvm_v32f16_ty, llvm_v32f16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vcvt2ph2bf8s128 : ClangBuiltin<"__builtin_ia32_vcvt2ph2bf8s_128">,
        DefaultAttrsIntrinsic<[llvm_v16i8_ty], [llvm_v8f16_ty, llvm_v8f16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vcvt2ph2bf8s256 : ClangBuiltin<"__builtin_ia32_vcvt2ph2bf8s_256">,
        DefaultAttrsIntrinsic<[llvm_v32i8_ty], [llvm_v16f16_ty, llvm_v16f16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vcvt2ph2bf8s512 : ClangBuiltin<"__builtin_ia32_vcvt2ph2bf8s_512">,
        DefaultAttrsIntrinsic<[llvm_v64i8_ty], [llvm_v32f16_ty, llvm_v32f16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vcvt2ph2hf8128 : ClangBuiltin<"__builtin_ia32_vcvt2ph2hf8_128">,
        DefaultAttrsIntrinsic<[llvm_v16i8_ty], [llvm_v8f16_ty, llvm_v8f16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vcvt2ph2hf8256 : ClangBuiltin<"__builtin_ia32_vcvt2ph2hf8_256">,
        DefaultAttrsIntrinsic<[llvm_v32i8_ty], [llvm_v16f16_ty, llvm_v16f16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vcvt2ph2hf8512 : ClangBuiltin<"__builtin_ia32_vcvt2ph2hf8_512">,
        DefaultAttrsIntrinsic<[llvm_v64i8_ty], [llvm_v32f16_ty, llvm_v32f16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vcvt2ph2hf8s128 : ClangBuiltin<"__builtin_ia32_vcvt2ph2hf8s_128">,
        DefaultAttrsIntrinsic<[llvm_v16i8_ty], [llvm_v8f16_ty, llvm_v8f16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vcvt2ph2hf8s256 : ClangBuiltin<"__builtin_ia32_vcvt2ph2hf8s_256">,
        DefaultAttrsIntrinsic<[llvm_v32i8_ty], [llvm_v16f16_ty, llvm_v16f16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vcvt2ph2hf8s512 : ClangBuiltin<"__builtin_ia32_vcvt2ph2hf8s_512">,
        DefaultAttrsIntrinsic<[llvm_v64i8_ty], [llvm_v32f16_ty, llvm_v32f16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_mask_vcvthf82ph128 : ClangBuiltin<"__builtin_ia32_vcvthf8_2ph128_mask">,
        DefaultAttrsIntrinsic<[llvm_v8f16_ty], [llvm_v16i8_ty, llvm_v8f16_ty, llvm_i8_ty],
                              [IntrNoMem]>;
def int_x86_avx10_mask_vcvthf82ph256 : ClangBuiltin<"__builtin_ia32_vcvthf8_2ph256_mask">,
        DefaultAttrsIntrinsic<[llvm_v16f16_ty], [llvm_v16i8_ty, llvm_v16f16_ty, llvm_i16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_mask_vcvthf82ph512 : ClangBuiltin<"__builtin_ia32_vcvthf8_2ph512_mask">,
        DefaultAttrsIntrinsic<[llvm_v32f16_ty], [llvm_v32i8_ty, llvm_v32f16_ty, llvm_i32_ty],
                              [IntrNoMem]>;
def int_x86_avx10_mask_vcvtph2bf8128 : ClangBuiltin<"__builtin_ia32_vcvtph2bf8_128_mask">,
        DefaultAttrsIntrinsic<[llvm_v16i8_ty], [llvm_v8f16_ty, llvm_v16i8_ty, llvm_i8_ty],
                              [IntrNoMem]>;
def int_x86_avx10_mask_vcvtph2bf8256 : ClangBuiltin<"__builtin_ia32_vcvtph2bf8_256_mask">,
        DefaultAttrsIntrinsic<[llvm_v16i8_ty], [llvm_v16f16_ty, llvm_v16i8_ty, llvm_i16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_mask_vcvtph2bf8512 : ClangBuiltin<"__builtin_ia32_vcvtph2bf8_512_mask">,
        DefaultAttrsIntrinsic<[llvm_v32i8_ty], [llvm_v32f16_ty, llvm_v32i8_ty, llvm_i32_ty],
                              [IntrNoMem]>;
def int_x86_avx10_mask_vcvtph2bf8s128 : ClangBuiltin<"__builtin_ia32_vcvtph2bf8s_128_mask">,
        DefaultAttrsIntrinsic<[llvm_v16i8_ty], [llvm_v8f16_ty, llvm_v16i8_ty, llvm_i8_ty],
                              [IntrNoMem]>;
def int_x86_avx10_mask_vcvtph2bf8s256 : ClangBuiltin<"__builtin_ia32_vcvtph2bf8s_256_mask">,
        DefaultAttrsIntrinsic<[llvm_v16i8_ty], [llvm_v16f16_ty, llvm_v16i8_ty, llvm_i16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_mask_vcvtph2bf8s512 : ClangBuiltin<"__builtin_ia32_vcvtph2bf8s_512_mask">,
        DefaultAttrsIntrinsic<[llvm_v32i8_ty], [llvm_v32f16_ty, llvm_v32i8_ty, llvm_i32_ty],
                              [IntrNoMem]>;
def int_x86_avx10_mask_vcvtph2hf8128 : ClangBuiltin<"__builtin_ia32_vcvtph2hf8_128_mask">,
        DefaultAttrsIntrinsic<[llvm_v16i8_ty], [llvm_v8f16_ty, llvm_v16i8_ty, llvm_i8_ty],
                              [IntrNoMem]>;
def int_x86_avx10_mask_vcvtph2hf8256 : ClangBuiltin<"__builtin_ia32_vcvtph2hf8_256_mask">,
        DefaultAttrsIntrinsic<[llvm_v16i8_ty], [llvm_v16f16_ty, llvm_v16i8_ty, llvm_i16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_mask_vcvtph2hf8512 : ClangBuiltin<"__builtin_ia32_vcvtph2hf8_512_mask">,
        DefaultAttrsIntrinsic<[llvm_v32i8_ty], [llvm_v32f16_ty, llvm_v32i8_ty, llvm_i32_ty],
                              [IntrNoMem]>;
def int_x86_avx10_mask_vcvtph2hf8s128 : ClangBuiltin<"__builtin_ia32_vcvtph2hf8s_128_mask">,
        DefaultAttrsIntrinsic<[llvm_v16i8_ty], [llvm_v8f16_ty, llvm_v16i8_ty, llvm_i8_ty],
                              [IntrNoMem]>;
def int_x86_avx10_mask_vcvtph2hf8s256 : ClangBuiltin<"__builtin_ia32_vcvtph2hf8s_256_mask">,
        DefaultAttrsIntrinsic<[llvm_v16i8_ty], [llvm_v16f16_ty, llvm_v16i8_ty, llvm_i16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_mask_vcvtph2hf8s512 : ClangBuiltin<"__builtin_ia32_vcvtph2hf8s_512_mask">,
        DefaultAttrsIntrinsic<[llvm_v32i8_ty], [llvm_v32f16_ty, llvm_v32i8_ty, llvm_i32_ty],
                              [IntrNoMem]>;
}

//===----------------------------------------------------------------------===//
let TargetPrefix = "x86" in {
def int_x86_avx10_vaddbf16512 : ClangBuiltin<"__builtin_ia32_vaddbf16512">,
        DefaultAttrsIntrinsic<[llvm_v32bf16_ty], [llvm_v32bf16_ty, llvm_v32bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vaddbf16256 : ClangBuiltin<"__builtin_ia32_vaddbf16256">,
        DefaultAttrsIntrinsic<[llvm_v16bf16_ty], [llvm_v16bf16_ty, llvm_v16bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vaddbf16128 : ClangBuiltin<"__builtin_ia32_vaddbf16128">,
        DefaultAttrsIntrinsic<[llvm_v8bf16_ty], [llvm_v8bf16_ty, llvm_v8bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vsubbf16512 : ClangBuiltin<"__builtin_ia32_vsubbf16512">,
        DefaultAttrsIntrinsic<[llvm_v32bf16_ty], [llvm_v32bf16_ty, llvm_v32bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vsubbf16256 : ClangBuiltin<"__builtin_ia32_vsubbf16256">,
        DefaultAttrsIntrinsic<[llvm_v16bf16_ty], [llvm_v16bf16_ty, llvm_v16bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vsubbf16128 : ClangBuiltin<"__builtin_ia32_vsubbf16128">,
        DefaultAttrsIntrinsic<[llvm_v8bf16_ty], [llvm_v8bf16_ty, llvm_v8bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vmulbf16512 : ClangBuiltin<"__builtin_ia32_vmulbf16512">,
        DefaultAttrsIntrinsic<[llvm_v32bf16_ty], [llvm_v32bf16_ty, llvm_v32bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vmulbf16256 : ClangBuiltin<"__builtin_ia32_vmulbf16256">,
        DefaultAttrsIntrinsic<[llvm_v16bf16_ty], [llvm_v16bf16_ty, llvm_v16bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vmulbf16128 : ClangBuiltin<"__builtin_ia32_vmulbf16128">,
        DefaultAttrsIntrinsic<[llvm_v8bf16_ty], [llvm_v8bf16_ty, llvm_v8bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vdivbf16512 : ClangBuiltin<"__builtin_ia32_vdivbf16512">,
        DefaultAttrsIntrinsic<[llvm_v32bf16_ty], [llvm_v32bf16_ty, llvm_v32bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vdivbf16256 : ClangBuiltin<"__builtin_ia32_vdivbf16256">,
        DefaultAttrsIntrinsic<[llvm_v16bf16_ty], [llvm_v16bf16_ty, llvm_v16bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vdivbf16128 : ClangBuiltin<"__builtin_ia32_vdivbf16128">,
        DefaultAttrsIntrinsic<[llvm_v8bf16_ty], [llvm_v8bf16_ty, llvm_v8bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vmaxbf16512 : ClangBuiltin<"__builtin_ia32_vmaxbf16512">,
        DefaultAttrsIntrinsic<[llvm_v32bf16_ty], [llvm_v32bf16_ty, llvm_v32bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vmaxbf16256 : ClangBuiltin<"__builtin_ia32_vmaxbf16256">,
        DefaultAttrsIntrinsic<[llvm_v16bf16_ty], [llvm_v16bf16_ty, llvm_v16bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vmaxbf16128 : ClangBuiltin<"__builtin_ia32_vmaxbf16128">,
        DefaultAttrsIntrinsic<[llvm_v8bf16_ty], [llvm_v8bf16_ty, llvm_v8bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vminbf16512 : ClangBuiltin<"__builtin_ia32_vminbf16512">,
        DefaultAttrsIntrinsic<[llvm_v32bf16_ty], [llvm_v32bf16_ty, llvm_v32bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vminbf16256 : ClangBuiltin<"__builtin_ia32_vminbf16256">,
        DefaultAttrsIntrinsic<[llvm_v16bf16_ty], [llvm_v16bf16_ty, llvm_v16bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vminbf16128 : ClangBuiltin<"__builtin_ia32_vminbf16128">,
        DefaultAttrsIntrinsic<[llvm_v8bf16_ty], [llvm_v8bf16_ty, llvm_v8bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vcomisbf16eq : ClangBuiltin<"__builtin_ia32_vcomisbf16eq">,
        DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v8bf16_ty, llvm_v8bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vcomisbf16lt : ClangBuiltin<"__builtin_ia32_vcomisbf16lt">,
        DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v8bf16_ty,llvm_v8bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vcomisbf16le : ClangBuiltin<"__builtin_ia32_vcomisbf16le">,
        DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v8bf16_ty, llvm_v8bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vcomisbf16gt : ClangBuiltin<"__builtin_ia32_vcomisbf16gt">,
        DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v8bf16_ty, llvm_v8bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vcomisbf16ge : ClangBuiltin<"__builtin_ia32_vcomisbf16ge">,
        DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v8bf16_ty, llvm_v8bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vcomisbf16neq : ClangBuiltin<"__builtin_ia32_vcomisbf16neq">,
        DefaultAttrsIntrinsic<[llvm_i32_ty], [llvm_v8bf16_ty, llvm_v8bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_mask_rsqrt_bf16_128 : ClangBuiltin<"__builtin_ia32_vrsqrtbf16128_mask">,
        DefaultAttrsIntrinsic<[llvm_v8bf16_ty], [llvm_v8bf16_ty, llvm_v8bf16_ty, llvm_i8_ty],
                              [IntrNoMem]>;
def int_x86_avx10_mask_rsqrt_bf16_256 : ClangBuiltin<"__builtin_ia32_vrsqrtbf16256_mask">,
        DefaultAttrsIntrinsic<[llvm_v16bf16_ty], [llvm_v16bf16_ty, llvm_v16bf16_ty, llvm_i16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_mask_rsqrt_bf16_512 : ClangBuiltin<"__builtin_ia32_vrsqrtbf16512_mask">,
        DefaultAttrsIntrinsic<[llvm_v32bf16_ty], [llvm_v32bf16_ty, llvm_v32bf16_ty, llvm_i32_ty],
                              [IntrNoMem]>;
def int_x86_avx10_mask_rcp_bf16_128 : ClangBuiltin<"__builtin_ia32_vrcpbf16128_mask">,
        DefaultAttrsIntrinsic<[llvm_v8bf16_ty], [llvm_v8bf16_ty, llvm_v8bf16_ty, llvm_i8_ty],
                              [IntrNoMem]>;
def int_x86_avx10_mask_rcp_bf16_256 : ClangBuiltin<"__builtin_ia32_vrcpbf16256_mask">,
        DefaultAttrsIntrinsic<[llvm_v16bf16_ty], [llvm_v16bf16_ty, llvm_v16bf16_ty, llvm_i16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_mask_rcp_bf16_512 : ClangBuiltin<"__builtin_ia32_vrcpbf16512_mask">,
        DefaultAttrsIntrinsic<[llvm_v32bf16_ty], [llvm_v32bf16_ty, llvm_v32bf16_ty, llvm_i32_ty],
                              [IntrNoMem]>;
def int_x86_avx10_mask_reduce_bf16_128 : ClangBuiltin<"__builtin_ia32_vreducebf16128_mask">,
        DefaultAttrsIntrinsic<[llvm_v8bf16_ty], [llvm_v8bf16_ty, llvm_i32_ty, llvm_v8bf16_ty, llvm_i8_ty],
                              [IntrNoMem, ImmArg<ArgIndex<1>>]>;
def int_x86_avx10_mask_reduce_bf16_256 : ClangBuiltin<"__builtin_ia32_vreducebf16256_mask">,
        DefaultAttrsIntrinsic<[llvm_v16bf16_ty], [llvm_v16bf16_ty, llvm_i32_ty, llvm_v16bf16_ty, llvm_i16_ty],
                              [IntrNoMem, ImmArg<ArgIndex<1>>]>;
def int_x86_avx10_mask_reduce_bf16_512 : ClangBuiltin<"__builtin_ia32_vreducebf16512_mask">,
        DefaultAttrsIntrinsic<[llvm_v32bf16_ty], [llvm_v32bf16_ty, llvm_i32_ty, llvm_v32bf16_ty, llvm_i32_ty],
                              [IntrNoMem, ImmArg<ArgIndex<1>>]>;
def int_x86_avx10_fpclass_bf16_128 :
        DefaultAttrsIntrinsic<[llvm_v8i1_ty], [llvm_v8bf16_ty, llvm_i32_ty],
                              [IntrNoMem, ImmArg<ArgIndex<1>>]>;
def int_x86_avx10_fpclass_bf16_256 :
        DefaultAttrsIntrinsic<[llvm_v16i1_ty], [llvm_v16bf16_ty, llvm_i32_ty],
                              [IntrNoMem, ImmArg<ArgIndex<1>>]>;
def int_x86_avx10_fpclass_bf16_512 :
        DefaultAttrsIntrinsic<[llvm_v32i1_ty], [llvm_v32bf16_ty, llvm_i32_ty],
                              [IntrNoMem, ImmArg<ArgIndex<1>>]>;
def int_x86_avx10_mask_getexp_bf16_128 : ClangBuiltin<"__builtin_ia32_vgetexpbf16128_mask">,
        DefaultAttrsIntrinsic<[llvm_v8bf16_ty], [llvm_v8bf16_ty, llvm_v8bf16_ty, llvm_i8_ty],
                              [IntrNoMem]>;
def int_x86_avx10_mask_getexp_bf16_256 : ClangBuiltin<"__builtin_ia32_vgetexpbf16256_mask">,
        DefaultAttrsIntrinsic<[llvm_v16bf16_ty], [llvm_v16bf16_ty, llvm_v16bf16_ty, llvm_i16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_mask_getexp_bf16_512 : ClangBuiltin<"__builtin_ia32_vgetexpbf16512_mask">,
        DefaultAttrsIntrinsic<[llvm_v32bf16_ty], [llvm_v32bf16_ty, llvm_v32bf16_ty, llvm_i32_ty],
                              [IntrNoMem]>;
def int_x86_avx10_mask_getmant_bf16_128 : ClangBuiltin<"__builtin_ia32_vgetmantbf16128_mask">,
        DefaultAttrsIntrinsic<[llvm_v8bf16_ty], [llvm_v8bf16_ty, llvm_i32_ty, llvm_v8bf16_ty, llvm_i8_ty],
                              [IntrNoMem, ImmArg<ArgIndex<1>>]>;
def int_x86_avx10_mask_getmant_bf16_256 : ClangBuiltin<"__builtin_ia32_vgetmantbf16256_mask">,
        DefaultAttrsIntrinsic<[llvm_v16bf16_ty], [llvm_v16bf16_ty, llvm_i32_ty, llvm_v16bf16_ty, llvm_i16_ty],
                              [IntrNoMem, ImmArg<ArgIndex<1>>]>;
def int_x86_avx10_mask_getmant_bf16_512 : ClangBuiltin<"__builtin_ia32_vgetmantbf16512_mask">,
        DefaultAttrsIntrinsic<[llvm_v32bf16_ty], [llvm_v32bf16_ty, llvm_i32_ty, llvm_v32bf16_ty, llvm_i32_ty],
                              [IntrNoMem, ImmArg<ArgIndex<1>>]>;
def int_x86_avx10_mask_rndscale_bf16_128 : ClangBuiltin<"__builtin_ia32_vrndscalebf16_128_mask">,
        DefaultAttrsIntrinsic<[llvm_v8bf16_ty], [llvm_v8bf16_ty, llvm_i32_ty, llvm_v8bf16_ty, llvm_i8_ty],
                              [IntrNoMem, ImmArg<ArgIndex<1>>]>;
def int_x86_avx10_mask_rndscale_bf16_256 : ClangBuiltin<"__builtin_ia32_vrndscalebf16_256_mask">,
        DefaultAttrsIntrinsic<[llvm_v16bf16_ty], [llvm_v16bf16_ty, llvm_i32_ty, llvm_v16bf16_ty, llvm_i16_ty],
                              [IntrNoMem, ImmArg<ArgIndex<1>>]>;
def int_x86_avx10_mask_rndscale_bf16_512 : ClangBuiltin<"__builtin_ia32_vrndscalebf16_mask">,
        DefaultAttrsIntrinsic<[llvm_v32bf16_ty], [llvm_v32bf16_ty, llvm_i32_ty, llvm_v32bf16_ty, llvm_i32_ty],
                              [IntrNoMem, ImmArg<ArgIndex<1>>]>;
def int_x86_avx10_mask_scalef_bf16_128 : ClangBuiltin<"__builtin_ia32_vscalefbf16128_mask">,
        DefaultAttrsIntrinsic<[llvm_v8bf16_ty], [llvm_v8bf16_ty, llvm_v8bf16_ty, llvm_v8bf16_ty, llvm_i8_ty],
                              [IntrNoMem]>;
def int_x86_avx10_mask_scalef_bf16_256 : ClangBuiltin<"__builtin_ia32_vscalefbf16256_mask">,
        DefaultAttrsIntrinsic<[llvm_v16bf16_ty], [llvm_v16bf16_ty, llvm_v16bf16_ty, llvm_v16bf16_ty, llvm_i16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_mask_scalef_bf16_512 : ClangBuiltin<"__builtin_ia32_vscalefbf16512_mask">,
        DefaultAttrsIntrinsic<[llvm_v32bf16_ty], [llvm_v32bf16_ty, llvm_v32bf16_ty, llvm_v32bf16_ty, llvm_i32_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vfmadd213bf16256 : ClangBuiltin<"__builtin_ia32_vfmadd213bf16256">,
        DefaultAttrsIntrinsic<[llvm_v16bf16_ty], [llvm_v16bf16_ty, llvm_v16bf16_ty, llvm_v16bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vfmadd213bf16128 : ClangBuiltin<"__builtin_ia32_vfmadd213bf16128">,
        DefaultAttrsIntrinsic<[llvm_v8bf16_ty], [llvm_v8bf16_ty, llvm_v8bf16_ty, llvm_v8bf16_ty ],
                              [IntrNoMem]>;
def int_x86_avx10_vfmadd132bf16512 : ClangBuiltin<"__builtin_ia32_vfmadd132bf16512">,
        DefaultAttrsIntrinsic<[llvm_v32bf16_ty], [llvm_v32bf16_ty, llvm_v32bf16_ty, llvm_v32bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vfmadd132bf16256 : ClangBuiltin<"__builtin_ia32_vfmadd132bf16256">,
        DefaultAttrsIntrinsic<[llvm_v16bf16_ty], [llvm_v16bf16_ty, llvm_v16bf16_ty, llvm_v16bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vfmadd132bf16128 : ClangBuiltin<"__builtin_ia32_vfmadd132bf16128">,
        DefaultAttrsIntrinsic<[llvm_v8bf16_ty], [llvm_v8bf16_ty, llvm_v8bf16_ty, llvm_v8bf16_ty ],
                              [IntrNoMem]>;
def int_x86_avx10_vfmadd231bf16512 : ClangBuiltin<"__builtin_ia32_vfmadd231bf16512">,
        DefaultAttrsIntrinsic<[llvm_v32bf16_ty], [llvm_v32bf16_ty, llvm_v32bf16_ty, llvm_v32bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vfmadd231bf16256 : ClangBuiltin<"__builtin_ia32_vfmadd231bf16256">,
        DefaultAttrsIntrinsic<[llvm_v16bf16_ty], [llvm_v16bf16_ty, llvm_v16bf16_ty, llvm_v16bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vfmadd231bf16128 : ClangBuiltin<"__builtin_ia32_vfmadd231bf16128">,
        DefaultAttrsIntrinsic<[llvm_v8bf16_ty], [llvm_v8bf16_ty, llvm_v8bf16_ty, llvm_v8bf16_ty ],
                              [IntrNoMem]>;
def int_x86_avx10_vfmsub213bf16512 : ClangBuiltin<"__builtin_ia32_vfmsub213bf16512">,
        DefaultAttrsIntrinsic<[llvm_v32bf16_ty], [llvm_v32bf16_ty, llvm_v32bf16_ty, llvm_v32bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vfmsub213bf16256 : ClangBuiltin<"__builtin_ia32_vfmsub213bf16256">,
        DefaultAttrsIntrinsic<[llvm_v16bf16_ty], [llvm_v16bf16_ty, llvm_v16bf16_ty, llvm_v16bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vfmsub213bf16128 : ClangBuiltin<"__builtin_ia32_vfmsub213bf16128">,
        DefaultAttrsIntrinsic<[llvm_v8bf16_ty], [llvm_v8bf16_ty, llvm_v8bf16_ty, llvm_v8bf16_ty ],
                              [IntrNoMem]>;
def int_x86_avx10_vfmsub132bf16512 : ClangBuiltin<"__builtin_ia32_vfmsub132bf16512">,
        DefaultAttrsIntrinsic<[llvm_v32bf16_ty], [llvm_v32bf16_ty, llvm_v32bf16_ty, llvm_v32bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vfmsub132bf16256 : ClangBuiltin<"__builtin_ia32_vfmsub132bf16256">,
        DefaultAttrsIntrinsic<[llvm_v16bf16_ty], [llvm_v16bf16_ty, llvm_v16bf16_ty, llvm_v16bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vfmsub132bf16128 : ClangBuiltin<"__builtin_ia32_vfmsub132bf16128">,
        DefaultAttrsIntrinsic<[llvm_v8bf16_ty], [llvm_v8bf16_ty, llvm_v8bf16_ty, llvm_v8bf16_ty ],
                              [IntrNoMem]>;
def int_x86_avx10_vfmsub231bf16512 : ClangBuiltin<"__builtin_ia32_vfmsub231bf16512">,
        DefaultAttrsIntrinsic<[llvm_v32bf16_ty], [llvm_v32bf16_ty, llvm_v32bf16_ty, llvm_v32bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vfmsub231bf16256 : ClangBuiltin<"__builtin_ia32_vfmsub231bf16256">,
        DefaultAttrsIntrinsic<[llvm_v16bf16_ty], [llvm_v16bf16_ty, llvm_v16bf16_ty, llvm_v16bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vfmsub231bf16128 : ClangBuiltin<"__builtin_ia32_vfmsub231bf16128">,
        DefaultAttrsIntrinsic<[llvm_v8bf16_ty], [llvm_v8bf16_ty, llvm_v8bf16_ty, llvm_v8bf16_ty ],
                              [IntrNoMem]>;
def int_x86_avx10_vfnmadd213bf16512 : ClangBuiltin<"__builtin_ia32_vfnmadd213bf16512">,
        DefaultAttrsIntrinsic<[llvm_v32bf16_ty], [llvm_v32bf16_ty, llvm_v32bf16_ty, llvm_v32bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vfnmadd213bf16256 : ClangBuiltin<"__builtin_ia32_vfnmadd213bf16256">,
        DefaultAttrsIntrinsic<[llvm_v16bf16_ty], [llvm_v16bf16_ty, llvm_v16bf16_ty, llvm_v16bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vfnmadd213bf16128 : ClangBuiltin<"__builtin_ia32_vfnmadd213bf16128">,
        DefaultAttrsIntrinsic<[llvm_v8bf16_ty], [llvm_v8bf16_ty, llvm_v8bf16_ty, llvm_v8bf16_ty ],
                              [IntrNoMem]>;
def int_x86_avx10_vfnmadd132bf16512 : ClangBuiltin<"__builtin_ia32_vfnmadd132bf16512">,
        DefaultAttrsIntrinsic<[llvm_v32bf16_ty], [llvm_v32bf16_ty, llvm_v32bf16_ty, llvm_v32bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vfnmadd132bf16256 : ClangBuiltin<"__builtin_ia32_vfnmadd132bf16256">,
        DefaultAttrsIntrinsic<[llvm_v16bf16_ty], [llvm_v16bf16_ty, llvm_v16bf16_ty, llvm_v16bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vfnmadd132bf16128 : ClangBuiltin<"__builtin_ia32_vfnmadd132bf16128">,
        DefaultAttrsIntrinsic<[llvm_v8bf16_ty], [llvm_v8bf16_ty, llvm_v8bf16_ty, llvm_v8bf16_ty ],
                              [IntrNoMem]>;
def int_x86_avx10_vfnmadd231bf16512 : ClangBuiltin<"__builtin_ia32_vfnmadd231bf16512">,
        DefaultAttrsIntrinsic<[llvm_v32bf16_ty], [llvm_v32bf16_ty, llvm_v32bf16_ty, llvm_v32bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vfnmadd231bf16256 : ClangBuiltin<"__builtin_ia32_vfnmadd231bf16256">,
        DefaultAttrsIntrinsic<[llvm_v16bf16_ty], [llvm_v16bf16_ty, llvm_v16bf16_ty, llvm_v16bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vfnmadd231bf16128 : ClangBuiltin<"__builtin_ia32_vfnmadd231bf16128">,
        DefaultAttrsIntrinsic<[llvm_v8bf16_ty], [llvm_v8bf16_ty, llvm_v8bf16_ty, llvm_v8bf16_ty ],
                              [IntrNoMem]>;
def int_x86_avx10_vfnmsub213bf16512 : ClangBuiltin<"__builtin_ia32_vfnmsub213bf16512">,
        DefaultAttrsIntrinsic<[llvm_v32bf16_ty], [llvm_v32bf16_ty, llvm_v32bf16_ty, llvm_v32bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vfnmsub213bf16256 : ClangBuiltin<"__builtin_ia32_vfnmsub213bf16256">,
        DefaultAttrsIntrinsic<[llvm_v16bf16_ty], [llvm_v16bf16_ty, llvm_v16bf16_ty, llvm_v16bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vfnmsub213bf16128 : ClangBuiltin<"__builtin_ia32_vfnmsub213bf16128">,
        DefaultAttrsIntrinsic<[llvm_v8bf16_ty], [llvm_v8bf16_ty, llvm_v8bf16_ty, llvm_v8bf16_ty ],
                              [IntrNoMem]>;
def int_x86_avx10_vfnmsub132bf16512 : ClangBuiltin<"__builtin_ia32_vfnmsub132bf16512">,
        DefaultAttrsIntrinsic<[llvm_v32bf16_ty], [llvm_v32bf16_ty, llvm_v32bf16_ty, llvm_v32bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vfnmsub132bf16256 : ClangBuiltin<"__builtin_ia32_vfnmsub132bf16256">,
        DefaultAttrsIntrinsic<[llvm_v16bf16_ty], [llvm_v16bf16_ty, llvm_v16bf16_ty, llvm_v16bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vfnmsub132bf16128 : ClangBuiltin<"__builtin_ia32_vfnmsub132bf16128">,
        DefaultAttrsIntrinsic<[llvm_v8bf16_ty], [llvm_v8bf16_ty, llvm_v8bf16_ty, llvm_v8bf16_ty ],
                              [IntrNoMem]>;
def int_x86_avx10_vfnmsub231bf16512 : ClangBuiltin<"__builtin_ia32_vfnmsub231bf16512">,
        DefaultAttrsIntrinsic<[llvm_v32bf16_ty], [llvm_v32bf16_ty, llvm_v32bf16_ty, llvm_v32bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vfnmsub231bf16256 : ClangBuiltin<"__builtin_ia32_vfnmsub231bf16256">,
        DefaultAttrsIntrinsic<[llvm_v16bf16_ty], [llvm_v16bf16_ty, llvm_v16bf16_ty, llvm_v16bf16_ty],
                              [IntrNoMem]>;
def int_x86_avx10_vfnmsub231bf16128 : ClangBuiltin<"__builtin_ia32_vfnmsub231bf16128">,
        DefaultAttrsIntrinsic<[llvm_v8bf16_ty], [llvm_v8bf16_ty, llvm_v8bf16_ty, llvm_v8bf16_ty ],
                              [IntrNoMem]>;
}

let TargetPrefix = "x86" in {
def int_x86_avx10_vmovrsb128 : ClangBuiltin<"__builtin_ia32_vmovrsb128">,
        DefaultAttrsIntrinsic<[llvm_v16i8_ty], [llvm_ptr_ty],
                  [IntrReadMem]>;
def int_x86_avx10_vmovrsb256 : ClangBuiltin<"__builtin_ia32_vmovrsb256">,
        DefaultAttrsIntrinsic<[llvm_v32i8_ty], [llvm_ptr_ty],
                  [IntrReadMem]>;
def int_x86_avx10_vmovrsb512 : ClangBuiltin<"__builtin_ia32_vmovrsb512">,
        DefaultAttrsIntrinsic<[llvm_v64i8_ty], [llvm_ptr_ty],
                  [IntrReadMem]>;
def int_x86_avx10_vmovrsd128 : ClangBuiltin<"__builtin_ia32_vmovrsd128">,
        DefaultAttrsIntrinsic<[llvm_v4i32_ty], [llvm_ptr_ty],
                  [IntrReadMem]>;
def int_x86_avx10_vmovrsd256 : ClangBuiltin<"__builtin_ia32_vmovrsd256">,
        DefaultAttrsIntrinsic<[llvm_v8i32_ty], [llvm_ptr_ty],
                  [IntrReadMem]>;
def int_x86_avx10_vmovrsd512 : ClangBuiltin<"__builtin_ia32_vmovrsd512">,
        DefaultAttrsIntrinsic<[llvm_v16i32_ty], [llvm_ptr_ty],
                  [IntrReadMem]>;
def int_x86_avx10_vmovrsq128 : ClangBuiltin<"__builtin_ia32_vmovrsq128">,
        DefaultAttrsIntrinsic<[llvm_v2i64_ty], [llvm_ptr_ty],
                  [IntrReadMem]>;
def int_x86_avx10_vmovrsq256 : ClangBuiltin<"__builtin_ia32_vmovrsq256">,
        DefaultAttrsIntrinsic<[llvm_v4i64_ty], [llvm_ptr_ty],
                  [IntrReadMem]>;
def int_x86_avx10_vmovrsq512 : ClangBuiltin<"__builtin_ia32_vmovrsq512">,
        DefaultAttrsIntrinsic<[llvm_v8i64_ty], [llvm_ptr_ty],
                  [IntrReadMem]>;
def int_x86_avx10_vmovrsw128 : ClangBuiltin<"__builtin_ia32_vmovrsw128">,
        DefaultAttrsIntrinsic<[llvm_v8i16_ty], [llvm_ptr_ty],
                  [IntrReadMem]>;
def int_x86_avx10_vmovrsw256 : ClangBuiltin<"__builtin_ia32_vmovrsw256">,
        DefaultAttrsIntrinsic<[llvm_v16i16_ty], [llvm_ptr_ty],
                  [IntrReadMem]>;
def int_x86_avx10_vmovrsw512 : ClangBuiltin<"__builtin_ia32_vmovrsw512">,
        DefaultAttrsIntrinsic<[llvm_v32i16_ty], [llvm_ptr_ty],
                  [IntrReadMem]>;
}

let TargetPrefix = "x86" in {
def int_x86_movrsqi : ClangBuiltin<"__builtin_ia32_movrsqi">,
        Intrinsic<[llvm_i8_ty], [llvm_ptr_ty],
                  [IntrReadMem]>;
def int_x86_movrshi : ClangBuiltin<"__builtin_ia32_movrshi">,
        Intrinsic<[llvm_i16_ty], [llvm_ptr_ty],
                  [IntrReadMem]>;
def int_x86_movrssi : ClangBuiltin<"__builtin_ia32_movrssi">,
        Intrinsic<[llvm_i32_ty], [llvm_ptr_ty],
                  [IntrReadMem]>;
def int_x86_movrsdi : ClangBuiltin<"__builtin_ia32_movrsdi">,
        Intrinsic<[llvm_i64_ty], [llvm_ptr_ty],
                  [IntrReadMem]>;
def int_x86_prefetchrs : ClangBuiltin<"__builtin_ia32_prefetchrs">,
        Intrinsic<[], [llvm_ptr_ty], []>;
}
