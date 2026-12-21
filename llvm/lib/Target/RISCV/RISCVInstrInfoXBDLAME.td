// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// BDL AME (Ztt v0.7) instruction encodings.

// CUSTOM-1 R2 format.
class BDLAME_R2<bits<7> funct7, bits<5> xfunct,
                dag outs, dag ins, string mnemonic, string operands>
    : RVInst<outs, ins, mnemonic, operands, [], InstFormatOther> {
  bits<5> rs1;
  bits<5> rd;
  let Inst{31-25} = funct7;
  let Inst{24-20} = xfunct;
  let Inst{19-15} = rs1;
  let Inst{14-12} = 0b000;
  let Inst{11-7} = rd;
  let Inst{6-0} = OPC_CUSTOM_1.Value;
  let Predicates = [HasVendorXBDLAME];
  let hasSideEffects = 1;
  let mayLoad = 0;
  let mayStore = 0;
  let hasNoSchedulingInfo = 1;
  let Uses = [BDLAME_STATE];
  let Defs = [BDLAME_STATE];
  let DecoderNamespace = "BDLAME";
}

// CUSTOM-1 R2I format.
class BDLAME_R2I<bits<7> funct7, bits<5> xfunct,
                 dag outs, dag ins, string mnemonic, string operands>
    : RVInst<outs, ins, mnemonic, operands, [], InstFormatOther> {
  bits<5> uimm5;
  bits<5> rd;
  let Inst{31-25} = funct7;
  let Inst{24-20} = xfunct;
  let Inst{19-15} = uimm5;
  let Inst{14-12} = 0b000;
  let Inst{11-7} = rd;
  let Inst{6-0} = OPC_CUSTOM_1.Value;
  let Predicates = [HasVendorXBDLAME];
  let hasSideEffects = 1;
  let mayLoad = 0;
  let mayStore = 0;
  let hasNoSchedulingInfo = 1;
  let Uses = [BDLAME_STATE];
  let Defs = [BDLAME_STATE];
  let DecoderNamespace = "BDLAME";
}

// CUSTOM-1 R3 matrix compute format.
class BDLAME_R3Compute<bits<7> funct7, dag outs, dag ins,
                       string mnemonic, string operands>
    : RVInst<outs, ins, mnemonic, operands, [], InstFormatOther> {
  bits<5> rs2;
  bits<5> rs1;
  bits<5> dest;
  let Inst{31-25} = funct7;
  let Inst{24-20} = rs2;
  let Inst{19-15} = rs1;
  let Inst{14-12} = 0b000;
  let Inst{11-7} = dest;
  let Inst{6-0} = OPC_CUSTOM_1.Value;
  let Predicates = [HasVendorXBDLAME];
  let hasSideEffects = 1;
  let mayLoad = 0;
  let mayStore = 0;
  let hasNoSchedulingInfo = 1;
  let Uses = [BDLAME_STATE];
  let Defs = [BDLAME_STATE];
  let DecoderNamespace = "BDLAME";
}

// CUSTOM-1 memory format. The instruction variant fixes ab and the operand
// class constrains mr4 to M or Acc. Encoded mr5 is {ab, mr4}.
class BDLAME_R3Memory<bits<7> funct7, bit ab, bit isAcc,
                      dag outs, dag ins, string mnemonic, string operands,
                      bit isLoad, bit isStore>
    : RVInst<outs, ins, mnemonic, operands, [], InstFormatOther> {
  bits<5> rs2;
  bits<5> rs1;
  bits<3> mr;
  let Inst{31-25} = funct7;
  let Inst{24-20} = rs2;
  let Inst{19-15} = rs1;
  let Inst{14-12} = 0b000;
  let Inst{11} = ab;
  let Inst{10} = isAcc;
  let Inst{9-7} = mr;
  let Inst{6-0} = OPC_CUSTOM_1.Value;
  let Predicates = [HasVendorXBDLAME];
  let hasSideEffects = 1;
  let mayLoad = isLoad;
  let mayStore = isStore;
  let hasNoSchedulingInfo = 1;
  let Uses = [BDLAME_STATE];
  let Defs = [BDLAME_STATE];
  let DecoderNamespace = "BDLAME";
}

