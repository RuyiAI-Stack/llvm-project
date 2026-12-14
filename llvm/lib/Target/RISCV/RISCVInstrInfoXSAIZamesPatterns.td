//===-- XSAI Zames patterns --------------------------------*- tablegen -*-===//
// RISCVInstrInfoXSAIZamesPatterns.td
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// ZAMES/ZMASYNC codegen-only pseudos and SelectionDAG patterns.
//
// Ordinary load/store, mzero and mmacc go through a two-level pseudo:
//   intrinsic -> PSEUDO_XSAI_ZAMES_*_PRE -> (pre-RA: materialize cfg payload GPR)
//   -> PSEUDO_XSAI_ZAMES_* with cfg operands -> RA -> (post-RA: emit msetcfg by
//   final TR/ACC encoding) -> real ZAMES instruction.
//
// Non-transposed tile accesses reserve rs2 = x0 for whole-register transfers.
// Keep even a constant zero stride in a nonzero GPR through register allocation.
// Whole scale loads tie the incoming tile to the result to preserve its data.
//
// mmacc operand reorder: LLVM IR operands are A, B, C (the intrinsic
// overload suffix lists the C, A, B *type* sequence, not the operand order);
// the typed pseudo and real instruction use the machine order C, B, A.
//
//===----------------------------------------------------------------------===//

// Defensive second-layer immediate constraints. The ImmArg/Range intrinsic
// attributes reject out-of-range constants in the IR verifier; these leaves
// additionally prevent ISel from silently truncating an out-of-range target
// constant into the 10-bit tile field or the 3-bit config selector when the
// verifier is disabled or a transform built an illegal DAG.
def xsai_zames_tuimm10 : TImmLeaf<XLenVT, [{ return isUInt<10>(Imm); }]>;
def xsai_zames_tuimm3  : TImmLeaf<XLenVT, [{ return isUInt<3>(Imm); }]>;

let Predicates = [HasStdExtZames, IsRV64], hasSideEffects = 1, mayLoad = 1,
    mayStore = 0, isCodeGenOnly = 1 in {
  def PSEUDO_XSAI_ZAMES_MLA_A_I8_PRE
      : Pseudo<(outs XSAI_ZAMES_TileReg:$md),
               (ins GPRMemZeroOffset:$rs1, GPRNoX0:$rs2), []> {
    let Size = 12;
  }
  def PSEUDO_XSAI_ZAMES_MLB_B_I8_PRE
      : Pseudo<(outs XSAI_ZAMES_TileReg:$md),
               (ins GPRMemZeroOffset:$rs1, GPRNoX0:$rs2), []> {
    let Size = 12;
  }
  def PSEUDO_XSAI_ZAMES_MLBT_B_I8_PRE
      : Pseudo<(outs XSAI_ZAMES_TileReg:$md),
               (ins GPRMemZeroOffset:$rs1, GPR:$rs2), []> {
    let Size = 12;
  }
  def PSEUDO_XSAI_ZAMES_MLAT_A_I8_PRE
      : Pseudo<(outs XSAI_ZAMES_TileReg:$md),
               (ins GPRMemZeroOffset:$rs1, GPR:$rs2), []> {
    let Size = 12;
  }
  def PSEUDO_XSAI_ZAMES_MLC_C_I32_PRE
      : Pseudo<(outs XSAI_ZAMES_AccReg:$md),
               (ins GPRMemZeroOffset:$rs1, GPRNoX0:$rs2), []> {
    let Size = 12;
  }
  def PSEUDO_XSAI_ZAMES_MLCT_C_I32_PRE
      : Pseudo<(outs XSAI_ZAMES_AccReg:$md),
               (ins GPRMemZeroOffset:$rs1, GPR:$rs2), []> {
    let Size = 12;
  }

  def PSEUDO_XSAI_ZAMES_MLA_A_I8
      : Pseudo<(outs XSAI_ZAMES_TileReg:$md),
               (ins GPRMemZeroOffset:$rs1, GPRNoX0:$rs2, GPR:$cfg), []> {
    let Size = 8;
  }
  def PSEUDO_XSAI_ZAMES_MLB_B_I8
      : Pseudo<(outs XSAI_ZAMES_TileReg:$md),
               (ins GPRMemZeroOffset:$rs1, GPRNoX0:$rs2, GPR:$cfg), []> {
    let Size = 8;
  }
  def PSEUDO_XSAI_ZAMES_MLBT_B_I8
      : Pseudo<(outs XSAI_ZAMES_TileReg:$md),
               (ins GPRMemZeroOffset:$rs1, GPR:$rs2, GPR:$cfg), []> {
    let Size = 8;
  }
  def PSEUDO_XSAI_ZAMES_MLAT_A_I8
      : Pseudo<(outs XSAI_ZAMES_TileReg:$md),
               (ins GPRMemZeroOffset:$rs1, GPR:$rs2, GPR:$cfg), []> {
    let Size = 8;
  }
  def PSEUDO_XSAI_ZAMES_MLC_C_I32
      : Pseudo<(outs XSAI_ZAMES_AccReg:$md),
               (ins GPRMemZeroOffset:$rs1, GPRNoX0:$rs2, GPR:$cfg), []> {
    let Size = 8;
  }
  def PSEUDO_XSAI_ZAMES_MLCT_C_I32
      : Pseudo<(outs XSAI_ZAMES_AccReg:$md),
               (ins GPRMemZeroOffset:$rs1, GPR:$rs2, GPR:$cfg), []> {
    let Size = 8;
  }
}

let Predicates = [HasStdExtZames, IsRV64], hasSideEffects = 1, mayLoad = 0,
    mayStore = 0, isCodeGenOnly = 1 in {
  def PSEUDO_XSAI_ZAMES_MZERO_C_I32_PRE : Pseudo<(outs XSAI_ZAMES_AccReg:$md), (ins), []> {
    let Size = 12;
  }
  def PSEUDO_XSAI_ZAMES_MMACC_I8_I32_PRE
      : Pseudo<(outs XSAI_ZAMES_AccReg:$md_wb),
               (ins XSAI_ZAMES_AccReg:$md, XSAI_ZAMES_TileReg:$ms2, XSAI_ZAMES_TileReg:$ms1), []> {
    let Constraints = "$md_wb = $md";
    let Size = 28;
  }

  def PSEUDO_XSAI_ZAMES_MZERO_C_I32
      : Pseudo<(outs XSAI_ZAMES_AccReg:$md), (ins GPR:$cfg), []> {
    let Size = 8;
  }
  def PSEUDO_XSAI_ZAMES_MMACC_I8_I32
      : Pseudo<(outs XSAI_ZAMES_AccReg:$md_wb),
               (ins XSAI_ZAMES_AccReg:$md, XSAI_ZAMES_TileReg:$ms2, XSAI_ZAMES_TileReg:$ms1, GPR:$cfg_c,
                    GPR:$cfg_b, GPR:$cfg_a), []> {
    let Constraints = "$md_wb = $md";
    let Size = 16;
  }
}

