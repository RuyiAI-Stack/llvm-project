// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// BDL AME (Ztt v0.7) intrinsics.
//
// M, Acc, Md, and Ad are separate target extension types. Md and Ad values
// describe runtime formats, so the descriptor payload remains an i32 scalar.
// Md supports SInt/UInt4, 8, 16, and 32; FP4, FP8 E4M3/E5M2, FP16, BF16,
// FP32; and FP4/MXFP4/NVFP4/MXFP8-E4M3/MXFP8-E5M2 custom encodings. Ad
// supports SInt8/UInt8 and FP8 E4M3/E5M2 for 8-bit C transfers, plus
// SInt32/UInt32/FP16/BF16/FP32 for Acc C transfers and compute results.
// Runtime descriptor validation selects legal format combinations and
// attributes for each instruction.

class BDLAMEIntrinsic<list<LLVMType> RetTypes, list<LLVMType> ParamTypes,
                      list<IntrinsicProperty> ExtraProperties = []>
    : Intrinsic<RetTypes, ParamTypes,
                !listconcat(ExtraProperties,
                            [IntrConvergent, IntrNoCallback, IntrNoFree,
                             IntrHasSideEffects])>;

let TargetPrefix = "riscv", TargetFeatures = "xbdlame" in {
  defvar State = [IntrInaccessibleMemOnly];
  defvar Load = [IntrInaccessibleMemOrArgMemOnly,
                 IntrReadMem, IntrWrite<[InaccessibleMem]>];
  defvar Store = [IntrInaccessibleMemOrArgMemOnly,
                  IntrWriteMem, IntrRead<[InaccessibleMem]>];

  // Md and Ad are architectural descriptor registers. Their payloads are
  // separate i32 values, selected by msettyp/asettyp.
  def int_riscv_bdlame_mgettyp
      : BDLAMEIntrinsic<[llvm_i32_ty], [llvm_any_bdlame_md_ty], State>;
  def int_riscv_bdlame_msettyp
      : BDLAMEIntrinsic<[llvm_any_bdlame_md_ty],
                        [llvm_i32_ty], State>;
  def int_riscv_bdlame_agettyp
      : BDLAMEIntrinsic<[llvm_i32_ty], [llvm_any_bdlame_ad_ty], State>;
  def int_riscv_bdlame_asettyp
      : BDLAMEIntrinsic<[llvm_any_bdlame_ad_ty],
                        [llvm_i32_ty], State>;

  foreach Op = ["msettilem", "msettilek", "msettilen"] in
    def int_riscv_bdlame_#Op
        : BDLAMEIntrinsic<[llvm_anyint_ty], [LLVMMatchType<0>], State>;
  def int_riscv_bdlame_msetgroupmode
      : BDLAMEIntrinsic<[llvm_anyint_ty], [LLVMMatchType<0>]>;
  def int_riscv_bdlame_msetgroupmodei
      : BDLAMEIntrinsic<[llvm_anyint_ty], [llvm_i32_ty],
                        [ImmArg<ArgIndex<0>>,
                         RangeSet<ArgIndex<0>, [[0, 0], [2, 2]]>]>;

  // mconv.ew names the base M register. The number of consecutive destination
  // M registers is selected by the runtime source/destination descriptors.
  def int_riscv_bdlame_mconv_ew
      : BDLAMEIntrinsic<[llvm_any_bdlame_m_ty],
                        [llvm_any_bdlame_m_ty], State>;

  // The accumulator result type constrains the destination to the Acc bank.
  def int_riscv_bdlame_mmul_2d
      : BDLAMEIntrinsic<[llvm_any_bdlame_acc_ty],
                        [llvm_any_bdlame_m_ty, LLVMMatchType<1>], State>;
  def int_riscv_bdlame_mmulacc_2d
      : BDLAMEIntrinsic<[llvm_any_bdlame_acc_ty],
                        [LLVMMatchType<0>, llvm_any_bdlame_m_ty,
                         LLVMMatchType<1>], State>;
  def int_riscv_bdlame_mmulsp_2d
      : BDLAMEIntrinsic<[llvm_any_bdlame_acc_ty],
                        [llvm_any_bdlame_m_ty, LLVMMatchType<1>], State>;
  def int_riscv_bdlame_mmulspacc_2d
      : BDLAMEIntrinsic<[llvm_any_bdlame_acc_ty],
                        [LLVMMatchType<0>, llvm_any_bdlame_m_ty,
                         LLVMMatchType<1>], State>;

  // A/B memory operations access M registers. C transfers use Acc registers.
  // A and B remain separate intrinsic IDs because the role bit is encoded in
  // the instruction opcode rather than carried as a runtime operand.
  def int_riscv_bdlame_mls_st_a
      : BDLAMEIntrinsic<[llvm_any_bdlame_m_ty],
                        [llvm_ptr_ty, llvm_anyint_ty], Load>;
  def int_riscv_bdlame_mls_st_b
      : BDLAMEIntrinsic<[llvm_any_bdlame_m_ty],
                        [llvm_ptr_ty, llvm_anyint_ty], Load>;
  def int_riscv_bdlame_mls_st_c
      : BDLAMEIntrinsic<[llvm_any_bdlame_acc_ty],
                        [llvm_ptr_ty, llvm_anyint_ty], Load>;
  def int_riscv_bdlame_mss_st_a
      : BDLAMEIntrinsic<[],
                        [llvm_any_bdlame_m_ty, llvm_ptr_ty, llvm_anyint_ty],
                        Store>;
  def int_riscv_bdlame_mss_st_b
      : BDLAMEIntrinsic<[],
                        [llvm_any_bdlame_m_ty, llvm_ptr_ty, llvm_anyint_ty],
                        Store>;
  def int_riscv_bdlame_mss_st_c
      : BDLAMEIntrinsic<[],
                        [llvm_any_bdlame_acc_ty, llvm_ptr_ty,
                         llvm_anyint_ty], Store>;
  def int_riscv_bdlame_mss_tst
      : BDLAMEIntrinsic<[],
                        [llvm_any_bdlame_acc_ty, llvm_ptr_ty,
                         llvm_anyint_ty], Store>;

  foreach Op = ["mlfactor_mx", "mlfactor_nv"] in
    foreach Role = ["a", "b"] in
      def int_riscv_bdlame_#Op#_#Role
          : BDLAMEIntrinsic<[],
                            [llvm_any_bdlame_m_ty, llvm_ptr_ty,
                             llvm_anyint_ty], Load>;
  def int_riscv_bdlame_mlsparse
      : BDLAMEIntrinsic<[],
                        [llvm_any_bdlame_m_ty, llvm_ptr_ty,
                         llvm_anyint_ty], Load>;

  // The six-bit Event ID selects a fixed opcode. The selector supplies x0 as
  // rs1 for arrive, clear, and inquire. WFE's expect count supplies rs1.
  defvar EventID = [ImmArg<ArgIndex<0>>,
                    RangeSet<ArgIndex<0>, [[0, 63]]>];
  foreach Op = ["m_arrive_eventid", "m_clear_eventid", "m_inquire_eventid"] in
    def int_riscv_bdlame_#Op
        : BDLAMEIntrinsic<[], [llvm_i32_ty], EventID>;
  def int_riscv_bdlame_m_wfe_eventid
      : BDLAMEIntrinsic<[], [llvm_i32_ty, llvm_i16_ty], EventID>;
}