// CUSTOM-0 Event I-type format. The six-bit event ID is encoded in [27:22].
class BDLAME_Event<bits<2> eventOp, bits<6> eventId, string mnemonic>
    : RVInst<(outs), (ins GPR:$rs1), mnemonic, "$rs1", [], InstFormatOther> {
  bits<5> rs1;
  let Inst{31-28} = 0b0000;
  let Inst{27-22} = eventId;
  let Inst{21-20} = eventOp;
  let Inst{19-15} = rs1;
  let Inst{14-12} = 0b011;
  let Inst{11-7} = 0b00000;
  let Inst{6-0} = OPC_CUSTOM_0.Value;
  let Predicates = [HasVendorXBDLAME];
  let hasSideEffects = 1;
  let mayLoad = 0;
  let mayStore = 0;
  let hasNoSchedulingInfo = 1;
  let Uses = [BDLAME_STATE];
  let Defs = [BDLAME_STATE];
  let DecoderNamespace = "BDLAME";
}

def BDLAME_MRegAsmOperand : AsmOperandClass {
  let Name = "BDLAMEMRegAsm";
  let ParserMethod = "parseBDLAMEMReg";
  let RenderMethod = "addRegOperands";
}
def BDLAME_MRegOperand : RegisterOperand<BDLAMEMReg> {
  let ParserMatchClass = BDLAME_MRegAsmOperand;
  let PrintMethod = "printBDLAMEMReg";
}

def BDLAME_AccRegAsmOperand : AsmOperandClass {
  let Name = "BDLAMEAccRegAsm";
  let ParserMethod = "parseBDLAMEAccReg";
  let RenderMethod = "addRegOperands";
}
def BDLAME_AccRegOperand : RegisterOperand<BDLAMEAccReg> {
  let ParserMatchClass = BDLAME_AccRegAsmOperand;
  let PrintMethod = "printBDLAMEAccReg";
}
def BDLAME_AccMemRegOperand : RegisterOperand<BDLAMEAccMemReg> {
  let ParserMatchClass = BDLAME_AccRegAsmOperand;
  let PrintMethod = "printBDLAMEAccReg";
}


def BDLAME_MdRegAsmOperand : AsmOperandClass {
  let Name = "BDLAMEMdRegAsm";
  let ParserMethod = "parseBDLAMEMdReg";
  let RenderMethod = "addRegOperands";
}
def BDLAME_MdRegOperand : RegisterOperand<BDLAMEMdReg> {
  let ParserMatchClass = BDLAME_MdRegAsmOperand;
  let PrintMethod = "printBDLAMEMdReg";
}

def BDLAME_AdRegAsmOperand : AsmOperandClass {
  let Name = "BDLAMEAdRegAsm";
  let ParserMethod = "parseBDLAMEAdReg";
  let RenderMethod = "addRegOperands";
}
def BDLAME_AdRegOperand : RegisterOperand<BDLAMEAdReg> {
  let ParserMatchClass = BDLAME_AdRegAsmOperand;
  let PrintMethod = "printBDLAMEAdReg";
}

def BDLAME_GroupModeAsmOperand : AsmOperandClass {
  let Name = "BDLAMEGroupMode";
  let PredicateMethod = "isBDLAMEGroupMode";
  let RenderMethod = "addImmOperands";
  let DiagnosticType = "InvalidBDLAMEGroupMode";
  let DiagnosticString = "group mode immediate must be 0 or 2";
}
def bdlame_group_mode_imm
    : RISCVOp, ImmLeaf<XLenVT, "return Imm == 0 || Imm == 2;"> {
  let ParserMatchClass = BDLAME_GroupModeAsmOperand;
  let EncoderMethod = "getImmOpValue";
  let DecoderMethod = "decodeBDLAMEGroupModeOperand";
  let OperandType = "OPERAND_UIMM5";
  let MCOperandPredicate = [{
    int64_t Imm;
    return MCOp.evaluateAsConstantImm(Imm) && (Imm == 0 || Imm == 2);
  }];
}