let Predicates = [HasStdExtZames, IsRV64], hasSideEffects = 1, mayLoad = 0,
    mayStore = 1, isCodeGenOnly = 1 in {
  def PSEUDO_XSAI_ZAMES_MSC_C_I32_PRE
      : Pseudo<(outs),
               (ins XSAI_ZAMES_AccReg:$md, GPRMemZeroOffset:$rs1, GPRNoX0:$rs2), []> {
    let Size = 12;
  }
  def PSEUDO_XSAI_ZAMES_MSA_A_I8_PRE
      : Pseudo<(outs),
               (ins XSAI_ZAMES_TileReg:$md, GPRMemZeroOffset:$rs1, GPRNoX0:$rs2), []> {
    let Size = 12;
  }
  def PSEUDO_XSAI_ZAMES_MSAT_A_I8_PRE
      : Pseudo<(outs),
               (ins XSAI_ZAMES_TileReg:$md, GPRMemZeroOffset:$rs1, GPR:$rs2), []> {
    let Size = 12;
  }
  def PSEUDO_XSAI_ZAMES_MSB_B_I8_PRE
      : Pseudo<(outs),
               (ins XSAI_ZAMES_TileReg:$md, GPRMemZeroOffset:$rs1, GPRNoX0:$rs2), []> {
    let Size = 12;
  }
  def PSEUDO_XSAI_ZAMES_MSBT_B_I8_PRE
      : Pseudo<(outs),
               (ins XSAI_ZAMES_TileReg:$md, GPRMemZeroOffset:$rs1, GPR:$rs2), []> {
    let Size = 12;
  }
  def PSEUDO_XSAI_ZAMES_MSCT_C_I32_PRE
      : Pseudo<(outs),
               (ins XSAI_ZAMES_AccReg:$md, GPRMemZeroOffset:$rs1, GPR:$rs2), []> {
    let Size = 12;
  }

  def PSEUDO_XSAI_ZAMES_MSC_C_I32
      : Pseudo<(outs),
               (ins XSAI_ZAMES_AccReg:$md, GPRMemZeroOffset:$rs1, GPRNoX0:$rs2, GPR:$cfg),
               []> {
    let Size = 8;
  }
  def PSEUDO_XSAI_ZAMES_MSA_A_I8
      : Pseudo<(outs),
               (ins XSAI_ZAMES_TileReg:$md, GPRMemZeroOffset:$rs1, GPRNoX0:$rs2, GPR:$cfg),
               []> {
    let Size = 8;
  }
  def PSEUDO_XSAI_ZAMES_MSAT_A_I8
      : Pseudo<(outs),
               (ins XSAI_ZAMES_TileReg:$md, GPRMemZeroOffset:$rs1, GPR:$rs2, GPR:$cfg),
               []> {
    let Size = 8;
  }
  def PSEUDO_XSAI_ZAMES_MSB_B_I8
      : Pseudo<(outs),
               (ins XSAI_ZAMES_TileReg:$md, GPRMemZeroOffset:$rs1, GPRNoX0:$rs2, GPR:$cfg),
               []> {
    let Size = 8;
  }
  def PSEUDO_XSAI_ZAMES_MSBT_B_I8
      : Pseudo<(outs),
               (ins XSAI_ZAMES_TileReg:$md, GPRMemZeroOffset:$rs1, GPR:$rs2, GPR:$cfg),
               []> {
    let Size = 8;
  }
  def PSEUDO_XSAI_ZAMES_MSCT_C_I32
      : Pseudo<(outs),
               (ins XSAI_ZAMES_AccReg:$md, GPRMemZeroOffset:$rs1, GPR:$rs2, GPR:$cfg),
               []> {
    let Size = 8;
  }
}

class PatXSAI_ZAMES_SetTileReg<SDPatternOperator OpNode, Instruction Inst>
    : Pat<(OpNode (XLenVT GPR:$rs1)), (Inst GPR:$rs1)>;

// Shared shells for the typed ZAMES pseudo instructions. Concrete defs carry
// the PSEUDO_XSAI_ZAMES_<OP>_<ROLE>_<TYPE> names so every instance stays
// reachable from the pre-RA and late C++ expansion switches.
class XSAI_ZAMES_LdPseudoPRE<RegisterClass RC, RegisterClass Stride = GPR>
    : Pseudo<(outs RC:$md), (ins GPRMemZeroOffset:$rs1, Stride:$rs2), []> {
  let Size = 12;
}
class XSAI_ZAMES_LdPseudoCFG<RegisterClass RC, RegisterClass Stride = GPR>
    : Pseudo<(outs RC:$md),
             (ins GPRMemZeroOffset:$rs1, Stride:$rs2, GPR:$cfg), []> {
  let Size = 8;
}
class XSAI_ZAMES_StPseudoPRE<RegisterClass RC, RegisterClass Stride = GPR>
    : Pseudo<(outs), (ins RC:$md, GPRMemZeroOffset:$rs1, Stride:$rs2), []> {
  let Size = 12;
}
class XSAI_ZAMES_StPseudoCFG<RegisterClass RC, RegisterClass Stride = GPR>
    : Pseudo<(outs),
             (ins RC:$md, GPRMemZeroOffset:$rs1, Stride:$rs2, GPR:$cfg), []> {
  let Size = 8;
}
class XSAI_ZAMES_MZeroPseudoPRE<RegisterClass RC>
    : Pseudo<(outs RC:$md), (ins), []> {
  let Size = 12;
}
class XSAI_ZAMES_MZeroPseudoCFG<RegisterClass RC>
    : Pseudo<(outs RC:$md), (ins GPR:$cfg), []> {
  let Size = 8;
}
class XSAI_ZAMES_MMAccPseudoPRE
    : Pseudo<(outs XSAI_ZAMES_AccReg:$md_wb),
             (ins XSAI_ZAMES_AccReg:$md, XSAI_ZAMES_TileReg:$ms2, XSAI_ZAMES_TileReg:$ms1), []> {
  let Constraints = "$md_wb = $md";
  let Size = 28;
}
class XSAI_ZAMES_MMAccPseudoCFG
    : Pseudo<(outs XSAI_ZAMES_AccReg:$md_wb),
             (ins XSAI_ZAMES_AccReg:$md, XSAI_ZAMES_TileReg:$ms2, XSAI_ZAMES_TileReg:$ms1, GPR:$cfg_c,
                  GPR:$cfg_b, GPR:$cfg_a), []> {
  let Constraints = "$md_wb = $md";
  let Size = 16;
}

