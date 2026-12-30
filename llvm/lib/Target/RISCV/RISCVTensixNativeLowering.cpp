//===-- RISCVTensixNativeLowering.cpp -------------------------------------===//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include "RISCVTensixNativeLowering.h"
#include "MCTargetDesc/RISCVBaseInfo.h"
#include "RISCVSubtarget.h"
#include "RISCVTensixIRVerification.h"
#include "llvm/CodeGen/SelectionDAG.h"
#include "llvm/IR/IntrinsicsTT.h"
#include "llvm/Support/ErrorHandling.h"

using namespace llvm;

namespace {
void attachIssueMemory(MachineSDNode *Node, SelectionDAG &DAG,
                       MachineMemOperand::Flags Access) {
  MachineMemOperand *MMO = DAG.getMachineFunction().getMachineMemOperand(
      MachinePointerInfo(), Access | MachineMemOperand::MOVolatile, 4,
      Align(4));
  DAG.setNodeMemRefs(Node, {MMO});
}
} // namespace

SDValue llvm::lowerTensixNativeIntrinsic(SDValue Op, SelectionDAG &DAG,
                                           const RISCVSubtarget &ST) {
  auto ID = static_cast<Intrinsic::ID>(Op.getConstantOperandVal(1));
  const auto TemplateKind = getTensixReplayTemplateKind(ID);
  const bool Clear =
      ID == Intrinsic::tt_wh_mop_clear || ID == Intrinsic::tt_bh_mop_clear;
  const bool Control = ID == Intrinsic::tt_wh_mop_control_write ||
                       ID == Intrinsic::tt_bh_mop_control_write;
  unsigned TemplateOpcode = 0;
  if (TemplateKind) {
    switch (*TemplateKind) {
    case TensixReplayTemplateKind::Begin:
      TemplateOpcode = RISCV::PseudoTTReplayTemplateBegin;
      break;
    case TensixReplayTemplateKind::End:
      TemplateOpcode = RISCV::PseudoTTReplayTemplateEnd;
      break;
    case TensixReplayTemplateKind::Execute:
      TemplateOpcode = RISCV::PseudoTTReplayTemplateExecute;
      break;
    case TensixReplayTemplateKind::Mop:
      TemplateOpcode = RISCV::PseudoTTReplayTemplateMop;
      break;
    }
  }
  const auto *Binding = RISCV::lookupTensixIntrinsic(ID);
  const auto *Info =
      Binding ? RISCV::lookupTensixInstructionByOpcode(Binding->Opcode)
              : nullptr;
  const bool Word =
      ID == Intrinsic::tt_wh_issue_word || ID == Intrinsic::tt_bh_issue_word;
  const auto *WordMachine =
      Word ? RISCV::getTensixMachineInfoByRawOpcode(Op.getConstantOperandVal(3))
           : nullptr;
  const bool WormholePortWord =
      WordMachine && WordMachine->WormholeDynamicFields;
  if (!Info && !Clear && !Control && !TemplateOpcode && !Word)
    return SDValue();
  if (!ST.hasVendorXTTTensixBH() && !ST.hasVendorXTTTensixWH())
    reportFatalUsageError("Tensix intrinsic requires +xtttensixbh");
  if (auto Arch = getTensixIntrinsicArchitecture(ID)) {
    if ((*Arch == RISCV::TensixSFPUArchitecture::Wormhole) !=
        ST.hasVendorXTTTensixWH())
      reportFatalUsageError(
          TemplateKind || ID == Intrinsic::tt_wh_mop_execute
              ? "Replay intrinsic architecture does not match target feature"
              : "Tensix intrinsic architecture does not match target feature");
  }
  if (ST.hasVendorXTTTensixWH() &&
      ((Word && !WormholePortWord) ||
       (Binding && !RISCV::isTensixWormholeIntrinsic(ID))))
    reportFatalUsageError("Tensix intrinsic is not supported on Wormhole");
  SDLoc DL(Op);
  if (Word) {
    // The issue-word fold encoded every field; only the port store remains.
    const auto *Machine = WordMachine;
    unsigned Port = Op.getConstantOperandVal(2);
    if (!Machine || RISCV::isTensixFieldPortOpcode(Machine->Opcode) ||
        Port > unsigned(RISCV::TensixInstructionPort::BriscToTrisc2))
      reportFatalUsageError("invalid compiler-private Tensix issue word");
    SDValue Address =
        DAG.getConstant(RISCV::getTensixInstructionPortAddress(
                            static_cast<RISCV::TensixInstructionPort>(Port)),
                        DL, MVT::i32);
    MachineSDNode *Node =
        DAG.getMachineNode(Machine->PortOpcode, DL, MVT::Other,
                           {DAG.getTargetConstant(Port, DL, MVT::i32),
                            Op.getOperand(4), Address, Op.getOperand(0)});
    attachIssueMemory(Node, DAG,
                      MachineMemOperand::MOLoad | MachineMemOperand::MOStore);
    return SDValue(Node, 0);
  }
  if (Control) {
    auto *Constant = dyn_cast<ConstantSDNode>(Op.getOperand(3));
    // Machine immediates use a signed 64-bit container. Keep the i32 payload
    // zero-extended so bit 31 does not turn a legal uimm32 into a negative MI.
    SDValue Value =
        Constant ? DAG.getTargetConstant(Constant->getZExtValue(), DL, MVT::i64)
                 : Op.getOperand(3);
    unsigned Scratch = Constant ? 2 : 1;
    SmallVector<EVT, 3> Results(Scratch, MVT::i32);
    Results.push_back(MVT::Other);
    MachineSDNode *Node = DAG.getMachineNode(
        Constant ? RISCV::PseudoTTMOPControlWriteImm
                 : RISCV::PseudoTTMOPControlWrite,
        DL, DAG.getVTList(Results),
        {DAG.getTargetConstant(Op.getConstantOperandVal(2), DL, MVT::i32),
         Value, Op.getOperand(0)});
    attachIssueMemory(Node, DAG, MachineMemOperand::MOStore);
    return SDValue(Node, Scratch);
  }
  if (TemplateOpcode) {
    SmallVector<SDValue, 5> Fields;
    for (unsigned I = 2; I != Op.getNumOperands(); ++I)
      Fields.push_back(DAG.getTargetConstant(
          uint32_t(Op.getConstantOperandVal(I)), DL, MVT::i64));
    Fields.push_back(Op.getOperand(0));
    bool TemplateMop = TemplateOpcode == RISCV::PseudoTTReplayTemplateMop;
    SmallVector<EVT, 3> Results(TemplateMop ? 2 : 0, MVT::i32);
    Results.push_back(MVT::Other);
    MachineSDNode *Node =
        DAG.getMachineNode(TemplateOpcode, DL, DAG.getVTList(Results), Fields);
    // Actual recording/execution boundaries retain ordinary REPLAY's memory
    // ordering through effect normalization and final control replacement.
    // End is only an issue-order marker, not an executed memory operation.
    if (TemplateMop)
      attachIssueMemory(Node, DAG, MachineMemOperand::MOStore);
    else if (TemplateOpcode != RISCV::PseudoTTReplayTemplateEnd)
      attachIssueMemory(Node, DAG,
                        MachineMemOperand::MOLoad | MachineMemOperand::MOStore);
    return SDValue(Node, Results.size() - 1);
  }
  bool Port = Binding && Binding->IssueKind == 1;
  bool Mop = Clear || (Binding && Binding->IssueKind == 2);
  const auto *Machine =
      Binding ? RISCV::getTensixMachineInfo(Binding->Opcode) : nullptr;
  if (Port && !RISCV::isTensixFieldPortOpcode(Machine->Opcode))
    reportFatalUsageError(
        "Tensix instruction-port issue reached selection without its "
        "issue-word fold");
  SmallVector<SDValue, 16> Operands;
  unsigned First = Port || Mop ? 3 : 2;
  if (Port || Mop)
    Operands.push_back(
        DAG.getTargetConstant(Op.getConstantOperandVal(2), DL, MVT::i32));
  if (Info)
    for (unsigned I = 0; I != Info->NumFields; ++I) {
      SDValue Value = Op.getOperand(First + I);
      Operands.push_back(
          Port ? Value
               : DAG.getTargetConstant(
                     cast<ConstantSDNode>(Value)->getZExtValue(), DL, MVT::i32));
    }
  Operands.push_back(Op.getOperand(0));
  unsigned Scratch = Port ? 3 : Mop ? 2 : 0;
  SmallVector<EVT> Results(Scratch, MVT::i32);
  Results.push_back(MVT::Other);
  unsigned Opcode = Clear  ? unsigned(RISCV::PseudoTTMOPClear)
                    : Port ? Machine->PortOpcode
                    : Mop  ? Machine->MopOpcode
                           : Machine->Opcode;
  MachineSDNode *Node =
      DAG.getMachineNode(Opcode, DL, DAG.getVTList(Results), Operands);
  auto MemoryFlags = MachineMemOperand::MOStore;
  if (!Mop)
    MemoryFlags |= MachineMemOperand::MOLoad;
  attachIssueMemory(Node, DAG, MemoryFlags);
  return SDValue(Node, Scratch);
}