// Descriptor queries and updates.
def BDLAME_MGETTYP
    : BDLAME_R2<0b1010001, 0b00010, (outs GPR:$rd),
                (ins BDLAME_MdRegOperand:$rs1), "mgettyp", "$rd, $rs1">;
def BDLAME_MSETTYP
    : BDLAME_R2<0b1010001, 0b00011, (outs BDLAME_MdRegOperand:$rd),
                (ins GPR:$rs1), "msettyp", "$rd, $rs1">;
def BDLAME_AGETTYP
    : BDLAME_R2<0b1010001, 0b00000, (outs GPR:$rd),
                (ins BDLAME_AdRegOperand:$rs1), "agettyp", "$rd, $rs1">;
def BDLAME_ASETTYP
    : BDLAME_R2<0b1010001, 0b00001, (outs BDLAME_AdRegOperand:$rd),
                (ins GPR:$rs1), "asettyp", "$rd, $rs1">;

// Tile dimensions and cooperative mode.
def BDLAME_MSETTILEM
    : BDLAME_R2<0b1101011, 0b00000, (outs GPR:$rd),
                (ins GPR:$rs1), "msettilem", "$rd, $rs1">;
def BDLAME_MSETTILEK
    : BDLAME_R2<0b1101011, 0b00001, (outs GPR:$rd),
                (ins GPR:$rs1), "msettilek", "$rd, $rs1">;
def BDLAME_MSETTILEN
    : BDLAME_R2<0b1101011, 0b00010, (outs GPR:$rd),
                (ins GPR:$rs1), "msettilen", "$rd, $rs1">;
def BDLAME_MSETGROUPMODE
    : BDLAME_R2<0b1101011, 0b00011, (outs GPR:$rd),
                (ins GPR:$rs1), "msetgroupmode", "$rd, $rs1">;
def BDLAME_MSETGROUPMODEI
    : BDLAME_R2I<0b1101011, 0b00100, (outs GPR:$rd),
                 (ins bdlame_group_mode_imm:$uimm5),
                 "msetgroupmodei", "$rd, $uimm5">;

// Whole-M widening conversion and matrix multiplication.
def BDLAME_MCONV_EW
    : BDLAME_R2<0b1010001, 0b01101, (outs BDLAME_MRegOperand:$rd),
                (ins BDLAME_MRegOperand:$rs1), "mconv.ew", "$rd, $rs1">;

def BDLAME_MMULACC_2D
    : BDLAME_R3Compute<0b1001010, (outs BDLAME_AccRegOperand:$dest),
                       (ins BDLAME_AccRegOperand:$dest_in,
                            BDLAME_MRegOperand:$rs1,
                            BDLAME_MRegOperand:$rs2),
                       "mmulacc.2d", "$dest, $rs1, $rs2"> {
  let Constraints = "$dest = $dest_in";
}
def BDLAME_MMUL_2D
    : BDLAME_R3Compute<0b1101100, (outs BDLAME_AccRegOperand:$dest),
                       (ins BDLAME_MRegOperand:$rs1,
                            BDLAME_MRegOperand:$rs2),
                       "mmul.2d", "$dest, $rs1, $rs2">;
def BDLAME_MMULSP_2D
    : BDLAME_R3Compute<0b1101110, (outs BDLAME_AccRegOperand:$dest),
                       (ins BDLAME_MRegOperand:$rs1,
                            BDLAME_MRegOperand:$rs2),
                       "mmulsp.2d", "$dest, $rs1, $rs2">;
def BDLAME_MMULSPACC_2D
    : BDLAME_R3Compute<0b1101111, (outs BDLAME_AccRegOperand:$dest),
                       (ins BDLAME_AccRegOperand:$dest_in,
                            BDLAME_MRegOperand:$rs1,
                            BDLAME_MRegOperand:$rs2),
                       "mmulspacc.2d", "$dest, $rs1, $rs2"> {
  let Constraints = "$dest = $dest_in";
}