// Typed load pseudo instances: A/B tiles use every supported input element;
// C accumulators use fp32.
let Predicates = [HasStdExtZames, IsRV64], hasSideEffects = 0, mayLoad = 1, mayStore = 0,
    isCodeGenOnly = 1 in {
  def PSEUDO_XSAI_ZAMES_MLA_A_FP8E4_PRE : XSAI_ZAMES_LdPseudoPRE<XSAI_ZAMES_TileReg, GPRNoX0>;
  def PSEUDO_XSAI_ZAMES_MLA_A_FP8E4 : XSAI_ZAMES_LdPseudoCFG<XSAI_ZAMES_TileReg, GPRNoX0>;
  def PSEUDO_XSAI_ZAMES_MLA_A_FP8E5_PRE : XSAI_ZAMES_LdPseudoPRE<XSAI_ZAMES_TileReg, GPRNoX0>;
  def PSEUDO_XSAI_ZAMES_MLA_A_FP8E5 : XSAI_ZAMES_LdPseudoCFG<XSAI_ZAMES_TileReg, GPRNoX0>;
  def PSEUDO_XSAI_ZAMES_MLA_A_F16_PRE : XSAI_ZAMES_LdPseudoPRE<XSAI_ZAMES_TileReg, GPRNoX0>;
  def PSEUDO_XSAI_ZAMES_MLA_A_F16 : XSAI_ZAMES_LdPseudoCFG<XSAI_ZAMES_TileReg, GPRNoX0>;
  def PSEUDO_XSAI_ZAMES_MLA_A_BF16_PRE : XSAI_ZAMES_LdPseudoPRE<XSAI_ZAMES_TileReg, GPRNoX0>;
  def PSEUDO_XSAI_ZAMES_MLA_A_BF16 : XSAI_ZAMES_LdPseudoCFG<XSAI_ZAMES_TileReg, GPRNoX0>;
  def PSEUDO_XSAI_ZAMES_MLAT_A_FP8E4_PRE : XSAI_ZAMES_LdPseudoPRE<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MLAT_A_FP8E4 : XSAI_ZAMES_LdPseudoCFG<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MLAT_A_FP8E5_PRE : XSAI_ZAMES_LdPseudoPRE<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MLAT_A_FP8E5 : XSAI_ZAMES_LdPseudoCFG<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MLAT_A_F16_PRE : XSAI_ZAMES_LdPseudoPRE<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MLAT_A_F16 : XSAI_ZAMES_LdPseudoCFG<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MLAT_A_BF16_PRE : XSAI_ZAMES_LdPseudoPRE<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MLAT_A_BF16 : XSAI_ZAMES_LdPseudoCFG<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MLB_B_FP8E4_PRE : XSAI_ZAMES_LdPseudoPRE<XSAI_ZAMES_TileReg, GPRNoX0>;
  def PSEUDO_XSAI_ZAMES_MLB_B_FP8E4 : XSAI_ZAMES_LdPseudoCFG<XSAI_ZAMES_TileReg, GPRNoX0>;
  def PSEUDO_XSAI_ZAMES_MLB_B_FP8E5_PRE : XSAI_ZAMES_LdPseudoPRE<XSAI_ZAMES_TileReg, GPRNoX0>;
  def PSEUDO_XSAI_ZAMES_MLB_B_FP8E5 : XSAI_ZAMES_LdPseudoCFG<XSAI_ZAMES_TileReg, GPRNoX0>;
  def PSEUDO_XSAI_ZAMES_MLB_B_F16_PRE : XSAI_ZAMES_LdPseudoPRE<XSAI_ZAMES_TileReg, GPRNoX0>;
  def PSEUDO_XSAI_ZAMES_MLB_B_F16 : XSAI_ZAMES_LdPseudoCFG<XSAI_ZAMES_TileReg, GPRNoX0>;
  def PSEUDO_XSAI_ZAMES_MLB_B_BF16_PRE : XSAI_ZAMES_LdPseudoPRE<XSAI_ZAMES_TileReg, GPRNoX0>;
  def PSEUDO_XSAI_ZAMES_MLB_B_BF16 : XSAI_ZAMES_LdPseudoCFG<XSAI_ZAMES_TileReg, GPRNoX0>;
  def PSEUDO_XSAI_ZAMES_MLBT_B_FP8E4_PRE : XSAI_ZAMES_LdPseudoPRE<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MLBT_B_FP8E4 : XSAI_ZAMES_LdPseudoCFG<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MLBT_B_FP8E5_PRE : XSAI_ZAMES_LdPseudoPRE<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MLBT_B_FP8E5 : XSAI_ZAMES_LdPseudoCFG<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MLBT_B_F16_PRE : XSAI_ZAMES_LdPseudoPRE<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MLBT_B_F16 : XSAI_ZAMES_LdPseudoCFG<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MLBT_B_BF16_PRE : XSAI_ZAMES_LdPseudoPRE<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MLBT_B_BF16 : XSAI_ZAMES_LdPseudoCFG<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MLC_C_F32_PRE : XSAI_ZAMES_LdPseudoPRE<XSAI_ZAMES_AccReg, GPRNoX0>;
  def PSEUDO_XSAI_ZAMES_MLC_C_F32 : XSAI_ZAMES_LdPseudoCFG<XSAI_ZAMES_AccReg, GPRNoX0>;
  def PSEUDO_XSAI_ZAMES_MLCT_C_F32_PRE : XSAI_ZAMES_LdPseudoPRE<XSAI_ZAMES_AccReg>;
  def PSEUDO_XSAI_ZAMES_MLCT_C_F32 : XSAI_ZAMES_LdPseudoCFG<XSAI_ZAMES_AccReg>;
}

let Predicates = [HasStdExtZames, IsRV64], hasSideEffects = 0, mayLoad = 0, mayStore = 1,
    isCodeGenOnly = 1 in {
  def PSEUDO_XSAI_ZAMES_MSA_A_FP8E4_PRE : XSAI_ZAMES_StPseudoPRE<XSAI_ZAMES_TileReg, GPRNoX0>;
  def PSEUDO_XSAI_ZAMES_MSA_A_FP8E4 : XSAI_ZAMES_StPseudoCFG<XSAI_ZAMES_TileReg, GPRNoX0>;
  def PSEUDO_XSAI_ZAMES_MSA_A_FP8E5_PRE : XSAI_ZAMES_StPseudoPRE<XSAI_ZAMES_TileReg, GPRNoX0>;
  def PSEUDO_XSAI_ZAMES_MSA_A_FP8E5 : XSAI_ZAMES_StPseudoCFG<XSAI_ZAMES_TileReg, GPRNoX0>;
  def PSEUDO_XSAI_ZAMES_MSA_A_F16_PRE : XSAI_ZAMES_StPseudoPRE<XSAI_ZAMES_TileReg, GPRNoX0>;
  def PSEUDO_XSAI_ZAMES_MSA_A_F16 : XSAI_ZAMES_StPseudoCFG<XSAI_ZAMES_TileReg, GPRNoX0>;
  def PSEUDO_XSAI_ZAMES_MSA_A_BF16_PRE : XSAI_ZAMES_StPseudoPRE<XSAI_ZAMES_TileReg, GPRNoX0>;
  def PSEUDO_XSAI_ZAMES_MSA_A_BF16 : XSAI_ZAMES_StPseudoCFG<XSAI_ZAMES_TileReg, GPRNoX0>;
  def PSEUDO_XSAI_ZAMES_MSAT_A_FP8E4_PRE : XSAI_ZAMES_StPseudoPRE<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MSAT_A_FP8E4 : XSAI_ZAMES_StPseudoCFG<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MSAT_A_FP8E5_PRE : XSAI_ZAMES_StPseudoPRE<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MSAT_A_FP8E5 : XSAI_ZAMES_StPseudoCFG<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MSAT_A_F16_PRE : XSAI_ZAMES_StPseudoPRE<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MSAT_A_F16 : XSAI_ZAMES_StPseudoCFG<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MSAT_A_BF16_PRE : XSAI_ZAMES_StPseudoPRE<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MSAT_A_BF16 : XSAI_ZAMES_StPseudoCFG<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MSB_B_FP8E4_PRE : XSAI_ZAMES_StPseudoPRE<XSAI_ZAMES_TileReg, GPRNoX0>;
  def PSEUDO_XSAI_ZAMES_MSB_B_FP8E4 : XSAI_ZAMES_StPseudoCFG<XSAI_ZAMES_TileReg, GPRNoX0>;
  def PSEUDO_XSAI_ZAMES_MSB_B_FP8E5_PRE : XSAI_ZAMES_StPseudoPRE<XSAI_ZAMES_TileReg, GPRNoX0>;
  def PSEUDO_XSAI_ZAMES_MSB_B_FP8E5 : XSAI_ZAMES_StPseudoCFG<XSAI_ZAMES_TileReg, GPRNoX0>;
  def PSEUDO_XSAI_ZAMES_MSB_B_F16_PRE : XSAI_ZAMES_StPseudoPRE<XSAI_ZAMES_TileReg, GPRNoX0>;
  def PSEUDO_XSAI_ZAMES_MSB_B_F16 : XSAI_ZAMES_StPseudoCFG<XSAI_ZAMES_TileReg, GPRNoX0>;
  def PSEUDO_XSAI_ZAMES_MSB_B_BF16_PRE : XSAI_ZAMES_StPseudoPRE<XSAI_ZAMES_TileReg, GPRNoX0>;
  def PSEUDO_XSAI_ZAMES_MSB_B_BF16 : XSAI_ZAMES_StPseudoCFG<XSAI_ZAMES_TileReg, GPRNoX0>;
  def PSEUDO_XSAI_ZAMES_MSBT_B_FP8E4_PRE : XSAI_ZAMES_StPseudoPRE<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MSBT_B_FP8E4 : XSAI_ZAMES_StPseudoCFG<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MSBT_B_FP8E5_PRE : XSAI_ZAMES_StPseudoPRE<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MSBT_B_FP8E5 : XSAI_ZAMES_StPseudoCFG<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MSBT_B_F16_PRE : XSAI_ZAMES_StPseudoPRE<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MSBT_B_F16 : XSAI_ZAMES_StPseudoCFG<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MSBT_B_BF16_PRE : XSAI_ZAMES_StPseudoPRE<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MSBT_B_BF16 : XSAI_ZAMES_StPseudoCFG<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MSC_C_F32_PRE : XSAI_ZAMES_StPseudoPRE<XSAI_ZAMES_AccReg, GPRNoX0>;
  def PSEUDO_XSAI_ZAMES_MSC_C_F32 : XSAI_ZAMES_StPseudoCFG<XSAI_ZAMES_AccReg, GPRNoX0>;
  def PSEUDO_XSAI_ZAMES_MSCT_C_F32_PRE : XSAI_ZAMES_StPseudoPRE<XSAI_ZAMES_AccReg>;
  def PSEUDO_XSAI_ZAMES_MSCT_C_F32 : XSAI_ZAMES_StPseudoCFG<XSAI_ZAMES_AccReg>;
}

// Typed mzero pseudo instances preserve the input/output register partition.
let Predicates = [HasStdExtZames, IsRV64], hasSideEffects = 0, mayLoad = 0, mayStore = 0,
    isCodeGenOnly = 1 in {
  def PSEUDO_XSAI_ZAMES_MZERO_T_I8_PRE : XSAI_ZAMES_MZeroPseudoPRE<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MZERO_T_I8 : XSAI_ZAMES_MZeroPseudoCFG<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MZERO_T_FP8E4_PRE : XSAI_ZAMES_MZeroPseudoPRE<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MZERO_T_FP8E4 : XSAI_ZAMES_MZeroPseudoCFG<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MZERO_T_FP8E5_PRE : XSAI_ZAMES_MZeroPseudoPRE<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MZERO_T_FP8E5 : XSAI_ZAMES_MZeroPseudoCFG<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MZERO_T_F16_PRE : XSAI_ZAMES_MZeroPseudoPRE<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MZERO_T_F16 : XSAI_ZAMES_MZeroPseudoCFG<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MZERO_T_BF16_PRE : XSAI_ZAMES_MZeroPseudoPRE<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MZERO_T_BF16 : XSAI_ZAMES_MZeroPseudoCFG<XSAI_ZAMES_TileReg>;
  def PSEUDO_XSAI_ZAMES_MZERO_C_F32_PRE : XSAI_ZAMES_MZeroPseudoPRE<XSAI_ZAMES_AccReg>;
  def PSEUDO_XSAI_ZAMES_MZERO_C_F32 : XSAI_ZAMES_MZeroPseudoCFG<XSAI_ZAMES_AccReg>;
}

// Typed mmacc pseudo instances for the six supported combinations.
let Predicates = [HasStdExtZames, IsRV64], hasSideEffects = 0, mayLoad = 0, mayStore = 0,
    isCodeGenOnly = 1 in {
  def PSEUDO_XSAI_ZAMES_MMACC_I8_F32_PRE : XSAI_ZAMES_MMAccPseudoPRE;
  def PSEUDO_XSAI_ZAMES_MMACC_I8_F32 : XSAI_ZAMES_MMAccPseudoCFG;
  def PSEUDO_XSAI_ZAMES_MMACC_FP8E4_F32_PRE : XSAI_ZAMES_MMAccPseudoPRE;
  def PSEUDO_XSAI_ZAMES_MMACC_FP8E4_F32 : XSAI_ZAMES_MMAccPseudoCFG;
  def PSEUDO_XSAI_ZAMES_MMACC_FP8E5_F32_PRE : XSAI_ZAMES_MMAccPseudoPRE;
  def PSEUDO_XSAI_ZAMES_MMACC_FP8E5_F32 : XSAI_ZAMES_MMAccPseudoCFG;
  def PSEUDO_XSAI_ZAMES_MMACC_F16_F32_PRE : XSAI_ZAMES_MMAccPseudoPRE;
  def PSEUDO_XSAI_ZAMES_MMACC_F16_F32 : XSAI_ZAMES_MMAccPseudoCFG;
  def PSEUDO_XSAI_ZAMES_MMACC_BF16_F32_PRE : XSAI_ZAMES_MMAccPseudoPRE;
  def PSEUDO_XSAI_ZAMES_MMACC_BF16_F32 : XSAI_ZAMES_MMAccPseudoCFG;
}

class PatXSAI_ZAMES_Load<SDPatternOperator OpNode, Instruction Inst, ValueType RetTy>
    : Pat<(RetTy (OpNode GPRMemZeroOffset:$rs1, GPR:$rs2)),
          (Inst GPRMemZeroOffset:$rs1, GPR:$rs2)>;

class PatXSAI_ZAMES_Store<SDPatternOperator OpNode, Instruction Inst,
                    RegisterClass Reg, ValueType RegTy>
    : Pat<(OpNode (RegTy Reg:$md), GPRMemZeroOffset:$rs1, GPR:$rs2),
          (Inst (RegTy Reg:$md), GPRMemZeroOffset:$rs1, GPR:$rs2)>;

class PatXSAI_ZAMES_WholeLoad<SDPatternOperator OpNode, Instruction Inst,
                        ValueType RetTy>
    : Pat<(RetTy (OpNode GPRMemZeroOffset:$rs1)),
          (Inst GPRMemZeroOffset:$rs1, (XLenVT X0))>;

class PatXSAI_ZAMES_WholeStore<SDPatternOperator OpNode, Instruction Inst,
                         RegisterClass Reg, ValueType RegTy>
    : Pat<(OpNode (RegTy Reg:$md), GPRMemZeroOffset:$rs1),
          (Inst (RegTy Reg:$md), GPRMemZeroOffset:$rs1, (XLenVT X0))>;