multiclass BDLAME_MemoryRole<bits<7> funct7, string mnemonic,
                             bit isLoad, bit isStore> {
  def _A : BDLAME_R3Memory<funct7, 0, 0,
                           !if(isLoad, (outs BDLAME_MRegOperand:$mr), (outs)),
                           !if(isLoad,
                               (ins BasePtr:$rs1, GPR:$rs2),
                               (ins BDLAME_MRegOperand:$mr,
                                    BasePtr:$rs1, GPR:$rs2)),
                           mnemonic, "$mr, (${rs1}), $rs2, A", isLoad, isStore>;
  def _B : BDLAME_R3Memory<funct7, 1, 0,
                           !if(isLoad, (outs BDLAME_MRegOperand:$mr), (outs)),
                           !if(isLoad,
                               (ins BasePtr:$rs1, GPR:$rs2),
                               (ins BDLAME_MRegOperand:$mr,
                                    BasePtr:$rs1, GPR:$rs2)),
                           mnemonic, "$mr, (${rs1}), $rs2, B", isLoad, isStore>;
  def _C : BDLAME_R3Memory<funct7, 0, 1,
                           !if(isLoad,
                               (outs BDLAME_AccMemRegOperand:$mr), (outs)),
                           !if(isLoad,
                               (ins BasePtr:$rs1, GPR:$rs2),
                               (ins BDLAME_AccMemRegOperand:$mr,
                                    BasePtr:$rs1, GPR:$rs2)),
                           mnemonic, "$mr, (${rs1}), $rs2, C", isLoad, isStore>;
}
defm BDLAME_MLS_ST : BDLAME_MemoryRole<0b1010100, "mls.st", 1, 0>;
defm BDLAME_MSS_ST : BDLAME_MemoryRole<0b1010110, "mss.st", 0, 1>;

def BDLAME_MSS_TST
    : BDLAME_R3Memory<0b1010111, 0, 1, (outs),
                      (ins BDLAME_AccMemRegOperand:$mr,
                           BasePtr:$rs1, GPR:$rs2),
                      "mss.tst", "$mr, (${rs1}), $rs2, C", 0, 1>;

multiclass BDLAME_FactorLoad<bits<7> funct7, string mnemonic> {
  def _A : BDLAME_R3Memory<funct7, 0, 0, (outs),
                           (ins BDLAME_MRegOperand:$mr,
                                BasePtr:$rs1,
                                GPR:$rs2),
                           mnemonic, "$mr, (${rs1}), $rs2, A", 1, 0>;
  def _B : BDLAME_R3Memory<funct7, 1, 0, (outs),
                           (ins BDLAME_MRegOperand:$mr,
                                BasePtr:$rs1,
                                GPR:$rs2),
                           mnemonic, "$mr, (${rs1}), $rs2, B", 1, 0>;
}
defm BDLAME_MLFACTOR_MX : BDLAME_FactorLoad<0b1101000, "mlfactor.mx">;
defm BDLAME_MLFACTOR_NV : BDLAME_FactorLoad<0b1101010, "mlfactor.nv">;

def BDLAME_MLSPARSE
    : BDLAME_R3Memory<0b1101101, 1, 0, (outs),
                      (ins BDLAME_MRegOperand:$mr,
                           BasePtr:$rs1, GPR:$rs2),
                      "mlsparse", "$mr, (${rs1}), $rs2, B", 1, 0>;

multiclass BDLAME_Events<bits<2> eventOp, string operation> {
  foreach EventId = 0-63 in {
    defvar EventIdString = !cast<string>(EventId);
    defvar EventIdName = !if(!lt(EventId, 10),
                             !strconcat("0", EventIdString), EventIdString);
    defvar Mnemonic = !strconcat("m.", operation, ".", EventIdString);
    def _#EventIdName : BDLAME_Event<eventOp, EventId, Mnemonic> {
      let AsmString = Mnemonic # "\t$rs1";
    }
  }
}
defm BDLAME_MINQUIRE_EVENTID : BDLAME_Events<0b00, "inquire">;
defm BDLAME_MARRIVE_EVENTID : BDLAME_Events<0b01, "arrive">;
defm BDLAME_MWFE_EVENTID : BDLAME_Events<0b10, "wfe">;
defm BDLAME_MCLEAR_EVENTID : BDLAME_Events<0b11, "clear">;