let Predicates = [HasStdExtZames, IsRV64] in {
  def : Pat<(int_riscv_xsai_zames_msettilemi xsai_zames_tuimm10:$imm),
            (XSAI_ZAMES_MSETTILEMI timm:$imm)>;
  def : Pat<(int_riscv_xsai_zames_msettileni xsai_zames_tuimm10:$imm),
            (XSAI_ZAMES_MSETTILENI timm:$imm)>;
  def : Pat<(int_riscv_xsai_zames_msettileki xsai_zames_tuimm10:$imm),
            (XSAI_ZAMES_MSETTILEKI timm:$imm)>;

  def : PatXSAI_ZAMES_SetTileReg<int_riscv_xsai_zames_msettilem,
                           XSAI_ZAMES_MSETTILEM>;
  def : PatXSAI_ZAMES_SetTileReg<int_riscv_xsai_zames_msettilen,
                           XSAI_ZAMES_MSETTILEN>;
  def : PatXSAI_ZAMES_SetTileReg<int_riscv_xsai_zames_msettilek,
                           XSAI_ZAMES_MSETTILEK>;

  def : Pat<(int_riscv_xsai_zames_msetcfg xsai_zames_tuimm3:$cfg, (XLenVT GPR:$rs1)),
            (XSAI_ZAMES_MSETCFG timm:$cfg, GPR:$rs1)>;

  def : Pat<(int_riscv_xsai_zames_minit), (XSAI_ZAMES_MINIT)>;
  def : Pat<(XLenVT (int_riscv_xsai_zames_mgetcfg xsai_zames_tuimm3:$cfg)),
            (XSAI_ZAMES_MGETCFG timm:$cfg)>;

  def : Pat<(xsai_mi32_t (int_riscv_xsai_zames_mzero)),
            (PSEUDO_XSAI_ZAMES_MZERO_C_I32_PRE)>;

  def : PatXSAI_ZAMES_Load<int_riscv_xsai_zames_mla, PSEUDO_XSAI_ZAMES_MLA_A_I8_PRE, xsai_mi8_t>;
  def : PatXSAI_ZAMES_Load<int_riscv_xsai_zames_mlb, PSEUDO_XSAI_ZAMES_MLB_B_I8_PRE, xsai_mi8_t>;
  def : PatXSAI_ZAMES_Load<int_riscv_xsai_zames_mlbt, PSEUDO_XSAI_ZAMES_MLBT_B_I8_PRE, xsai_mi8_t>;
  def : PatXSAI_ZAMES_Load<int_riscv_xsai_zames_mlat, PSEUDO_XSAI_ZAMES_MLAT_A_I8_PRE, xsai_mi8_t>;
  def : PatXSAI_ZAMES_Load<int_riscv_xsai_zames_mlc, PSEUDO_XSAI_ZAMES_MLC_C_I32_PRE, xsai_mi32_t>;
  def : PatXSAI_ZAMES_Load<int_riscv_xsai_zames_mlct, PSEUDO_XSAI_ZAMES_MLCT_C_I32_PRE, xsai_mi32_t>;

  def : PatXSAI_ZAMES_WholeLoad<int_riscv_xsai_zames_mla_whole, XSAI_ZAMES_MLA, xsai_mi8_t>;
  def : PatXSAI_ZAMES_WholeLoad<int_riscv_xsai_zames_mlb_whole, XSAI_ZAMES_MLB, xsai_mi8_t>;
  def : PatXSAI_ZAMES_WholeLoad<int_riscv_xsai_zames_mlc_whole, XSAI_ZAMES_MLC, xsai_mi32_t>;

  def : PatXSAI_ZAMES_WholeStore<int_riscv_xsai_zames_msa_whole, XSAI_ZAMES_MSA,
                           XSAI_ZAMES_TileReg, xsai_mi8_t>;
  def : PatXSAI_ZAMES_WholeStore<int_riscv_xsai_zames_msb_whole, XSAI_ZAMES_MSB,
                           XSAI_ZAMES_TileReg, xsai_mi8_t>;
  def : PatXSAI_ZAMES_WholeStore<int_riscv_xsai_zames_msc_whole, XSAI_ZAMES_MSC,
                           XSAI_ZAMES_AccReg, xsai_mi32_t>;

  def : Pat<(xsai_mi32_t (int_riscv_xsai_zames_mmacc (xsai_mi8_t XSAI_ZAMES_TileReg:$rs1),
                                           (xsai_mi8_t XSAI_ZAMES_TileReg:$rs2),
                                           (xsai_mi32_t XSAI_ZAMES_AccReg:$rs3))),
            (PSEUDO_XSAI_ZAMES_MMACC_I8_I32_PRE (xsai_mi32_t XSAI_ZAMES_AccReg:$rs3),
                                           (xsai_mi8_t XSAI_ZAMES_TileReg:$rs2),
                                           (xsai_mi8_t XSAI_ZAMES_TileReg:$rs1))>;

  def : PatXSAI_ZAMES_Load<int_riscv_xsai_zames_mla, PSEUDO_XSAI_ZAMES_MLA_A_FP8E4_PRE,
                     xsai_mf8e4_t>;
  def : PatXSAI_ZAMES_Load<int_riscv_xsai_zames_mla, PSEUDO_XSAI_ZAMES_MLA_A_FP8E5_PRE,
                     xsai_mf8e5_t>;
  def : PatXSAI_ZAMES_Load<int_riscv_xsai_zames_mla, PSEUDO_XSAI_ZAMES_MLA_A_F16_PRE, xsai_mf16_t>;
  def : PatXSAI_ZAMES_Load<int_riscv_xsai_zames_mla, PSEUDO_XSAI_ZAMES_MLA_A_BF16_PRE,
                     xsai_mbf16_t>;
  def : PatXSAI_ZAMES_Load<int_riscv_xsai_zames_mlat, PSEUDO_XSAI_ZAMES_MLAT_A_FP8E4_PRE,
                     xsai_mf8e4_t>;
  def : PatXSAI_ZAMES_Load<int_riscv_xsai_zames_mlat, PSEUDO_XSAI_ZAMES_MLAT_A_FP8E5_PRE,
                     xsai_mf8e5_t>;
  def : PatXSAI_ZAMES_Load<int_riscv_xsai_zames_mlat, PSEUDO_XSAI_ZAMES_MLAT_A_F16_PRE,
                     xsai_mf16_t>;
  def : PatXSAI_ZAMES_Load<int_riscv_xsai_zames_mlat, PSEUDO_XSAI_ZAMES_MLAT_A_BF16_PRE,
                     xsai_mbf16_t>;
  def : PatXSAI_ZAMES_Load<int_riscv_xsai_zames_mlb, PSEUDO_XSAI_ZAMES_MLB_B_FP8E4_PRE,
                     xsai_mf8e4_t>;
  def : PatXSAI_ZAMES_Load<int_riscv_xsai_zames_mlb, PSEUDO_XSAI_ZAMES_MLB_B_FP8E5_PRE,
                     xsai_mf8e5_t>;
  def : PatXSAI_ZAMES_Load<int_riscv_xsai_zames_mlb, PSEUDO_XSAI_ZAMES_MLB_B_F16_PRE, xsai_mf16_t>;
  def : PatXSAI_ZAMES_Load<int_riscv_xsai_zames_mlb, PSEUDO_XSAI_ZAMES_MLB_B_BF16_PRE,
                     xsai_mbf16_t>;
  def : PatXSAI_ZAMES_Load<int_riscv_xsai_zames_mlbt, PSEUDO_XSAI_ZAMES_MLBT_B_FP8E4_PRE,
                     xsai_mf8e4_t>;
  def : PatXSAI_ZAMES_Load<int_riscv_xsai_zames_mlbt, PSEUDO_XSAI_ZAMES_MLBT_B_FP8E5_PRE,
                     xsai_mf8e5_t>;
  def : PatXSAI_ZAMES_Load<int_riscv_xsai_zames_mlbt, PSEUDO_XSAI_ZAMES_MLBT_B_F16_PRE,
                     xsai_mf16_t>;
  def : PatXSAI_ZAMES_Load<int_riscv_xsai_zames_mlbt, PSEUDO_XSAI_ZAMES_MLBT_B_BF16_PRE,
                     xsai_mbf16_t>;
  def : PatXSAI_ZAMES_Load<int_riscv_xsai_zames_mlc, PSEUDO_XSAI_ZAMES_MLC_C_F32_PRE, xsai_mf32_t>;
  def : PatXSAI_ZAMES_Load<int_riscv_xsai_zames_mlct, PSEUDO_XSAI_ZAMES_MLCT_C_F32_PRE,
                     xsai_mf32_t>;

  def : PatXSAI_ZAMES_Store<int_riscv_xsai_zames_msa, PSEUDO_XSAI_ZAMES_MSA_A_FP8E4_PRE,
                      XSAI_ZAMES_TileReg, xsai_mf8e4_t>;
  def : PatXSAI_ZAMES_Store<int_riscv_xsai_zames_msa, PSEUDO_XSAI_ZAMES_MSA_A_FP8E5_PRE,
                      XSAI_ZAMES_TileReg, xsai_mf8e5_t>;
  def : PatXSAI_ZAMES_Store<int_riscv_xsai_zames_msa, PSEUDO_XSAI_ZAMES_MSA_A_F16_PRE,
                      XSAI_ZAMES_TileReg, xsai_mf16_t>;
  def : PatXSAI_ZAMES_Store<int_riscv_xsai_zames_msa, PSEUDO_XSAI_ZAMES_MSA_A_BF16_PRE,
                      XSAI_ZAMES_TileReg, xsai_mbf16_t>;
  def : PatXSAI_ZAMES_Store<int_riscv_xsai_zames_msat, PSEUDO_XSAI_ZAMES_MSAT_A_FP8E4_PRE,
                      XSAI_ZAMES_TileReg, xsai_mf8e4_t>;
  def : PatXSAI_ZAMES_Store<int_riscv_xsai_zames_msat, PSEUDO_XSAI_ZAMES_MSAT_A_FP8E5_PRE,
                      XSAI_ZAMES_TileReg, xsai_mf8e5_t>;
  def : PatXSAI_ZAMES_Store<int_riscv_xsai_zames_msat, PSEUDO_XSAI_ZAMES_MSAT_A_F16_PRE,
                      XSAI_ZAMES_TileReg, xsai_mf16_t>;
  def : PatXSAI_ZAMES_Store<int_riscv_xsai_zames_msat, PSEUDO_XSAI_ZAMES_MSAT_A_BF16_PRE,
                      XSAI_ZAMES_TileReg, xsai_mbf16_t>;
  def : PatXSAI_ZAMES_Store<int_riscv_xsai_zames_msb, PSEUDO_XSAI_ZAMES_MSB_B_FP8E4_PRE,
                      XSAI_ZAMES_TileReg, xsai_mf8e4_t>;
  def : PatXSAI_ZAMES_Store<int_riscv_xsai_zames_msb, PSEUDO_XSAI_ZAMES_MSB_B_FP8E5_PRE,
                      XSAI_ZAMES_TileReg, xsai_mf8e5_t>;
  def : PatXSAI_ZAMES_Store<int_riscv_xsai_zames_msb, PSEUDO_XSAI_ZAMES_MSB_B_F16_PRE,
                      XSAI_ZAMES_TileReg, xsai_mf16_t>;
  def : PatXSAI_ZAMES_Store<int_riscv_xsai_zames_msb, PSEUDO_XSAI_ZAMES_MSB_B_BF16_PRE,
                      XSAI_ZAMES_TileReg, xsai_mbf16_t>;
  def : PatXSAI_ZAMES_Store<int_riscv_xsai_zames_msbt, PSEUDO_XSAI_ZAMES_MSBT_B_FP8E4_PRE,
                      XSAI_ZAMES_TileReg, xsai_mf8e4_t>;
  def : PatXSAI_ZAMES_Store<int_riscv_xsai_zames_msbt, PSEUDO_XSAI_ZAMES_MSBT_B_FP8E5_PRE,
                      XSAI_ZAMES_TileReg, xsai_mf8e5_t>;
  def : PatXSAI_ZAMES_Store<int_riscv_xsai_zames_msbt, PSEUDO_XSAI_ZAMES_MSBT_B_F16_PRE,
                      XSAI_ZAMES_TileReg, xsai_mf16_t>;
  def : PatXSAI_ZAMES_Store<int_riscv_xsai_zames_msbt, PSEUDO_XSAI_ZAMES_MSBT_B_BF16_PRE,
                      XSAI_ZAMES_TileReg, xsai_mbf16_t>;
  def : PatXSAI_ZAMES_Store<int_riscv_xsai_zames_msc, PSEUDO_XSAI_ZAMES_MSC_C_F32_PRE, XSAI_ZAMES_AccReg,
                      xsai_mf32_t>;
  def : PatXSAI_ZAMES_Store<int_riscv_xsai_zames_msct, PSEUDO_XSAI_ZAMES_MSCT_C_F32_PRE,
                      XSAI_ZAMES_AccReg, xsai_mf32_t>;

  def : PatXSAI_ZAMES_WholeLoad<int_riscv_xsai_zames_mla_whole, XSAI_ZAMES_MLA,
                          xsai_mf8e4_t>;
  def : PatXSAI_ZAMES_WholeLoad<int_riscv_xsai_zames_mla_whole, XSAI_ZAMES_MLA,
                          xsai_mf8e5_t>;
  def : PatXSAI_ZAMES_WholeLoad<int_riscv_xsai_zames_mla_whole, XSAI_ZAMES_MLA,
                          xsai_mf16_t>;
  def : PatXSAI_ZAMES_WholeLoad<int_riscv_xsai_zames_mla_whole, XSAI_ZAMES_MLA,
                          xsai_mbf16_t>;
  def : PatXSAI_ZAMES_WholeLoad<int_riscv_xsai_zames_mlb_whole, XSAI_ZAMES_MLB,
                          xsai_mf8e4_t>;
  def : PatXSAI_ZAMES_WholeLoad<int_riscv_xsai_zames_mlb_whole, XSAI_ZAMES_MLB,
                          xsai_mf8e5_t>;
  def : PatXSAI_ZAMES_WholeLoad<int_riscv_xsai_zames_mlb_whole, XSAI_ZAMES_MLB,
                          xsai_mf16_t>;
  def : PatXSAI_ZAMES_WholeLoad<int_riscv_xsai_zames_mlb_whole, XSAI_ZAMES_MLB,
                          xsai_mbf16_t>;
  def : PatXSAI_ZAMES_WholeLoad<int_riscv_xsai_zames_mlc_whole, XSAI_ZAMES_MLC, xsai_mf32_t>;
  def : PatXSAI_ZAMES_WholeStore<int_riscv_xsai_zames_msa_whole, XSAI_ZAMES_MSA,
                           XSAI_ZAMES_TileReg, xsai_mf8e4_t>;
  def : PatXSAI_ZAMES_WholeStore<int_riscv_xsai_zames_msa_whole, XSAI_ZAMES_MSA,
                           XSAI_ZAMES_TileReg, xsai_mf8e5_t>;
  def : PatXSAI_ZAMES_WholeStore<int_riscv_xsai_zames_msa_whole, XSAI_ZAMES_MSA,
                           XSAI_ZAMES_TileReg, xsai_mf16_t>;
  def : PatXSAI_ZAMES_WholeStore<int_riscv_xsai_zames_msa_whole, XSAI_ZAMES_MSA,
                           XSAI_ZAMES_TileReg, xsai_mbf16_t>;
  def : PatXSAI_ZAMES_WholeStore<int_riscv_xsai_zames_msb_whole, XSAI_ZAMES_MSB,
                           XSAI_ZAMES_TileReg, xsai_mf8e4_t>;
  def : PatXSAI_ZAMES_WholeStore<int_riscv_xsai_zames_msb_whole, XSAI_ZAMES_MSB,
                           XSAI_ZAMES_TileReg, xsai_mf8e5_t>;
  def : PatXSAI_ZAMES_WholeStore<int_riscv_xsai_zames_msb_whole, XSAI_ZAMES_MSB,
                           XSAI_ZAMES_TileReg, xsai_mf16_t>;
  def : PatXSAI_ZAMES_WholeStore<int_riscv_xsai_zames_msb_whole, XSAI_ZAMES_MSB,
                           XSAI_ZAMES_TileReg, xsai_mbf16_t>;
  def : PatXSAI_ZAMES_WholeStore<int_riscv_xsai_zames_msc_whole, XSAI_ZAMES_MSC,
                           XSAI_ZAMES_AccReg, xsai_mf32_t>;

  def : Pat<(xsai_mi8_t (int_riscv_xsai_zames_mzero)), (PSEUDO_XSAI_ZAMES_MZERO_T_I8_PRE)>;
  def : Pat<(xsai_mf8e4_t (int_riscv_xsai_zames_mzero)),
            (PSEUDO_XSAI_ZAMES_MZERO_T_FP8E4_PRE)>;
  def : Pat<(xsai_mf8e5_t (int_riscv_xsai_zames_mzero)),
            (PSEUDO_XSAI_ZAMES_MZERO_T_FP8E5_PRE)>;
  def : Pat<(xsai_mf16_t (int_riscv_xsai_zames_mzero)), (PSEUDO_XSAI_ZAMES_MZERO_T_F16_PRE)>;
  def : Pat<(xsai_mbf16_t (int_riscv_xsai_zames_mzero)),
            (PSEUDO_XSAI_ZAMES_MZERO_T_BF16_PRE)>;
  def : Pat<(xsai_mf32_t (int_riscv_xsai_zames_mzero)), (PSEUDO_XSAI_ZAMES_MZERO_C_F32_PRE)>;

  def : Pat<(xsai_mf32_t (int_riscv_xsai_zames_mmacc (xsai_mi8_t XSAI_ZAMES_TileReg:$rs1),
                                            (xsai_mi8_t XSAI_ZAMES_TileReg:$rs2),
                                            (xsai_mf32_t XSAI_ZAMES_AccReg:$rs3))),
            (PSEUDO_XSAI_ZAMES_MMACC_I8_F32_PRE (xsai_mf32_t XSAI_ZAMES_AccReg:$rs3),
                                           (xsai_mi8_t XSAI_ZAMES_TileReg:$rs2),
                                           (xsai_mi8_t XSAI_ZAMES_TileReg:$rs1))>;
  def : Pat<(xsai_mf32_t (int_riscv_xsai_zames_mmacc (xsai_mf8e4_t XSAI_ZAMES_TileReg:$rs1),
                                            (xsai_mf8e4_t XSAI_ZAMES_TileReg:$rs2),
                                            (xsai_mf32_t XSAI_ZAMES_AccReg:$rs3))),
            (PSEUDO_XSAI_ZAMES_MMACC_FP8E4_F32_PRE (xsai_mf32_t XSAI_ZAMES_AccReg:$rs3),
                                              (xsai_mf8e4_t XSAI_ZAMES_TileReg:$rs2),
                                              (xsai_mf8e4_t XSAI_ZAMES_TileReg:$rs1))>;
  def : Pat<(xsai_mf32_t (int_riscv_xsai_zames_mmacc (xsai_mf8e5_t XSAI_ZAMES_TileReg:$rs1),
                                            (xsai_mf8e5_t XSAI_ZAMES_TileReg:$rs2),
                                            (xsai_mf32_t XSAI_ZAMES_AccReg:$rs3))),
            (PSEUDO_XSAI_ZAMES_MMACC_FP8E5_F32_PRE (xsai_mf32_t XSAI_ZAMES_AccReg:$rs3),
                                              (xsai_mf8e5_t XSAI_ZAMES_TileReg:$rs2),
                                              (xsai_mf8e5_t XSAI_ZAMES_TileReg:$rs1))>;
  def : Pat<(xsai_mf32_t (int_riscv_xsai_zames_mmacc (xsai_mf16_t XSAI_ZAMES_TileReg:$rs1),
                                            (xsai_mf16_t XSAI_ZAMES_TileReg:$rs2),
                                            (xsai_mf32_t XSAI_ZAMES_AccReg:$rs3))),
            (PSEUDO_XSAI_ZAMES_MMACC_F16_F32_PRE (xsai_mf32_t XSAI_ZAMES_AccReg:$rs3),
                                            (xsai_mf16_t XSAI_ZAMES_TileReg:$rs2),
                                            (xsai_mf16_t XSAI_ZAMES_TileReg:$rs1))>;
  def : Pat<(xsai_mf32_t (int_riscv_xsai_zames_mmacc (xsai_mbf16_t XSAI_ZAMES_TileReg:$rs1),
                                            (xsai_mbf16_t XSAI_ZAMES_TileReg:$rs2),
                                            (xsai_mf32_t XSAI_ZAMES_AccReg:$rs3))),
            (PSEUDO_XSAI_ZAMES_MMACC_BF16_F32_PRE (xsai_mf32_t XSAI_ZAMES_AccReg:$rs3),
                                             (xsai_mbf16_t XSAI_ZAMES_TileReg:$rs2),
                                             (xsai_mbf16_t XSAI_ZAMES_TileReg:$rs1))>;

  def : PatXSAI_ZAMES_Store<int_riscv_xsai_zames_msc, PSEUDO_XSAI_ZAMES_MSC_C_I32_PRE, XSAI_ZAMES_AccReg,
                      xsai_mi32_t>;
  def : PatXSAI_ZAMES_Store<int_riscv_xsai_zames_msa, PSEUDO_XSAI_ZAMES_MSA_A_I8_PRE, XSAI_ZAMES_TileReg,
                      xsai_mi8_t>;
  def : PatXSAI_ZAMES_Store<int_riscv_xsai_zames_msat, PSEUDO_XSAI_ZAMES_MSAT_A_I8_PRE,
                      XSAI_ZAMES_TileReg, xsai_mi8_t>;
  def : PatXSAI_ZAMES_Store<int_riscv_xsai_zames_msb, PSEUDO_XSAI_ZAMES_MSB_B_I8_PRE, XSAI_ZAMES_TileReg,
                      xsai_mi8_t>;
  def : PatXSAI_ZAMES_Store<int_riscv_xsai_zames_msbt, PSEUDO_XSAI_ZAMES_MSBT_B_I8_PRE,
                      XSAI_ZAMES_TileReg, xsai_mi8_t>;
  def : PatXSAI_ZAMES_Store<int_riscv_xsai_zames_msct, PSEUDO_XSAI_ZAMES_MSCT_C_I32_PRE,
                      XSAI_ZAMES_AccReg, xsai_mi32_t>;
}

let Predicates = [HasStdExtZmasync, IsRV64] in {
  def : Pat<(xsai_msync_t (int_riscv_xsai_zmasync_msyncregreset)),
            (XSAI_ZMASYNC_MSYNCREGRESET)>;
  def : Pat<(xsai_msync_t (int_riscv_xsai_zmasync_mrelease (xsai_msync_t XSAI_ZMASYNC_SyncR:$sync))),
            (XSAI_ZMASYNC_MRELEASE (xsai_msync_t XSAI_ZMASYNC_SyncR:$sync))>;
  def : Pat<(int_riscv_xsai_zmasync_macquire (xsai_msync_t XSAI_ZMASYNC_SyncR:$sync),
                                         (XLenVT GPR:$rs1)),
            (XSAI_ZMASYNC_MACQUIRE (xsai_msync_t XSAI_ZMASYNC_SyncR:$sync), (XLenVT GPR:$rs1))>;
  def : Pat<(int_riscv_xsai_zmasync_mfence), (XSAI_ZMASYNC_MFENCE)>;
}

// Typed scaled operations materialize the table-0 payload in a GPR before RA.
// The late expansion uses the allocated matrix register to select its mcfg.
let Predicates = [HasStdExtZames, IsRV64], isCodeGenOnly = 1 in {
  foreach transposed = [false, true] in {
    defvar suffix = !if(transposed, "T", "");
    defvar Stride = !if(transposed, GPR, GPRNoX0);
    let hasSideEffects = 0, mayLoad = 1, mayStore = 0 in
    foreach op = ["MLA", "MLB"] in
      def PSEUDO_XSAI_ZAMES_SCALED_ # op # suffix
          : XSAI_ZAMES_LdPseudoCFG<XSAI_ZAMES_TileReg, Stride>;
    let hasSideEffects = 0, mayLoad = 0, mayStore = 1 in
    foreach op = ["MSA", "MSB", "MSASCALE", "MSBSCALE"] in
      def PSEUDO_XSAI_ZAMES_SCALED_ # op # suffix
          : XSAI_ZAMES_StPseudoCFG<XSAI_ZAMES_TileReg, Stride>;
    let Constraints = "$md = $tile", mayLoad = 1, mayStore = 0, hasSideEffects = 0 in
    foreach op = ["MLASCALE", "MLBSCALE"] in
      def PSEUDO_XSAI_ZAMES_SCALED_ # op # suffix : Pseudo<(outs XSAI_ZAMES_TileReg:$md),
          (ins XSAI_ZAMES_TileReg:$tile, GPRMemZeroOffset:$addr, Stride:$stride, GPR:$cfg), []> {
        let Size = 8;
      }
  }
  let Constraints = "$md = $tile", mayLoad = 1, mayStore = 0, hasSideEffects = 0 in
  foreach op = ["MLASCALE", "MLBSCALE"] in
    def PSEUDO_XSAI_ZAMES_SCALED_ # op # _WHOLE : Pseudo<(outs XSAI_ZAMES_TileReg:$md),
        (ins XSAI_ZAMES_TileReg:$tile, GPRMemZeroOffset:$addr), []>,
        PseudoInstExpansion<(!cast<Instruction>("XSAI_ZAMES_" # op)
                             XSAI_ZAMES_TileReg:$md, GPRMemZeroOffset:$addr, X0)>;
  let hasSideEffects = 0, mayLoad = 0, mayStore = 0 in {
    def PSEUDO_XSAI_ZAMES_SCALED_MZERO
        : XSAI_ZAMES_MZeroPseudoCFG<XSAI_ZAMES_TileReg>;
    def PSEUDO_XSAI_ZAMES_SCALED_MMACC : XSAI_ZAMES_MMAccPseudoCFG;
  }
}

multiclass XSAI_ZAMES_ScaledTilePatterns<ValueType ty, int cfg> {
  foreach op = ["mla", "mlat", "mlb", "mlbt"] in
    def : Pat<(ty (!cast<Intrinsic>("int_riscv_xsai_zames_" # op)
                   GPRMemZeroOffset:$addr, GPR:$stride)),
              (!cast<Instruction>("PSEUDO_XSAI_ZAMES_SCALED_" # !toupper(op))
                   GPRMemZeroOffset:$addr, GPR:$stride,
               (ADDI (XLenVT X0), cfg))>;
  foreach op = ["msa", "msat", "msb", "msbt", "msascale", "msbscale",
                "msascalet", "msbscalet"] in
    def : Pat<(!cast<Intrinsic>("int_riscv_xsai_zames_" # op)
               (ty XSAI_ZAMES_TileReg:$tile), GPRMemZeroOffset:$addr, GPR:$stride),
              (!cast<Instruction>("PSEUDO_XSAI_ZAMES_SCALED_" # !toupper(op))
               (ty XSAI_ZAMES_TileReg:$tile), GPRMemZeroOffset:$addr, GPR:$stride,
               (ADDI (XLenVT X0), cfg))>;
  foreach op = ["mlascale", "mlbscale", "mlascalet", "mlbscalet"] in
    def : Pat<(ty (!cast<Intrinsic>("int_riscv_xsai_zames_" # op)
                   (ty XSAI_ZAMES_TileReg:$tile), GPRMemZeroOffset:$addr, GPR:$stride)),
              (!cast<Instruction>("PSEUDO_XSAI_ZAMES_SCALED_" # !toupper(op))
               (ty XSAI_ZAMES_TileReg:$tile), GPRMemZeroOffset:$addr, GPR:$stride,
               (ADDI (XLenVT X0), cfg))>;
  foreach op = ["mlascale", "mlbscale"] in
    def : Pat<(ty (!cast<Intrinsic>("int_riscv_xsai_zames_" # op # "_whole")
                   (ty XSAI_ZAMES_TileReg:$tile), GPRMemZeroOffset:$addr)),
              (!cast<Instruction>("PSEUDO_XSAI_ZAMES_SCALED_" # !toupper(op) # "_WHOLE")
               (ty XSAI_ZAMES_TileReg:$tile), GPRMemZeroOffset:$addr)>;
  foreach op = ["mla", "mlb"] in
    def : PatXSAI_ZAMES_WholeLoad<!cast<Intrinsic>("int_riscv_xsai_zames_" # op # "_whole"),
                                 !cast<Instruction>("XSAI_ZAMES_" # !toupper(op)), ty>;
  foreach op = ["msa", "msb", "msascale", "msbscale"] in
    def : PatXSAI_ZAMES_WholeStore<!cast<Intrinsic>("int_riscv_xsai_zames_" # op # "_whole"),
                                  !cast<Instruction>("XSAI_ZAMES_" # !toupper(op)), XSAI_ZAMES_TileReg, ty>;
  def : Pat<(ty (int_riscv_xsai_zames_mzero)),
            (PSEUDO_XSAI_ZAMES_SCALED_MZERO (ADDI (XLenVT X0), cfg))>;
  def : Pat<(xsai_mf32_t (int_riscv_xsai_zames_mmacc (ty XSAI_ZAMES_TileReg:$a),
                         (ty XSAI_ZAMES_TileReg:$b), (xsai_mf32_t XSAI_ZAMES_AccReg:$c))),
            (PSEUDO_XSAI_ZAMES_SCALED_MMACC
             (xsai_mf32_t XSAI_ZAMES_AccReg:$c), (ty XSAI_ZAMES_TileReg:$b),
             (ty XSAI_ZAMES_TileReg:$a), (ADDI (XLenVT X0), 12),
             (ADDI (XLenVT X0), cfg), (ADDI (XLenVT X0), cfg))>;
}
let Predicates = [HasStdExtZames, IsRV64] in {
  defm : XSAI_ZAMES_ScaledTilePatterns<riscv_xsai_zames_tile_nvfp4, 5>;
  defm : XSAI_ZAMES_ScaledTilePatterns<riscv_xsai_zames_tile_mxfp4, 6>;
  defm : XSAI_ZAMES_ScaledTilePatterns<riscv_xsai_zames_tile_mxint4, 13>;
  defm : XSAI_ZAMES_ScaledTilePatterns<riscv_xsai_zames_tile_mxfp8e5m2, 14>;
  defm : XSAI_ZAMES_ScaledTilePatterns<riscv_xsai_zames_tile_mxfp8e4m3, 15>;
}
