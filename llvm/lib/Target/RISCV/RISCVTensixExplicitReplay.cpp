//===-- RISCVTensixExplicitReplay.cpp ------------------------------------===//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include "RISCVTensixExplicitReplay.h"
#include "MCTargetDesc/RISCVBaseInfo.h"
#include "RISCV.h"
#include "RISCVMachineFunctionInfo.h"
#include "RISCVRegisterInfo.h"
#include "RISCVSubtarget.h"
#include "RISCVTensixBoundLowering.h"
#include "RISCVTensixMacro.h"
#include "llvm/ADT/BitVector.h"
#include "llvm/ADT/STLExtras.h"
#include "llvm/ADT/ScopeExit.h"
#include "llvm/ADT/SetVector.h"
#include "llvm/ADT/SmallSet.h"
#include "llvm/CodeGen/MachineDominators.h"
#include "llvm/CodeGen/MachineFunction.h"
#include "llvm/CodeGen/MachineFunctionPass.h"
#include "llvm/CodeGen/MachineInstr.h"
#include "llvm/CodeGen/MachineInstrBuilder.h"
#include "llvm/CodeGen/MachineInstrBundle.h"
#include "llvm/CodeGen/MachineMemOperand.h"
#include "llvm/CodeGen/MachineRegisterInfo.h"
#include "llvm/CodeGen/TargetRegisterInfo.h"
#include "llvm/IR/DiagnosticInfo.h"
#include "llvm/IR/Function.h"
#include "llvm/IR/InstIterator.h"
#include "llvm/IR/Instructions.h"
#include "llvm/IR/IntrinsicInst.h"
#include "llvm/IR/LLVMContext.h"
#include "llvm/IR/Module.h"
#include "llvm/InitializePasses.h"
#include "llvm/MC/MCInst.h"
#include <limits>

using namespace llvm;

namespace {
bool isDirectSFPURecordedOpcode(unsigned Opcode) {
  // Explicit replay receives static Dst fields and bounded native state
  // operations. Their descriptors own all physical effects, reconstructed at
  // execution against current contents. Automatic arithmetic mining remains
  // separate; MOP and CC-stack words are not admitted. Dynamic Dst captures
  // use their scalar-aware receiver and project to these same native effects.
  switch (Opcode) {
  case RISCV::TTSFPIADDCCLT:
  case RISCV::TTSFPISUBCCLT:
  case RISCV::TTSFPIADDCCGE:
  case RISCV::TTSFPISUBCCGE:
  case RISCV::TTSFPSHFT2Copy4:
  case RISCV::TTSFPSHFT2Rotate4:
  case RISCV::TTSFPSHFT2:
  case RISCV::TTSFPLOAD:
  case RISCV::TTSFPSTORE:
  case RISCV::TTSFPENCC:
  case RISCV::TTSFPCONFIGC11:
  case RISCV::TTSFPCONFIGC12:
  case RISCV::TTSFPCONFIGC13:
  case RISCV::TTSFPCONFIGC14:
  case RISCV::TTSFPCONFIGLane:
  case RISCV::TTSFPCONFIGReset:
    return true;
  default:
    return isDirectSFPUArithmetic(Opcode);
  }
}

bool isRecordedOpcode(unsigned Opcode) {
  return isDirectSFPURecordedOpcode(Opcode) || isOrdinaryRecordedOpcode(Opcode);
}

bool hasOrdinaryIssueMemory(const MachineInstr &MI) {
  return all_of(MI.memoperands(), [](const MachineMemOperand *MMO) {
    return MMO->isVolatile() && MMO->isLoad() && MMO->isStore() &&
           !MMO->isAtomic() && MMO->getSize() == LocationSize::precise(4);
  });
}

bool isDstPayload(unsigned Opcode) {
  return Opcode == RISCV::PseudoTTReplayTemplateDstWord ||
         Opcode == RISCV::PseudoTTSFPUDstRecordWord;
}

Expected<unsigned> receiveRecordOnlyOpcode(const MachineInstr &MI,
                                           const MachineFunction &MF) {
  bool Template = MI.getOpcode() == RISCV::PseudoTTReplayTemplateWord;
  unsigned OpcodeField = Template ? 1 : 0;
  if (MI.getNumOperands() <= OpcodeField ||
      MI.getNumExplicitOperands() <= OpcodeField ||
      !MI.getOperand(OpcodeField).isImm() ||
      MI.getOperand(OpcodeField).getImm() < 0 ||
      uint64_t(MI.getOperand(OpcodeField).getImm()) >
          std::numeric_limits<unsigned>::max())
    return createStringError(
        "explicit SFPU record payload requires a native opcode");
  unsigned Opcode = unsigned(MI.getOperand(OpcodeField).getImm());
  if (!isRecordedOpcode(Opcode))
    return createStringError(
        "explicit SFPU replay word is not a supported direct native issue");
  const auto &Desc =
      MF.getSubtarget<RISCVSubtarget>().getInstrInfo()->get(Opcode);
  unsigned Explicit = OpcodeField + 1 + Desc.getNumOperands();
  if (MI.getNumOperands() < Explicit || MI.getNumExplicitOperands() != Explicit)
    return createStringError(
        "explicit SFPU record payload has the wrong native operand count");
  unsigned Uses = 0, Defs = 0;
  for (const MachineOperand &MO : MI.implicit_operands()) {
    if (!MO.isReg() || MO.getReg() != RISCV::TT_ISSUE || MO.getSubReg() ||
        MO.isUndef() || MO.isEarlyClobber() || MO.isRenamable())
      return createStringError(
          "record-only word must have only issue ordering effects");
    (MO.isDef() ? Defs : Uses)++;
  }
  if (Uses != 1 || Defs != 1 || MI.getNumOperands() != Explicit + 2)
    return createStringError(
        "record-only word must have exact issue ordering effects");
  return Opcode;
}

Expected<TensixRecordedWord> readDstCapture(const MachineInstr &MI,
                                            const MachineFunction &MF) {
  const auto &ST = MF.getSubtarget<RISCVSubtarget>();
  if ((MI.isBundled() && !isTensixReplayBundleMember(MI)) ||
      MI.peekDebugInstrNum())
    return createStringError(
        "replay Dst capture has unmodeled instruction effects");
  if (Error E = verifyTensixMachineEffects(MI))
    return std::move(E);
  if (Error E = verifyTensixMachineOperands(MI, MF.getRegInfo(),
                                            *ST.getRegisterInfo()))
    return std::move(E);
  bool Payload = isDstPayload(MI.getOpcode());
  unsigned First =
      MI.getOpcode() == RISCV::PseudoTTReplayTemplateDstWord ? 3 : 2;
  bool Load = Payload ? MI.getOperand(First).getImm() == RISCV::TTSFPLOAD
                      : MI.getOpcode() == RISCV::PseudoTTSFPLOAD;
  if (Payload && MI.getOperand(First).getImm() != RISCV::TTSFPLOAD &&
      MI.getOperand(First).getImm() != RISCV::TTSFPSTORE)
    return createStringError("replay Dst payload must encode LOAD or STORE");
  if (Payload && !MI.hasOneMemOperand())
    return createStringError(
        "replay Dst capture lost its instruction-port store");
  for (const MachineMemOperand *MMO : MI.memoperands())
    if (!MMO->isVolatile() || !MMO->isStore() || MMO->isLoad() ||
        MMO->isAtomic() || MMO->getSize() != LocationSize::precise(4))
      return createStringError(
          "replay Dst capture has a foreign memory effect");
  unsigned Offset = Payload ? First + 3 : Load ? 4 : 3;
  unsigned Data = Payload ? First + 1 : Load ? 0 : 2;
  auto Physical = [&](unsigned Index) -> int64_t {
    return Payload ? MI.getOperand(Index).getImm()
                   : MI.getOperand(Index).getReg().id();
  };
  TensixRecordedWord Word{Load ? RISCV::TTSFPLOAD : RISCV::TTSFPSTORE, {}, &MI};
  Word.Operands.push_back(
      {TensixRecordedOperand::Kind::Register, Physical(Data)});
  if (Load)
    Word.Operands.push_back({TensixRecordedOperand::Kind::Register,
                             Physical(Payload ? First + 2 : 3)});
  else if (Payload && Physical(First + 2) != Physical(Data))
    return createStringError(
        "replay STORE payload has a noncanonical old field");
  Word.Operands.push_back({TensixRecordedOperand::Kind::CapturedScalar,
                           MI.getOperand(Offset).getReg().id()});
  Word.Operands.push_back({TensixRecordedOperand::Kind::Immediate,
                           MI.getOperand(Offset + 1).getImm()});
  Word.Operands.push_back({TensixRecordedOperand::Kind::Immediate,
                           MI.getOperand(Offset + 2).getImm()});
  if (Error E = verifyTensixRecordedWord(Word, MF))
    return std::move(E);
  return Word;
}
} // namespace

bool llvm::isDirectSFPUArithmetic(unsigned Opcode) {
  // These exact forms only update their explicit LReg result. ADD/MUL/MAD
  // retain their two-cycle result dependency in the replay effects below.
  // In particular IADDI's shared CC-def descriptor, CC-setting IADD variants,
  // Dst operations, CONFIG, LUT and cross-lane pipelines are not admitted.
  switch (Opcode) {
  case RISCV::TTSFPADD:
  case RISCV::TTSFPMUL:
  case RISCV::TTSFPMAD:
  case RISCV::TTSFPDIVP2:
  case RISCV::TTSFPADDI:
  case RISCV::TTSFPMULI:
  case RISCV::TTSFPMUL24:
  case RISCV::TTSFPIADD:
  case RISCV::TTSFPISUB:
  case RISCV::TTSFPAND:
  case RISCV::TTSFPOR:
  case RISCV::TTSFPXOR:
  case RISCV::TTSFPNOT:
  case RISCV::TTSFPLOADI:
  case RISCV::TTSFPMOV:
  case RISCV::TTSFPMOVNeg:
  case RISCV::TTSFPMOVAll:
  case RISCV::TTSFPNOP:
    return true;
  default:
    return false;
  }
}

// Ordinary engine words use the same native descriptor and MC field contract
// as direct issue. Replay/MOP controls are not linear recording payloads.
bool llvm::isOrdinaryRecordedOpcode(unsigned Opcode) {
  return RISCV::getTensixMachineInfo(Opcode) && Opcode != RISCV::TTREPLAY &&
         Opcode != RISCV::TTMOP && Opcode != RISCV::TTMOP_CFG;
}

bool llvm::isOrdinaryRecordedCandidate(const MachineInstr &MI) {
  const MCInstrDesc &Desc = MI.getDesc();
  return isOrdinaryRecordedOpcode(MI.getOpcode()) &&
         (!MI.isBundled() || isTensixReplayBundleMember(MI)) &&
         !MI.peekDebugInstrNum() && hasOrdinaryIssueMemory(MI) &&
         MI.getNumExplicitOperands() == Desc.getNumOperands() &&
         MI.getNumOperands() == Desc.getNumOperands() +
                                    Desc.implicit_uses().size() +
                                    Desc.implicit_defs().size();
}

bool llvm::isDirectSFPURecordedCandidate(const MachineInstr &MI) {
  if (!isDirectSFPURecordedOpcode(MI.getOpcode()))
    return false;
  const MCInstrDesc &Desc = MI.getDesc();
  if ((MI.isBundled() && !isTensixReplayBundleMember(MI)) ||
      !MI.memoperands_empty() || MI.peekDebugInstrNum() ||
      MI.getNumExplicitOperands() != Desc.getNumOperands() ||
      MI.getNumOperands() != Desc.getNumOperands() +
                                 Desc.implicit_uses().size() +
                                 Desc.implicit_defs().size())
    return false;
  if (MI.getOpcode() == RISCV::TTSFPADD || MI.getOpcode() == RISCV::TTSFPMUL ||
      MI.getOpcode() == RISCV::TTSFPMAD) {
    // Only direct sources/destinations are covered by these physical effects.
    // Bits 0/1 negate operands; the indirect-address modes need a wider proof.
    const MachineOperand &Mode = MI.getOperand(Desc.getNumOperands() - 1);
    if (!Mode.isImm() || Mode.getImm() < 0 || Mode.getImm() > 3)
      return false;
  }
  for (unsigned I = 0; I != Desc.getNumOperands(); ++I) {
    const MachineOperand &MO = MI.getOperand(I);
    if (MO.isImm()) {
      if (I < Desc.getNumDefs())
        return false;
      continue;
    }
    if (!MO.isReg() || !MO.getReg().isPhysical() || MO.getSubReg() ||
        MO.isUndef() || MO.isEarlyClobber() ||
        (MO.isInternalRead() && !isTensixReplayBundleMember(MI)) ||
        MO.isDef() != (I < Desc.getNumDefs()) ||
        !(MO.isDef() ? RISCV::SFPRRegClass.contains(MO.getReg())
                     : RISCV::SFPRReadRegClass.contains(MO.getReg())))
      return false;
  }
  for (const MachineOperand &MO : MI.implicit_operands()) {
    if (!MO.isReg() || !MO.getReg().isPhysical() || MO.getSubReg() ||
        MO.isUndef() || MO.isEarlyClobber() ||
        (MO.isInternalRead() && !isTensixReplayBundleMember(MI)))
      return false;
    if (MO.isDef() ? !is_contained(Desc.implicit_defs(), MO.getReg().id())
                   : !is_contained(Desc.implicit_uses(), MO.getReg().id()))
      return false;
  }
  for (MCPhysReg Reg : Desc.implicit_uses())
    if (count_if(MI.implicit_operands(), [Reg](const MachineOperand &MO) {
          return MO.isUse() && MO.getReg() == Reg;
        }) != 1)
      return false;
  for (MCPhysReg Reg : Desc.implicit_defs())
    if (count_if(MI.implicit_operands(), [Reg](const MachineOperand &MO) {
          return MO.isDef() && MO.getReg() == Reg;
        }) != 1)
      return false;
  // All result-producing admitted forms except the all-lane copy are tied to
  // their old destination. Preserve the allocated inactive-lane passthrough.
  if (Desc.getNumDefs() && MI.getOpcode() != RISCV::TTSFPMOVAll &&
      MI.getOperand(0).getReg() != MI.getOperand(1).getReg())
    return false;
  return true;
}

void llvm::composeSFPUReplayWord(const MachineInstr &MI,
                                 const RISCVSubtarget &ST,
                                 TensixSFPUReplayEffects &Effects) {
  Effects.PendingSFPU =
      advanceTensixReplayHazard(MI, ST, {Effects.PendingSFPU, 0}).SFPU;
  // Reads precede writes, including destructive old-value ties and implicit
  // native state. Word identity never captures the runtime register value.
  for (const MachineOperand &MO : MI.operands())
    if (MO.isReg() && MO.isUse() &&
        !is_contained(Effects.Defs, MO.getReg().asMCReg()) &&
        !is_contained(Effects.Uses, MO.getReg().asMCReg()))
      Effects.Uses.push_back(MO.getReg().asMCReg());
  for (const MachineOperand &MO : MI.operands())
    if (MO.isReg() && MO.isDef() &&
        !is_contained(Effects.Defs, MO.getReg().asMCReg()))
      Effects.Defs.push_back(MO.getReg().asMCReg());
}

Expected<MachineInstr *>
llvm::createTensixRecordedInstruction(const TensixRecordedWord &Word,
                                      MachineFunction &MF) {
  if (!isRecordedOpcode(Word.Opcode))
    return createStringError(
        "explicit SFPU replay word is not a supported direct native issue");
  const auto &ST = MF.getSubtarget<RISCVSubtarget>();
  const auto &TII = *ST.getInstrInfo();
  const auto &TRI = *ST.getRegisterInfo();
  const MCInstrDesc &Desc = TII.get(Word.Opcode);
  if (Word.Operands.size() != Desc.getNumOperands())
    return createStringError(
        "explicit SFPU replay word has the wrong native operand count");
  MCInst Native;
  Native.setOpcode(Word.Opcode);
  unsigned Captures = 0;
  for (auto [I, Operand] : enumerate(Word.Operands)) {
    if (Operand.OperandKind == TensixRecordedOperand::Kind::CapturedScalar) {
      bool Load = Word.Opcode == RISCV::TTSFPLOAD;
      bool Store = Word.Opcode == RISCV::TTSFPSTORE;
      if (Operand.Value <= 0 || uint64_t(Operand.Value) > UINT32_MAX)
        return createStringError(
            "replay Dst capture has an invalid scalar register");
      Register Reg{unsigned(Operand.Value)};
      const auto &MRI = MF.getRegInfo();
      if (Reg.isVirtual() && Reg.virtRegIndex() >= MRI.getNumVirtRegs())
        return createStringError(
            "replay Dst capture has a foreign virtual GPR");
      const auto *RC = Reg.isVirtual() ? MRI.getRegClassOrNull(Reg) : nullptr;
      if ((!Load && !Store) || I != (Load ? 2u : 1u) || !Word.Capture ||
          (Reg.isVirtual() ? !RC || !RISCV::GPRRegClass.hasSubClassEq(RC)
                           : !RISCV::GPRRegClass.contains(Reg)))
        return createStringError(
            "replay Dst capture requires its exact scalar field");
      ++Captures;
      // Only a descriptor/effect projection, never an emitted or recorded word.
      // The captured address cannot affect register or pipeline effect shape.
      Native.addOperand(MCOperand::createImm(0));
      continue;
    }
    if (Operand.OperandKind != TensixRecordedOperand::Kind::Register &&
        Operand.OperandKind != TensixRecordedOperand::Kind::Immediate)
      return createStringError(
          "explicit SFPU replay word has an unknown operand kind");
    bool IsRegister = Desc.operands()[I].RegClass >= 0;
    if (IsRegister !=
        (Operand.OperandKind == TensixRecordedOperand::Kind::Register))
      return createStringError(
          "explicit SFPU replay word differs from its native operand kind");
    if (IsRegister) {
      if (Operand.Value <= 0 || uint64_t(Operand.Value) >= TRI.getNumRegs())
        return createStringError(
            "explicit SFPU replay word requires a physical register");
      Native.addOperand(
          MCOperand::createReg(MCRegister(unsigned(Operand.Value))));
    } else {
      Native.addOperand(MCOperand::createImm(Operand.Value));
    }
  }
  if (Captures != unsigned(Word.Capture != nullptr))
    return createStringError(
        "replay captured fields lost their recording identity");
  if (Error E = RISCV::verifyTensixMCInstruction(
          Native, TII, TRI, ST.hasVendorXTTTensixWH()))
    return std::move(E);
  MachineInstr *MI = MF.CreateMachineInstr(Desc, DebugLoc());
  MachineInstrBuilder Builder(MF, MI);
  for (auto [I, Operand] : enumerate(Word.Operands)) {
    if (Operand.OperandKind == TensixRecordedOperand::Kind::Register)
      Builder.addReg(unsigned(Operand.Value), I < Desc.getNumDefs()
                                                  ? RegState::Define
                                                  : RegState::NoFlags);
    else
      Builder.addImm(Operand.OperandKind ==
                             TensixRecordedOperand::Kind::CapturedScalar
                         ? 0
                         : Operand.Value);
  }
  if (Error E = verifyTensixMachineOperands(*MI, MF.getRegInfo(), TRI)) {
    MF.deleteMachineInstr(MI);
    return std::move(E);
  }
  if (!isDirectSFPURecordedCandidate(*MI) &&
      !isOrdinaryRecordedCandidate(*MI)) {
    MF.deleteMachineInstr(MI);
    return createStringError(
        "explicit SFPU replay word has unsupported native effects");
  }
  return MI;
}

Error llvm::verifyTensixRecordedWord(const TensixRecordedWord &Word,
                                     const MachineFunction &MF) {
  // The temporary instruction is never inserted into the machine graph.
  auto &Allocator = const_cast<MachineFunction &>(MF);
  auto MI = createTensixRecordedInstruction(Word, Allocator);
  if (!MI)
    return MI.takeError();
  Allocator.deleteMachineInstr(*MI);
  return Error::success();
}

MachineInstrBuilder llvm::insertTensixRecordedPayload(
    MachineInstr &Before, const TensixRecordedWord &Word,
    const RISCVInstrInfo &TII, std::optional<unsigned> Identity) {
  bool Dynamic = Word.Capture != nullptr;
  unsigned Opcode = Dynamic ? (Identity ? RISCV::PseudoTTReplayTemplateDstWord
                                        : RISCV::PseudoTTSFPUDstRecordWord)
                            : (Identity ? RISCV::PseudoTTReplayTemplateWord
                                        : RISCV::PseudoTTSFPURecordWord);
  auto Builder = BuildMI(*Before.getParent(), Before, Before.getDebugLoc(),
                         TII.get(Opcode));
  if (Dynamic) {
    bool Load = Word.Opcode == RISCV::TTSFPLOAD;
    unsigned Scratch = Before.getOpcode() == RISCV::PseudoTTSFPLOAD ? 1 : 0;
    for (unsigned I : {Scratch, Scratch + 1})
      Builder.addReg(Before.getOperand(I).getReg(),
                     RegState::Define | RegState::EarlyClobber);
    if (Identity)
      Builder.addImm(*Identity);
    Builder.addImm(Word.Opcode).addImm(Word.Operands[0].Value);
    Builder.addImm(Word.Operands[Load ? 1 : 0].Value);
    Builder.addReg(unsigned(Word.Operands[Load ? 2 : 1].Value));
    Builder.addImm(Word.Operands[Load ? 3 : 2].Value);
    Builder.addImm(Word.Operands[Load ? 4 : 3].Value);
    if (Before.memoperands_empty())
      Builder.addMemOperand(Before.getMF()->getMachineMemOperand(
          MachinePointerInfo(),
          MachineMemOperand::MOStore | MachineMemOperand::MOVolatile, 4,
          Align(4)));
    else
      Builder.cloneMemRefs(Before);
  } else {
    if (Identity)
      Builder.addImm(*Identity);
    Builder.addImm(Word.Opcode);
    for (const auto &Operand : Word.Operands)
      Builder.addImm(Operand.Value);
  }
  return Builder;
}

Expected<TensixRecordedWord>
llvm::getTensixRecordedWord(const MachineInstr &MI, const MachineFunction &MF) {
  if (MI.getOpcode() == RISCV::TTSFPLOADFull ||
      MI.getOpcode() == RISCV::PseudoTTSFPLOADFull)
    return createStringError(
        "full LOAD is not supported in replay recording");
  if (MI.getOpcode() == RISCV::PseudoTTSFPLOAD ||
      MI.getOpcode() == RISCV::PseudoTTSFPSTORE || isDstPayload(MI.getOpcode()))
    return readDstCapture(MI, MF);
  bool IsTemplate = MI.getOpcode() == RISCV::PseudoTTReplayTemplateWord;
  bool IsPayload =
      MI.getOpcode() == RISCV::PseudoTTSFPURecordWord || IsTemplate;
  unsigned OpcodeField = IsTemplate ? 1 : 0;
  if ((MI.isBundled() && !isTensixReplayBundleMember(MI)) ||
      MI.peekDebugInstrNum() ||
      (!MI.memoperands_empty() &&
       (IsPayload || !isOrdinaryRecordedCandidate(MI))))
    return createStringError(
        "explicit SFPU recorded word has unmodeled instruction effects");
  unsigned Opcode = MI.getOpcode();
  if (IsPayload) {
    auto Received = receiveRecordOnlyOpcode(MI, MF);
    if (!Received)
      return Received.takeError();
    Opcode = *Received;
  }
  if (!isRecordedOpcode(Opcode))
    return createStringError(
        "explicit SFPU replay word is not a supported direct native issue");
  const auto &ST = MF.getSubtarget<RISCVSubtarget>();
  const MCInstrDesc &Desc = ST.getInstrInfo()->get(Opcode);
  unsigned First = IsPayload ? OpcodeField + 1 : 0;
  if (MI.getNumExplicitOperands() != First + Desc.getNumOperands())
    return createStringError(
        "explicit SFPU record payload has the wrong native operand count");
  if (IsPayload) {
    for (const MachineOperand &MO : MI.implicit_operands())
      if (MO.isReg() && MO.isInternalRead() &&
          !isTensixReplayBundleMember(MI))
        return createStringError(
            "record-only word must have only issue ordering effects");
  } else {
    if (!isDirectSFPURecordedCandidate(MI) && !isOrdinaryRecordedCandidate(MI))
      return createStringError(
          "explicit SFPU replay word has unsupported native effects");
    if (Error E = verifyTensixMachineEffects(MI))
      return std::move(E);
    if (Error E = verifyTensixMachineOperands(MI, MF.getRegInfo(),
                                              *ST.getRegisterInfo()))
      return std::move(E);
  }
  TensixRecordedWord Word{Opcode, {}};
  for (unsigned I = 0; I != Desc.getNumOperands(); ++I) {
    const MachineOperand &MO = MI.getOperand(First + I);
    bool IsRegister = Desc.operands()[I].RegClass >= 0;
    if (IsPayload) {
      if (!MO.isImm())
        return createStringError(
            "record-only native operands must be immediate payload fields");
      Word.Operands.push_back({IsRegister
                                   ? TensixRecordedOperand::Kind::Register
                                   : TensixRecordedOperand::Kind::Immediate,
                               MO.getImm()});
    } else if (IsRegister) {
      if (!MO.isReg() || !MO.getReg().isPhysical() || MO.getSubReg() ||
          MO.isUndef() ||
          (MO.isInternalRead() && !isTensixReplayBundleMember(MI)) ||
          MO.isRenamable())
        return createStringError(
            "explicit SFPU replay requires exact physical operands");
      Word.Operands.push_back(
          {TensixRecordedOperand::Kind::Register, MO.getReg().id()});
    } else {
      if (!MO.isImm())
        return createStringError(
            "explicit SFPU replay requires native immediate fields");
      Word.Operands.push_back(
          {TensixRecordedOperand::Kind::Immediate, MO.getImm()});
    }
  }
  if (Error E = verifyTensixRecordedWord(Word, MF))
    return std::move(E);
  return Word;
}

Expected<TensixSFPUReplayEffects>
llvm::getTensixExplicitReplayEffects(ArrayRef<TensixRecordedWord> Words,
                                     const MachineFunction &MF) {
  if (Words.empty() || Words.size() > TensixReplaySlotCount)
    return createStringError(
        "explicit SFPU replay body must fit 32 instruction slots");
  TensixSFPUReplayEffects Effects;
  auto &Allocator = const_cast<MachineFunction &>(MF);
  for (const auto &Word : Words) {
    auto MI = createTensixRecordedInstruction(Word, Allocator);
    if (!MI)
      return MI.takeError();
    composeSFPUReplayWord(**MI, MF.getSubtarget<RISCVSubtarget>(), Effects);
    Allocator.deleteMachineInstr(*MI);
  }
  // The control itself reads configuration/issue state, even a one-word NOP
  // recording. No arithmetic-output profitability condition applies here.
  for (MCRegister Reg :
       {MCRegister(RISCV::TT_CONFIG), MCRegister(RISCV::TT_ISSUE)})
    if (!is_contained(Effects.Uses, Reg))
      Effects.Uses.push_back(Reg);
  if (!is_contained(Effects.Defs, MCRegister(RISCV::TT_ISSUE)))
    Effects.Defs.push_back(RISCV::TT_ISSUE);
  llvm::sort(Effects.Uses);
  llvm::sort(Effects.Defs);
  return Effects;
}

namespace {
// Copied byte-for-byte from the frozen A1 CallPreservation class. Delete the
// old class when integration transfers ownership; do not retain two
// classifiers.
class CallPreservation {
  DenseMap<const Function *, bool> Proven;
  SmallPtrSet<const Function *, 8> Visiting;

  static bool isScalar(Type *Ty) {
    return Ty->isPointerTy() ||
           (Ty->isIntegerTy() && Ty->getIntegerBitWidth() <= 64);
  }

  static bool isPureIntrinsic(const IntrinsicInst &II) {
    // Inspect the intrinsic identity, not overridable call-site attributes.
    switch (II.getIntrinsicID()) {
    case Intrinsic::assume:
      return true;
    case Intrinsic::expect:
    case Intrinsic::expect_with_probability:
    case Intrinsic::bswap:
    case Intrinsic::bitreverse:
      return II.getType()->isIntegerTy() &&
             II.getType()->getIntegerBitWidth() <= 64;
    default:
      return false;
    }
  }

  bool preserves(const Instruction &I) {
    if (const auto *Call = dyn_cast<CallBase>(&I)) {
      if (!isa<CallInst>(I) || Call->isInlineAsm() ||
          Call->hasOperandBundles() || Call->getCallingConv() != CallingConv::C)
        return false;
      if (const auto *II = dyn_cast<IntrinsicInst>(Call))
        return isPureIntrinsic(*II);
      const Function *Callee = Call->getCalledFunction();
      return Callee && preserves(*Callee);
    }
    if (const auto *Load = dyn_cast<LoadInst>(&I))
      return !Load->isAtomic() && isScalar(Load->getType());
    if (isa<FenceInst, CondBrInst, UncondBrInst, SwitchInst, ReturnInst>(I))
      return true;
    switch (I.getOpcode()) {
    case Instruction::PHI:
    case Instruction::Select:
    case Instruction::Freeze:
    case Instruction::ICmp:
    case Instruction::GetElementPtr:
    case Instruction::Trunc:
    case Instruction::ZExt:
    case Instruction::SExt:
    case Instruction::BitCast:
    case Instruction::PtrToInt:
    case Instruction::IntToPtr:
    case Instruction::Add:
    case Instruction::Sub:
    case Instruction::And:
    case Instruction::Or:
    case Instruction::Xor:
    case Instruction::Shl:
    case Instruction::LShr:
    case Instruction::AShr:
      return isScalar(I.getType()) &&
             llvm::all_of(I.operands(), [](const Use &Operand) {
               return isScalar(Operand->getType());
             });
    default:
      // This includes stores, atomics, inline assembly, target operations and
      // arithmetic that could introduce a call with an unproved machine ABI.
      return false;
    }
  }

  bool preserves(const Function &F) {
    if (auto It = Proven.find(&F); It != Proven.end())
      return It->second;
    if (!F.hasExactDefinition() || F.isInterposable() ||
        F.hasFnAttribute(Attribute::Naked) || F.hasFnAttribute("interrupt") ||
        F.getCallingConv() != CallingConv::C || F.isVarArg() ||
        !(F.getReturnType()->isVoidTy() || isScalar(F.getReturnType())) ||
        !llvm::all_of(
            F.args(),
            [](const Argument &Arg) { return isScalar(Arg.getType()); }) ||
        !Visiting.insert(&F).second)
      return false;
    bool Result = llvm::all_of(
        instructions(F), [this](const Instruction &I) { return preserves(I); });
    Visiting.erase(&F);
    Proven[&F] = Result;
    return Result;
  }

public:
  bool preserves(const MachineInstr &MI) {
    if (!MI.isCall() || MI.isInlineAsm())
      return false;
    const Function *Callee = nullptr;
    for (const MachineOperand &Operand : MI.operands()) {
      if (!Operand.isGlobal())
        continue;
      const auto *Candidate = dyn_cast<Function>(Operand.getGlobal());
      if (!Candidate || Callee || Operand.getOffset() != 0)
        return false;
      Callee = Candidate;
    }
    return Callee && preserves(*Callee);
  }
};

} // namespace

bool llvm::hasTensixReplayEffects(const MachineInstr &MI,
                                  ArrayRef<MCRegister> Uses,
                                  ArrayRef<MCRegister> Defs, bool AllowMemory) {
  if ((MI.isBundled() && !isTensixReplayBundleMember(MI)) ||
      (!AllowMemory && !MI.memoperands_empty()) ||
      MI.getNumExplicitOperands() != 4 ||
      MI.getNumOperands() != 4 + Uses.size() + Defs.size())
    return false;
  SmallVector<MCRegister, 16> ActualUses, ActualDefs;
  for (const MachineOperand &MO : MI.implicit_operands()) {
    if (!MO.isReg() || !MO.getReg().isPhysical() || MO.getSubReg() ||
        MO.isUndef() || MO.isEarlyClobber() ||
        (MO.isInternalRead() && !isTensixReplayBundleMember(MI)) ||
        MO.isRenamable())
      return false;
    (MO.isDef() ? ActualDefs : ActualUses).push_back(MO.getReg().asMCReg());
  }
  llvm::sort(ActualUses);
  llvm::sort(ActualDefs);
  return ArrayRef(ActualUses) == Uses && ArrayRef(ActualDefs) == Defs;
}
std::optional<TensixReplayIssue>
llvm::getTensixReplayIssue(const MachineInstr &MI) {
  if (MI.getOpcode() == RISCV::PseudoTTExplicitSFPUReplay)
    return TensixReplayIssue{RISCV::TTREPLAY, 0, 0};
  if (MI.getOpcode() == RISCV::PseudoTTSFPURecordWord ||
      MI.getOpcode() == RISCV::PseudoTTSFPUDstRecordWord)
    return TensixReplayIssue{MI.getOpcode(), 0, 0};
  if (RISCV::getTensixEncoding(MI.getOpcode()))
    return TensixReplayIssue{MI.getOpcode(), 0, 0};
  if (const auto *Info = RISCV::getTensixMachineInfoByPort(MI.getOpcode())) {
    // Field-form REPLAY/MOP control keeps logical fields after the port.
    unsigned PortIndex = RISCV::getTensixPortOperandIndex(MI.getDesc());
    if (PortIndex >= MI.getNumOperands() ||
        PortIndex >= MI.getNumExplicitOperands() ||
        !MI.getOperand(PortIndex).isImm())
      return std::nullopt;
    return TensixReplayIssue{Info->Opcode,
                             unsigned(MI.getOperand(PortIndex).getImm()),
                             PortIndex + 1};
  }
  if (MI.getOpcode() == RISCV::PseudoTTSFPLOAD ||
      MI.getOpcode() == RISCV::PseudoTTSFPLOADFull ||
      MI.getOpcode() == RISCV::PseudoTTSFPSTORE)
    return TensixReplayIssue{MI.getOpcode(), 0, 0};
  return std::nullopt;
}

Expected<uint32_t> llvm::getTensixReplayMask(const MachineInstr &MI,
                                             unsigned First) {
  // Logical fields: load_mode, execute_while_loading, len, start_idx.
  if (MI.getNumOperands() < First + 4 ||
      MI.getNumExplicitOperands() < First + 4 ||
      !MI.getOperand(First).isImm() || !MI.getOperand(First + 1).isImm() ||
      !MI.getOperand(First + 2).isImm() || !MI.getOperand(First + 3).isImm())
    return createStringError("Tensix replay control must remain static");
  if (MI.getOperand(First).getImm() < 0 || MI.getOperand(First).getImm() > 1)
    return createStringError("Tensix replay load field must be a bit");
  int64_t Length = MI.getOperand(First + 2).getImm();
  int64_t Start = MI.getOperand(First + 3).getImm();
  if (Length <= 0 || Start < 0 || Start >= TensixReplaySlotCount ||
      Length > TensixReplaySlotCount - Start)
    return createStringError(
        "Tensix replay range must fit 32 instruction slots");
  return uint32_t(((uint64_t(1) << Length) - 1) << Start);
}

static Error verifyReplayBundleMembers(const TensixIssueBundle &Result) {
  const MachineInstr &Header = *Result.Header;
  if (Header.getOpcode() != RISCV::PseudoTTExplicitSFPUReplay ||
      Header.getNumExplicitOperands() != 4)
    return createStringError(
        "bound Tensix SFPU bundle has no verified issue order");
  auto Mask = getTensixReplayMask(Header, 0);
  if (!Mask)
    return Mask.takeError();
  if (Header.getOperand(0).getImm() != 1 || Header.getOperand(1).getImm() < 0 ||
      Header.getOperand(1).getImm() > 1)
    return createStringError(
        "explicit replay bundle requires a recording header");
  if (any_of(Header.operands(), [](const MachineOperand &MO) {
        return MO.isReg() && MO.isInternalRead();
      }))
    return createStringError(
        "explicit replay bundle header cannot read an internal definition");
  if (Error E = verifyTensixMachineEffects(Header))
    return E;
  if (Result.End->getOpcode() != RISCV::PseudoTTReplayRecordEnd)
    return createStringError(
        "explicit replay bundle requires its final record end marker");
  unsigned Count = 0;
  for (const MachineInstr *MI : drop_begin(Result.Members)) {
    if (MI == Result.End)
      break;
    if (MI->isDebugInstr())
      continue;
    if (MI->isCall() || MI->isInlineAsm() || MI->isTerminator() ||
        MI->getOpcode() == RISCV::PseudoTTReplayRecordEnd ||
        MI->getOpcode() == RISCV::PseudoTTReplayTemplateBegin ||
        MI->getOpcode() == RISCV::PseudoTTReplayTemplateEnd)
      return createStringError("explicit replay bundle cannot contain scalar "
                               "control or nested records");
    if (RISCV::getTensixMachineInfoByPort(MI->getOpcode())) {
      unsigned Port = RISCV::getTensixPortOperandIndex(MI->getDesc());
      if (MI->getNumOperands() < MI->getDesc().getNumOperands() ||
          MI->getNumExplicitOperands() != MI->getDesc().getNumOperands() ||
          Port >= MI->getNumOperands() ||
          Port >= MI->getNumExplicitOperands() || !MI->getOperand(Port).isImm())
        return createStringError("explicit replay bundle requires a complete "
                                 "static instruction-port shape");
    }
    if (auto Issue = getTensixReplayIssue(*MI)) {
      if (Issue->Stream != 0 || Issue->Opcode == RISCV::TTREPLAY ||
          Issue->Opcode == RISCV::TTMOP || Issue->Opcode == RISCV::TTMOP_CFG)
        return createStringError(
            "explicit replay bundle cannot contain another instruction stream "
            "or sequencer control");
      ++Count;
    } else if (MI->mayLoadOrStore() || MI->hasUnmodeledSideEffects() ||
               MI->isBarrier() || MI->isPosition() || MI->isPHI()) {
      return createStringError(
          "explicit replay bundle has an unsupported scalar interleave");
    }
  }
  if (Count != uint64_t(Header.getOperand(2).getImm()))
    return createStringError("explicit replay bundle final issue count " +
                             Twine(Count) + " differs from declared length " +
                             Twine(Header.getOperand(2).getImm()));
  return Error::success();
}

Expected<TensixIssueBundle>
llvm::getTensixIssueBundle(const MachineInstr &Bundle) {
  const MachineBasicBlock *BB = Bundle.getParent();
  if (!BB || !Bundle.isBundle() || Bundle.isBundledWithPred() ||
      !Bundle.isBundledWithSucc())
    return createStringError(
        "bound Tensix SFPU bundle has no verified issue order");
  TensixIssueBundle Result{&Bundle, nullptr, nullptr, {}};
  auto It = std::next(Bundle.getIterator());
  for (;;) {
    if (It == BB->instr_end() || !It->isBundledWithPred() || It->isBundle())
      return createStringError(
          "explicit replay bundle has inconsistent boundaries");
    Result.Members.push_back(&*It);
    if (!It->isBundledWithSucc())
      break;
    ++It;
  }
  Result.Header = Result.Members.front();
  Result.End = Result.Members.back();
  const MachineInstr &Header = *Result.Header;
  Result.IsMacro = Header.getOpcode() == RISCV::TTSFPLOADMACROFP32Even;
  if (Result.IsMacro) {
    auto Drain = drop_begin(Result.Members);
    if (Result.Members.size() != 1 + TensixMacroDrainIssues ||
        any_of(Drain, [](const MachineInstr *MI) {
          return MI->getOpcode() != RISCV::TTSFPNOP;
        }))
      return createStringError("SFPLOADMACRO bundle requires four consecutive "
                               "SFPNOP load-unit drain issues");
  } else if (Error E = verifyReplayBundleMembers(Result)) {
    return E;
  }

  // Reconstruct finalizeBundle's dependency contract from the actual members.
  // In particular, uses precede defs, and a physical internal read requires
  // every register unit to have been defined earlier, not merely an alias.
  const auto &TRI = *Bundle.getMF()->getSubtarget().getRegisterInfo();
  SmallSetVector<Register, 32> LocalDefs;
  BitVector DefinedUnits(TRI.getNumRegUnits());
  SmallSet<Register, 8> DeadDefs, KilledUses, UndefUses;
  SmallSetVector<Register, 8> ExternUses;
  SmallVector<std::pair<Register, Register>, 4> Ties;
  SmallVector<const MachineInstr *, 4> MemoryMembers;
  bool FrameSetup = false, FrameDestroy = false;
  for (const MachineInstr *MI : Result.Members) {
    if (MI->isDebugInstr())
      continue;
    // Operand ranges use descriptor-sized prefixes, including for variadic
    // instructions. Check actual storage before querying those ranges.
    if (MI->getNumOperands() < MI->getDesc().getNumOperands())
      return createStringError(
          "explicit replay bundle requires a complete native operand shape");
    for (const MachineOperand &MO : MI->operands()) {
      if (MO.isRegMask())
        return createStringError(
            "explicit replay bundle has no register-mask preservation ABI");
      if (MO.isReg() && MO.isDef() && MO.isInternalRead())
        return createStringError(
            "explicit replay bundle definition cannot be an internal read");
    }
    for (const MachineOperand &MO : MI->all_uses()) {
      Register Reg = MO.getReg();
      if (!Reg)
        continue;
      bool Internal =
          Reg.isVirtual()
              ? LocalDefs.contains(Reg)
              : all_of(TRI.regunits(Reg.asMCReg()), [&](MCRegUnit Unit) {
                  return DefinedUnits[static_cast<unsigned>(Unit)];
                });
      if (MO.isInternalRead() && !Internal)
        return createStringError("explicit replay bundle internal read lacks "
                                 "its earlier definition");
      if (MO.isInternalRead() != Internal)
        return createStringError("explicit replay bundle earlier definition "
                                 "requires an internal read");
      if (Internal) {
        if (MO.isKill())
          DeadDefs.insert(Reg);
      } else {
        if (ExternUses.insert(Reg) && MO.isUndef())
          UndefUses.insert(Reg);
        if (MO.isKill())
          KilledUses.insert(Reg);
        if (MO.isTied() && Reg.isVirtual())
          Ties.emplace_back(
              MI->getOperand(MI->findTiedOperandIdx(MO.getOperandNo()))
                  .getReg(),
              Reg);
      }
    }
    for (const MachineOperand &MO : MI->all_defs()) {
      Register Reg = MO.getReg();
      if (!Reg)
        continue;
      if (LocalDefs.insert(Reg)) {
        if (!MO.isDead() && Reg.isPhysical())
          for (MCRegUnit Unit : TRI.regunits(Reg.asMCReg()))
            DefinedUnits.set(static_cast<unsigned>(Unit));
      } else if (!MO.isDead()) {
        DeadDefs.erase(Reg);
      }
      if (MO.isDead())
        DeadDefs.insert(Reg);
    }
    FrameSetup |= MI->getFlag(MachineInstr::FrameSetup);
    FrameDestroy |= MI->getFlag(MachineInstr::FrameDestroy);
    if (MI->mayLoadOrStore())
      MemoryMembers.push_back(MI);
  }
  for (const MachineInstr *MI : Result.Members)
    if (MI->getOpcode() == RISCV::PseudoTTSFPURecordWord) {
      auto Opcode = receiveRecordOnlyOpcode(*MI, *Bundle.getMF());
      if (!Opcode)
        return Opcode.takeError();
    }
  auto BadAggregate = [] {
    return createStringError(
        "explicit replay bundle aggregate effects differ from its members");
  };
  if (Bundle.getNumExplicitOperands() ||
      Bundle.getNumOperands() != LocalDefs.size() + ExternUses.size() ||
      Bundle.getFlag(MachineInstr::FrameSetup) != FrameSetup ||
      Bundle.getFlag(MachineInstr::FrameDestroy) != FrameDestroy)
    return BadAggregate();
  SmallSet<Register, 32> SeenDefs, SeenUses;
  for (const MachineOperand &MO : Bundle.operands()) {
    if (!MO.isReg() || !MO.getReg() || !MO.isImplicit() || MO.getSubReg() ||
        MO.isInternalRead() || MO.isEarlyClobber() || MO.isRenamable())
      return BadAggregate();
    Register Reg = MO.getReg();
    if (MO.isDef()) {
      if (!LocalDefs.contains(Reg) || !SeenDefs.insert(Reg).second ||
          MO.isDead() != DeadDefs.contains(Reg) || MO.isUndef())
        return BadAggregate();
    } else if (!ExternUses.contains(Reg) || !SeenUses.insert(Reg).second ||
               MO.isKill() != KilledUses.contains(Reg) ||
               MO.isUndef() != UndefUses.contains(Reg)) {
      return BadAggregate();
    }
    if (MO.isTied()) {
      const MachineOperand &Other =
          Bundle.getOperand(Bundle.findTiedOperandIdx(MO.getOperandNo()));
      auto Tie = MO.isDef() ? std::make_pair(Reg, Other.getReg())
                            : std::make_pair(Other.getReg(), Reg);
      if (!is_contained(Ties, Tie))
        return BadAggregate();
    }
  }
  for (auto [Def, Use] : Ties) {
    auto DefIt = find_if(Bundle.operands(), [Def](const MachineOperand &MO) {
      return MO.isDef() && MO.getReg() == Def;
    });
    auto UseIt = find_if(Bundle.operands(), [Use](const MachineOperand &MO) {
      return MO.isUse() && MO.getReg() == Use;
    });
    if (DefIt == Bundle.operands_end() || UseIt == Bundle.operands_end() ||
        !DefIt->isTied() || !UseIt->isTied() ||
        Bundle.findTiedOperandIdx(DefIt->getOperandNo()) !=
            UseIt->getOperandNo())
      return BadAggregate();
  }
  // Match cloneMergedMemRefs, including its conservative empty projection and
  // identical-first-member de-duplication. Compare semantics, not MMO pointers.
  SmallVector<const MachineMemOperand *, 4> ExpectedMemory;
  auto SameMemory = [](auto A, auto B) {
    return std::equal(A.begin(), A.end(), B.begin(), B.end(),
                      [](const auto *L, const auto *R) { return *L == *R; });
  };
  if (!MemoryMembers.empty()) {
    append_range(ExpectedMemory, MemoryMembers.front()->memoperands());
    for (const MachineInstr *MI : drop_begin(MemoryMembers)) {
      if (ExpectedMemory.empty())
        break;
      if (SameMemory(MemoryMembers.front()->memoperands(), MI->memoperands()))
        continue;
      if (MI->memoperands_empty()) {
        ExpectedMemory.clear();
        break;
      }
      append_range(ExpectedMemory, MI->memoperands());
    }
  }
  if (!SameMemory(ArrayRef(ExpectedMemory), Bundle.memoperands()))
    return createStringError(
        "explicit replay bundle aggregate memory differs from its members");
  return Result;
}

static bool isTensixIssueBundleMember(const MachineInstr &MI,
                                     bool ReplayOnly) {
  const MachineBasicBlock *BB = MI.getParent();
  if (!BB || !MI.isBundledWithPred() || MI.isBundle())
    return false;
  auto It = MI.getIterator();
  while (It->isBundledWithPred()) {
    if (It == BB->instr_begin())
      return false;
    --It;
  }
  auto Bundle = getTensixIssueBundle(*It);
  if (!Bundle) {
    consumeError(Bundle.takeError());
    return false;
  }
  return (!ReplayOnly || !Bundle->IsMacro) &&
         is_contained(Bundle->Members, &MI);
}

bool llvm::isTensixReplayBundleMember(const MachineInstr &MI) {
  return ::isTensixIssueBundleMember(MI, true);
}

bool llvm::isTensixIssueBundleMember(const MachineInstr &MI) {
  return ::isTensixIssueBundleMember(MI, false);
}

namespace {

void retainLivePhysicalRegister(MachineFunction &MF, MCRegister Reg) {
  auto &MRI = MF.getRegInfo();
  MRI.clearKillFlags(Reg);
  for (MachineOperand &MO : MRI.def_operands(Reg))
    MO.setIsDead(false);
}

void retainLivePhysicalEffects(MachineFunction &MF,
                               const TensixSFPUReplayEffects &Effects) {
  for (MCRegister Reg : Effects.Uses)
    retainLivePhysicalRegister(MF, Reg);
  for (MCRegister Reg : Effects.Defs)
    retainLivePhysicalRegister(MF, Reg);
}

void addExecutionEffects(MachineInstrBuilder &Builder,
                         const TensixSFPUReplayEffects &Effects) {
  const MCInstrDesc &Desc = Builder->getDesc();
  for (MCRegister Reg : Effects.Uses)
    if (!is_contained(Desc.implicit_uses(), Reg.id()))
      Builder.addReg(Reg, RegState::Implicit);
  for (MCRegister Reg : Effects.Defs)
    if (!is_contained(Desc.implicit_defs(), Reg.id()))
      Builder.addReg(Reg, RegState::Define | RegState::Implicit);
}

struct ReplayTemplate {
  unsigned Identity;
  TensixReplayTemplateMode Mode;
  TensixReplayTemplatePlacement Placement;
  unsigned FixedStart;
  MachineInstr *Begin;
  MachineInstr *End = nullptr;
  SmallVector<MachineInstr *, 16> Body;
  SmallVector<TensixRecordedWord, 16> Words;
  SmallVector<MachineInstr *, 4> Executions;
  TensixSFPUReplayEffects Effects;
};

struct TemplateInventory {
  SmallVector<ReplayTemplate, 4> Templates;
  DenseMap<unsigned, unsigned> Identities;
  DenseMap<const MachineInstr *, unsigned> Begins;
  DenseMap<const MachineInstr *, unsigned> Executions;
  struct MOPBinding {
    MachineInstr *Instruction;
    unsigned Template;
    unsigned Slot;
  };
  SmallVector<MOPBinding, 4> MOPBindings;
  using MOPState = std::array<BitVector, 7>;
  DenseMap<const MachineInstr *, MOPState> MOPStates;
  DenseMap<const MachineInstr *, BitVector> MOPExecutions;
};

struct FinalTemplate {
  SmallVector<unsigned, 16> Gaps;
  SmallVector<TensixRecordedWord, 16> Words;
  TensixSFPUReplayEffects Effects;
  std::optional<unsigned> Start;
};

bool isTemplateControl(unsigned Opcode) {
  return Opcode == RISCV::PseudoTTReplayTemplateBegin ||
         Opcode == RISCV::PseudoTTReplayTemplateEnd ||
         Opcode == RISCV::PseudoTTReplayTemplateExecute ||
         Opcode == RISCV::PseudoTTReplayTemplateMop;
}

bool hasTemplates(const MachineFunction &MF) {
  return any_of(MF, [](const MachineBasicBlock &MBB) {
    return any_of(MBB, [](const MachineInstr &MI) {
      return isTemplateControl(MI.getOpcode()) ||
             MI.getOpcode() == RISCV::PseudoTTReplayTemplateWord ||
             MI.getOpcode() == RISCV::PseudoTTReplayTemplateDstWord;
    });
  });
}

Expected<unsigned> unsignedOperand(const MachineInstr &MI, unsigned Index) {
  if (MI.getNumOperands() <= Index ||
      MI.getNumOperands() < MI.getDesc().getNumOperands() ||
      MI.getNumExplicitOperands() <= Index || !MI.getOperand(Index).isImm() ||
      MI.getOperand(Index).getImm() < 0 ||
      uint64_t(MI.getOperand(Index).getImm()) >
          std::numeric_limits<unsigned>::max())
    return createStringError(
        "structured replay requires unsigned compiler identity and controls");
  return unsigned(MI.getOperand(Index).getImm());
}

bool hasTemplateEffects(const MachineInstr &MI,
                        const TensixSFPUReplayEffects &Expected) {
  SmallVector<MCRegister, 16> Uses, Defs;
  for (const MachineOperand &MO : MI.implicit_operands()) {
    if (!MO.isReg() || !MO.getReg().isPhysical() || MO.getSubReg() ||
        MO.isUndef() || MO.isInternalRead() || MO.isEarlyClobber() ||
        MO.isRenamable())
      return false;
    (MO.isDef() ? Defs : Uses).push_back(MO.getReg().asMCReg());
  }
  llvm::sort(Uses);
  llvm::sort(Defs);
  return Uses == Expected.Uses && Defs == Expected.Defs &&
         MI.getNumOperands() ==
             MI.getNumExplicitOperands() + Uses.size() + Defs.size();
}

bool isMOPOwner(const MachineInstr &MI) {
  unsigned Opcode = MI.getOpcode();
  if (Opcode == RISCV::TTMOP || Opcode == RISCV::TTMOP_CFG ||
      Opcode == RISCV::PseudoTTMOPControlWrite ||
      Opcode == RISCV::PseudoTTMOPControlWriteImm ||
      Opcode == RISCV::PseudoTTReplayTemplateMop ||
      Opcode == RISCV::PseudoTTMOPClear ||
      RISCV::getTensixMachineInfoByMop(Opcode))
    return true;
  if (const auto *Port = RISCV::getTensixMachineInfoByPort(Opcode))
    return Port->Opcode == RISCV::TTMOP || Port->Opcode == RISCV::TTMOP_CFG;
  return false;
}

bool isMOPExecution(const MachineInstr &MI) {
  if (MI.getOpcode() == RISCV::TTMOP)
    return true;
  if (const auto *Port = RISCV::getTensixMachineInfoByPort(MI.getOpcode()))
    return Port->Opcode == RISCV::TTMOP;
  return false;
}

bool isTemplateRecordedIssue(const MachineInstr &MI) {
  return RISCV::getTensixEncoding(MI.getOpcode()) ||
         RISCV::getTensixMachineInfoByPort(MI.getOpcode()) ||
         MI.getOpcode() == RISCV::PseudoTTSFPLOAD ||
         MI.getOpcode() == RISCV::PseudoTTSFPLOADFull ||
         MI.getOpcode() == RISCV::PseudoTTSFPSTORE ||
         MI.getOpcode() == RISCV::PseudoTTReplayTemplateWord ||
         MI.getOpcode() == RISCV::PseudoTTReplayTemplateDstWord;
}

void collectMOPExecutions(MachineFunction &MF, TemplateInventory &Inventory) {
  using Slots = TemplateInventory::MOPState;
  unsigned Count = Inventory.Templates.size();
  auto empty = [&] {
    Slots Result;
    for (auto &Slot : Result)
      Slot.resize(Count);
    return Result;
  };
  DenseMap<const MachineBasicBlock *, Slots> In, Out;
  DenseMap<const MachineInstr *, const TemplateInventory::MOPBinding *> Bindings;
  for (const auto &Binding : Inventory.MOPBindings)
    Bindings.try_emplace(Binding.Instruction, &Binding);
  for (const MachineBasicBlock &MBB : MF) {
    In.try_emplace(&MBB, empty());
    Out.try_emplace(&MBB, empty());
  }
  auto transfer = [&](const MachineBasicBlock &MBB, Slots State, bool Collect) {
    for (const MachineInstr &MI : MBB) {
      if (Collect && (Inventory.Begins.contains(&MI) ||
                      MI.getOpcode() == RISCV::PseudoTTReplayRecordEnd))
        Inventory.MOPStates.try_emplace(&MI, State);
      if (auto Found = Bindings.find(&MI); Found != Bindings.end()) {
        const auto &Binding = *Found->second;
        State[Binding.Slot - 2].reset();
        State[Binding.Slot - 2].set(Binding.Template);
      } else if (RISCV::getTensixMachineInfoByMop(MI.getOpcode()) ||
                 MI.getOpcode() == RISCV::PseudoTTMOPClear) {
        if (MI.getNumOperands() > 2 && MI.getOperand(2).isImm()) {
          int64_t RawSlot = MI.getOperand(2).getImm();
          if (RawSlot >= 2 && RawSlot <= 8)
            State[unsigned(RawSlot) - 2].reset();
        }
      } else if (Collect && isMOPExecution(MI)) {
        BitVector Used(Count);
        for (const auto &Slot : State)
          Used |= Slot;
        if (Used.none())
          continue;
        Inventory.MOPExecutions.try_emplace(&MI, Used);
      }
    }
    return State;
  };
  bool Changed;
  do {
    Changed = false;
    for (const MachineBasicBlock &MBB : MF) {
      Slots Incoming = empty();
      for (const MachineBasicBlock *Pred : MBB.predecessors())
        for (unsigned Slot = 0; Slot != 7; ++Slot)
          Incoming[Slot] |= Out.find(Pred)->second[Slot];
      Slots Next = transfer(MBB, Incoming, false);
      In[&MBB] = std::move(Incoming);
      if (Next != Out.find(&MBB)->second) {
        Out[&MBB] = std::move(Next);
        Changed = true;
      }
    }
  } while (Changed);
  for (const MachineBasicBlock &MBB : MF)
    transfer(MBB, In.find(&MBB)->second, true);
}

Expected<TemplateInventory> collectTemplates(MachineFunction &MF,
                                             bool RequirePrepared) {
  TemplateInventory Result;
  CallPreservation Calls;
  SmallVector<MachineInstr *, 8> Executions;
  SmallVector<MachineInstr *, 8> MOPBindings;

  for (MachineBasicBlock &MBB : MF) {
    std::optional<unsigned> Active;
    for (MachineInstr &MI : MBB) {
      unsigned Opcode = MI.getOpcode();
      if (MI.isBundled())
        return createStringError(
            "structured replay requires an unbundled native issue stream");
      const bool MOP = isMOPOwner(MI);
      if ((MI.isCall() || MI.isInlineAsm()) && (Active || !Calls.preserves(MI)))
        return createStringError(
            "structured replay has no call or inline-asm preservation ABI");
      if (Opcode == RISCV::PseudoTTReplayTemplateBegin) {
        if (Active)
          return createStringError("structured replay recordings cannot nest");
        if (MI.getNumExplicitDefs() || MI.getNumExplicitOperands() != 4)
          return createStringError(
              "structured replay begin has invalid controls or roles");
        if (Error E = verifyTensixMachineEffects(MI))
          return std::move(E);
        auto Identity = unsignedOperand(MI, 0);
        if (!Identity)
          return Identity.takeError();
        auto Mode = unsignedOperand(MI, 1);
        if (!Mode)
          return Mode.takeError();
        auto Placement = unsignedOperand(MI, 2);
        if (!Placement)
          return Placement.takeError();
        auto Start = unsignedOperand(MI, 3);
        if (!Start)
          return Start.takeError();
        if (*Mode > unsigned(TensixReplayTemplateMode::RecordAndExecute) ||
            *Placement > unsigned(TensixReplayTemplatePlacement::Fixed) ||
            *Start >= TensixReplaySlotCount ||
            (*Placement == unsigned(TensixReplayTemplatePlacement::Automatic) &&
             *Start != 0))
          return createStringError("invalid structured replay mode or placement");
        unsigned Index = Result.Templates.size();
        if (!Result.Identities.try_emplace(*Identity, Index).second)
          return createStringError(
              "structured replay identity has multiple record producers");
        Result.Templates.push_back(
            {*Identity, TensixReplayTemplateMode(*Mode),
             TensixReplayTemplatePlacement(*Placement), *Start, &MI});
        Result.Begins.try_emplace(&MI, Index);
        Active = Index;
        continue;
      }
      if (Opcode == RISCV::PseudoTTReplayTemplateEnd) {
        if (!Active || MI.getNumExplicitDefs() ||
            MI.getNumExplicitOperands() != 1)
          return createStringError("structured replay end has no active record");
        ReplayTemplate &T = Result.Templates[*Active];
        auto Identity = unsignedOperand(MI, 0);
        if (!Identity)
          return Identity.takeError();
        if (*Identity != T.Identity)
          return createStringError(
              "structured replay end has a different identity");
        if (Error E = verifyTensixMachineEffects(MI))
          return std::move(E);
        T.End = &MI;
        auto Effects = getTensixExplicitReplayEffects(T.Words, MF);
        if (!Effects)
          return Effects.takeError();
        T.Effects = std::move(*Effects);
        Active.reset();
        continue;
      }
      if (Opcode == RISCV::PseudoTTReplayTemplateExecute) {
        if (Active || MI.getNumExplicitOperands() != 1)
          return createStringError(
              "structured replay execution must be outside recording bodies");
        Executions.push_back(&MI);
        continue;
      }
      if (Opcode == RISCV::PseudoTTReplayTemplateMop) {
        if (Active || MI.getNumExplicitOperands() != 4)
          return createStringError(
              "structured replay MOP binding must be outside recording bodies");
        if (Error E = verifyTensixMachineEffects(MI))
          return std::move(E);
        MOPBindings.push_back(&MI);
        continue;
      }
      if (RISCV::getTensixMachineInfoByMop(Opcode) ||
          Opcode == RISCV::PseudoTTMOPClear) {
        auto Slot = unsignedOperand(MI, 2);
        if (!Slot)
          return Slot.takeError();
        if (*Slot < 2 || *Slot > 8)
          return createStringError(
              "Tensix MOP instruction slot must be in [2, 8]");
      }
      if (Active && MOP)
        return createStringError(
            "structured replay recording cannot contain MOP");
      if ((Opcode == RISCV::PseudoTTReplayTemplateWord ||
           Opcode == RISCV::PseudoTTReplayTemplateDstWord) &&
          !Active)
        return createStringError("symbolic replay word has no recording owner");
      if (!Active)
        continue;
      ReplayTemplate &T = Result.Templates[*Active];
      if (MI.isTerminator())
        return createStringError(
            "structured replay recording cannot cross scalar control flow");
      if (isTensixMacroInstruction(Opcode))
        return createStringError(
            "Tensix replay cannot capture an SFPLOADMACRO issue window");
      if (!isTemplateRecordedIssue(MI))
        continue;
      bool Payload = Opcode == RISCV::PseudoTTReplayTemplateWord ||
                     Opcode == RISCV::PseudoTTReplayTemplateDstWord;
      bool RecordOnly = T.Mode == TensixReplayTemplateMode::RecordOnly;
      if (Payload) {
        auto Identity = unsignedOperand(
            MI, Opcode == RISCV::PseudoTTReplayTemplateDstWord ? 2 : 0);
        if (!Identity)
          return Identity.takeError();
        if (!RecordOnly || *Identity != T.Identity)
          return createStringError(
              "symbolic replay word differs from its recording owner or mode");
      } else if (RequirePrepared && RecordOnly) {
        return createStringError(
            "record-only template was not normalized before machine optimization");
      }
      auto Word = getTensixRecordedWord(MI, MF);
      if (!Word)
        return Word.takeError();
      if (!RISCV::getTensixMachineInfo(Word->Opcode) &&
          !MF.getInfo<RISCVMachineFunctionInfo>()->usesBoundTensixSFPU())
        return createStringError(
            "structured SFPU replay requires the local bound physical ABI");
      T.Body.push_back(&MI);
      T.Words.push_back(std::move(*Word));
    }
    if (Active)
      return createStringError(
          "structured replay recording requires an end in its basic block");
  }

  MachineDominatorTree Dominators(MF);
  for (MachineInstr *MI : MOPBindings) {
    auto Identity = unsignedOperand(*MI, 2);
    if (!Identity)
      return Identity.takeError();
    auto Slot = unsignedOperand(*MI, 3);
    if (!Slot)
      return Slot.takeError();
    if (*Slot < 2 || *Slot > 8)
      return createStringError("structured replay MOP slot must be in [2, 8]");
    auto Found = Result.Identities.find(*Identity);
    if (Found == Result.Identities.end())
      return createStringError(
          "structured replay MOP binding has no record producer");
    ReplayTemplate &T = Result.Templates[Found->second];
    if (!T.End || !Dominators.dominates(T.End, MI))
      return createStringError(
          "structured replay recording must dominate its MOP binding");
    if (any_of(T.Words, [](const TensixRecordedWord &W) {
          return !isOrdinaryRecordedOpcode(W.Opcode);
        }))
      return createStringError(
          "structured replay MOP binding requires ordinary engine words");
    Result.MOPBindings.push_back({MI, Found->second, *Slot});
  }
  for (MachineInstr *MI : Executions) {
    auto Identity = unsignedOperand(*MI, 0);
    if (!Identity)
      return Identity.takeError();
    auto Found = Result.Identities.find(*Identity);
    if (Found == Result.Identities.end())
      return createStringError(
          "structured replay execution has no record producer");
    ReplayTemplate &T = Result.Templates[Found->second];
    if (!T.End || !Dominators.dominates(T.End, MI))
      return createStringError(
          "structured replay recording must dominate its execution");
    if (!hasTemplateEffects(*MI, T.Effects)) {
      if (RequirePrepared)
        return createStringError(
            "structured replay execution effects differ from its body");
      if (Error E = verifyTensixMachineEffects(*MI))
        return std::move(E);
    }
    T.Executions.push_back(MI);
    Result.Executions.try_emplace(MI, Found->second);
  }
  collectMOPExecutions(MF, Result);
  return Result;
}

bool prepareTemplates(MachineFunction &MF, TemplateInventory &Inventory) {
  const RISCVInstrInfo &TII = *MF.getSubtarget<RISCVSubtarget>().getInstrInfo();
  bool Changed = false;
  for (ReplayTemplate &T : Inventory.Templates) {
    if (T.Mode == TensixReplayTemplateMode::RecordOnly)
      for (auto [Original, Word] : zip(T.Body, T.Words)) {
        if (Original->getOpcode() == RISCV::PseudoTTReplayTemplateWord ||
            Original->getOpcode() == RISCV::PseudoTTReplayTemplateDstWord)
          continue;
        retainLivePhysicalEffects(MF, T.Effects);
        for (const TensixRecordedOperand &Operand : Word.Operands)
          if (Operand.OperandKind == TensixRecordedOperand::Kind::Register)
            retainLivePhysicalRegister(MF, MCRegister(unsigned(Operand.Value)));
        insertTensixRecordedPayload(*Original, Word, TII, T.Identity)
            .setMIFlags(Original->getFlags());
        Original->eraseFromParent();
        Changed = true;
      }
    for (MachineInstr *Original : T.Executions) {
      if (hasTemplateEffects(*Original, T.Effects))
        continue;
      retainLivePhysicalEffects(MF, T.Effects);
      auto Builder = BuildMI(*Original->getParent(), *Original,
                             Original->getDebugLoc(),
                             TII.get(RISCV::PseudoTTReplayTemplateExecute));
      Builder.addImm(T.Identity)
          .cloneMemRefs(*Original)
          .setMIFlags(Original->getFlags());
      addExecutionEffects(Builder, T.Effects);
      Original->eraseFromParent();
      Changed = true;
    }
  }
  return Changed;
}

Expected<FinalTemplate> finalizeBody(const ReplayTemplate &T,
                                     MachineFunction &MF) {
  FinalTemplate Result;
  const auto &ST = MF.getSubtarget<RISCVSubtarget>();
  TensixReplayHazardState State;
  const TensixRecordedWord Nop{RISCV::TTSFPNOP, {}};
  auto NativeNop = createTensixRecordedInstruction(Nop, MF);
  if (!NativeNop)
    return NativeNop.takeError();
  auto DeleteNop = scope_exit([&] { MF.deleteMachineInstr(*NativeNop); });
  for (const TensixRecordedWord &Word : T.Words) {
    auto Native = createTensixRecordedInstruction(Word, MF);
    if (!Native)
      return Native.takeError();
    auto DeleteNative = scope_exit([&] { MF.deleteMachineInstr(*Native); });
    unsigned Gaps = 0;
    while (needsTensixReplayHazardGap(**Native, ST, State)) {
      if (Result.Words.size() >= TensixReplaySlotCount)
        return createStringError(
            "structured replay hazard repair exceeds replay capacity");
      Result.Words.push_back(Nop);
      ++Gaps;
      State = advanceTensixReplayHazard(**NativeNop, ST, State);
    }
    Result.Gaps.push_back(Gaps);
    Result.Words.push_back(Word);
    if (Result.Words.size() > TensixReplaySlotCount)
      return createStringError(
          "structured replay final words exceed replay capacity");
    State = advanceTensixReplayHazard(**Native, ST, State);
  }
  auto Effects = getTensixExplicitReplayEffects(Result.Words, MF);
  if (!Effects)
    return Effects.takeError();
  Result.Effects = std::move(*Effects);
  if (Result.Effects.Uses != T.Effects.Uses ||
      Result.Effects.Defs != T.Effects.Defs)
    return createStringError(
        "structured replay finalization changed numerical effects");
  return Result;
}

struct MOPSlotState {
  uint8_t MOPKnown = 0;
  uint8_t MOPControlKnown = 0;
  std::array<uint32_t, 7> MOPRequires{};
  bool operator==(const MOPSlotState &Other) const {
    return MOPKnown == Other.MOPKnown &&
           MOPControlKnown == Other.MOPControlKnown &&
           MOPRequires == Other.MOPRequires;
  }
  bool operator!=(const MOPSlotState &Other) const { return !(*this == Other); }
  static MOPSlotState top() {
    MOPSlotState S;
    S.MOPKnown = 0x7f;
    S.MOPControlKnown = 0x3;
    return S;
  }
  void meet(const MOPSlotState &Other) {
    MOPKnown &= Other.MOPKnown;
    MOPControlKnown &= Other.MOPControlKnown;
    for (unsigned I = 0; I != 7; ++I)
      MOPRequires[I] |= Other.MOPRequires[I];
  }
};

struct FinalizedBankState {
  uint32_t RecordedMask = 0;
  // -1 = top, -2 = unknown/conflict, >= 0 = index into interned Words.
  std::array<int, TensixReplaySlotCount> Slots{};
  MOPSlotState MOP;

  FinalizedBankState() { Slots.fill(-2); }
  bool operator==(const FinalizedBankState &Other) const {
    return RecordedMask == Other.RecordedMask && Slots == Other.Slots &&
           MOP == Other.MOP;
  }
  bool operator!=(const FinalizedBankState &Other) const {
    return !(*this == Other);
  }
  static FinalizedBankState top() {
    FinalizedBankState S;
    S.RecordedMask = ~0u;
    S.Slots.fill(-1);
    S.MOP = MOPSlotState::top();
    return S;
  }
  void meet(const FinalizedBankState &Other) {
    RecordedMask &= Other.RecordedMask;
    for (unsigned I = 0; I != TensixReplaySlotCount; ++I) {
      if (Slots[I] == -1)
        Slots[I] = Other.Slots[I];
      else if (Other.Slots[I] != -1 && Slots[I] != Other.Slots[I])
        Slots[I] = -2;
    }
    MOP.meet(Other.MOP);
  }
};

Expected<TensixExplicitReplayAnalysis>
analyzeExplicitReplayImpl(const MachineFunction &MF, bool RequireNormalized) {
  TensixExplicitReplayAnalysis Analysis;
  if (MF.empty())
    return Analysis;

  SmallPtrSet<const MachineBasicBlock *, 16> Reachable;
  SmallVector<const MachineBasicBlock *, 16> Worklist{&MF.front()};
  Reachable.insert(&MF.front());
  while (!Worklist.empty()) {
    const MachineBasicBlock *BB = Worklist.pop_back_val();
    for (const MachineBasicBlock *Succ : BB->successors())
      if (Reachable.insert(Succ).second)
        Worklist.push_back(Succ);
  }

  std::optional<DenseSet<unsigned>> TemplateIDs;
  if (hasTemplates(MF)) {
    auto Inventory =
        collectTemplates(const_cast<MachineFunction &>(MF), RequireNormalized);
    if (!Inventory)
      return Inventory.takeError();
    TemplateIDs.emplace();
    for (const ReplayTemplate &T : Inventory->Templates)
      TemplateIDs->insert(T.Identity);
  }

  SmallVector<TensixRecordedWord, 32> InternedWords;
  auto internWord = [&](const TensixRecordedWord &W) -> int {
    for (auto [Idx, Existing] : enumerate(InternedWords))
      if (Existing == W)
        return static_cast<int>(Idx);
    InternedWords.push_back(W);
    return static_cast<int>(InternedWords.size() - 1);
  };

  DenseMap<const MachineInstr *, unsigned> BundleRecords;
  SmallVector<SmallVector<int, 32>, 4> RecordWordIDs;

  auto matchKCFICallBundle =
      [](MachineBasicBlock::const_instr_iterator It,
         MachineBasicBlock::const_instr_iterator End)
      -> std::optional<MachineBasicBlock::const_instr_iterator> {
    if (!It->isBundle())
      return std::nullopt;
    auto First = std::next(It);
    if (First == End || First->getOpcode() != RISCV::KCFI_CHECK ||
        !First->isBundledWithPred() || !First->isBundledWithSucc())
      return std::nullopt;
    auto Call = std::next(First);
    if (Call == End || !Call->isCall() || !Call->isBundledWithPred() ||
        Call->isBundledWithSucc())
      return std::nullopt;
    return Call;
  };

  const auto *MFI = MF.getInfo<RISCVMachineFunctionInfo>();
  const bool EnforceAllBundles =
      MFI->usesTensixSFPU() || MFI->usesBoundTensixSFPU() || hasTemplates(MF);

  for (const MachineBasicBlock &BB : MF) {
    for (auto It = BB.instr_begin(), End = BB.instr_end(); It != End; ++It) {
      const MachineInstr &MI = *It;
      if (MI.isBundle()) {
        if (auto KCFICall = matchKCFICallBundle(It, End)) {
          It = *KCFICall;
          continue;
        }
        if (!EnforceAllBundles && !isTensixNativeBundle(MI)) {
          auto Next = std::next(It);
          while (Next != End && Next->isBundledWithPred()) {
            It = Next;
            ++Next;
          }
          continue;
        }
        auto Window = getTensixIssueBundle(MI);
        if (!Window)
          return Window.takeError();
        if (!Window->IsMacro) {
          const MachineInstr &Header = *Window->Header;
          unsigned Start = static_cast<unsigned>(Header.getOperand(3).getImm());
          bool ExecWhileLoad = Header.getOperand(1).getImm() != 0;
          SmallVector<const MachineInstr *, 32> Body;
          SmallVector<TensixRecordedWord, 32> Words;
          SmallVector<int, 32> WordIDs;
          for (const MachineInstr *Member : drop_begin(Window->Members)) {
            if (Member == Window->End)
              break;
            if (Member->isDebugInstr() || !getTensixReplayIssue(*Member))
              continue;
            auto Word = getTensixRecordedWord(*Member, MF);
            if (!Word)
              return Word.takeError();
            bool IsRecordPayload =
                Member->getOpcode() == RISCV::PseudoTTSFPURecordWord ||
                Member->getOpcode() == RISCV::PseudoTTSFPUDstRecordWord;
            if (!ExecWhileLoad && !IsRecordPayload)
              return createStringError(
                  "record-only explicit replay bundle member must be normalized");
            if (ExecWhileLoad && IsRecordPayload)
              return createStringError(
                  "execute-while-loading explicit replay bundle cannot contain "
                  "record-only payload");
            Body.push_back(Member);
            WordIDs.push_back(internWord(*Word));
            Words.push_back(std::move(*Word));
          }
          if (Words.size() !=
              static_cast<size_t>(Header.getOperand(2).getImm()))
            return createStringError(
                "explicit replay bundle length disagrees with recorded words");
          auto Effects = getTensixExplicitReplayEffects(Words, MF);
          if (!Effects)
            return Effects.takeError();
          unsigned RecIdx = Analysis.Records.size();
          BundleRecords.try_emplace(&MI, RecIdx);
          Analysis.Records.push_back({Window->Header, Window->End, 0, Start,
                                      ExecWhileLoad, std::move(Body),
                                      std::move(Words)});
          RecordWordIDs.push_back(std::move(WordIDs));
        }
        It = Window->End->getIterator();
        continue;
      }
      if (MI.isBundled())
        return createStringError(
            "bundled instructions have no verified Tensix SFPU issue order");
      unsigned Opcode = MI.getOpcode();
      if (Opcode == RISCV::TTREPLAY || Opcode == RISCV::PseudoTTREPLAYPort ||
          Opcode == RISCV::PseudoTTReplayRecordEnd ||
          Opcode == RISCV::PseudoTTSFPURecordWord ||
          Opcode == RISCV::PseudoTTSFPUDstRecordWord)
        return createStringError(
            "raw unbundled Tensix replay instruction is not admitted");
      if (Opcode == RISCV::PseudoTTExplicitSFPUReplay) {
        auto Mask = getTensixReplayMask(MI, 0);
        if (!Mask)
          return Mask.takeError();
        if (MI.getOperand(0).getImm() != 0)
          return createStringError(
              "explicit replay recording must be locked in a verified bundle");
        if (MI.getOperand(1).getImm() != 0)
          return createStringError(
              "explicit replay execution cannot set execute_while_loading");
      }
      if (Opcode == RISCV::PseudoTTMOPControlWrite ||
          Opcode == RISCV::PseudoTTMOPControlWriteImm) {
        bool Constant = Opcode == RISCV::PseudoTTMOPControlWriteImm;
        unsigned First = Constant ? 2 : 1;
        if (MI.getNumOperands() < MI.getDesc().getNumOperands() ||
            MI.getNumOperands() < First + 2 ||
            MI.getNumExplicitOperands() != First + 2 ||
            !MI.getOperand(First).isImm() ||
            MI.getOperand(First).getImm() < 0 ||
            MI.getOperand(First).getImm() > 1 ||
            (Constant ? !MI.getOperand(First + 1).isImm()
                      : !MI.getOperand(First + 1).isReg()))
          return createStringError(
              "Tensix MOP control write requires cell 0 or 1 "
              "and its captured scalar value");
        if (Error E = verifyTensixMachineEffects(MI))
          return E;
        if (Error E = verifyTensixMachineOperands(
                MI, MF.getRegInfo(),
                *MF.getSubtarget<RISCVSubtarget>().getRegisterInfo()))
          return E;
      }
      if (Opcode == RISCV::PseudoTTReplayTemplateMop) {
        if (MI.getNumOperands() < MI.getDesc().getNumOperands() ||
            MI.getNumOperands() < 4 || MI.getNumExplicitOperands() != 4 ||
            !MI.getOperand(2).isImm() || !MI.getOperand(3).isImm())
          return createStringError(
              "Tensix MOP symbolic binding requires immediate controls");
        int64_t RawSlot = MI.getOperand(3).getImm();
        if (RawSlot < 2 || RawSlot > 8)
          return createStringError(
              "Tensix MOP instruction slot must be in [2, 8]");
        if (!TemplateIDs ||
            !TemplateIDs->contains(
                static_cast<unsigned>(MI.getOperand(2).getImm())))
          return createStringError(
              "Tensix MOP symbolic binding has no native words");
      }
      const auto *MOP = RISCV::getTensixMachineInfoByMop(Opcode);
      bool Clear = Opcode == RISCV::PseudoTTMOPClear;
      if (MOP || Clear) {
        if (MI.getNumOperands() < MI.getDesc().getNumOperands() ||
            MI.getNumOperands() < 3 || MI.getNumExplicitOperands() < 3 ||
            !MI.getOperand(2).isImm())
          return createStringError(
              "Tensix MOP slot configuration requires an immediate slot");
        int64_t RawSlot = MI.getOperand(2).getImm();
        if (RawSlot < 2 || RawSlot > 8)
          return createStringError(
              "Tensix MOP instruction slot must be in [2, 8]");
        if (MOP && MOP->Opcode == RISCV::TTREPLAY) {
          auto Mask = getTensixReplayMask(MI, 3);
          if (!Mask)
            return Mask.takeError();
          if (MI.getOperand(3).getImm() != 0 || MI.getOperand(4).getImm() != 0)
            return createStringError(
                "Tensix MOP replay slot must execute, not record");
        } else {
          unsigned TargetOpc = Clear ? unsigned(RISCV::TTNOP) : MOP->Opcode;
          if (!isOrdinaryRecordedOpcode(TargetOpc))
            return createStringError(
                "Tensix MOP slot has unsupported nested control");
          if (!Clear)
            for (unsigned I = 3; I != MI.getNumExplicitOperands(); ++I)
              if (!MI.getOperand(I).isImm())
                return createStringError(
                    "Tensix MOP slot fields must be immediate");
        }
      }
      if (RISCV::getTensixMachineInfoByPort(Opcode)) {
        unsigned Port = RISCV::getTensixPortOperandIndex(MI.getDesc());
        if (MI.getNumOperands() < MI.getDesc().getNumOperands() ||
            MI.getNumExplicitOperands() != MI.getDesc().getNumOperands() ||
            Port >= MI.getNumOperands() || !MI.getOperand(Port).isImm())
          return createStringError(
              "Tensix instruction-port issue requires a complete operand shape");
      }
      if (auto Issued = getTensixReplayIssue(MI);
          Issued && Issued->Opcode == RISCV::TTMOP) {
        if (Issued->Stream != 0)
          return createStringError(
              "remote Tensix MOP requires a verified template preservation ABI");
        const bool Wormhole =
            MF.getSubtarget<RISCVSubtarget>().hasVendorXTTTensixWH();
        if (Wormhole &&
            (Opcode != RISCV::TTMOP ||
             MI.getNumOperands() < MI.getDesc().getNumOperands() ||
             MI.getNumExplicitOperands() != 3 || !MI.getOperand(0).isImm() ||
             !MI.getOperand(1).isImm() || !MI.getOperand(2).isImm() ||
             MI.getOperand(2).getImm() != 1))
          return createStringError("Wormhole MOP requires local template 1");
        if (Wormhole &&
            (MI.getOperand(0).getImm() || MI.getOperand(1).getImm()))
          return createStringError(
              "Wormhole MOP template1 requires zero overrides");
        if (Error E = verifyTensixMachineEffects(MI))
          return E;
        if (RISCV::getTensixMachineInfoByPort(Opcode))
          if (Error E = verifyTensixMachineOperands(
                  MI, MF.getRegInfo(),
                  *MF.getSubtarget<RISCVSubtarget>().getRegisterInfo()))
            return E;
      }
    }
  }

  CallPreservation Calls;
  auto transferBlock = [&](const MachineBasicBlock &BB,
                           FinalizedBankState &S, bool Check) -> Error {
    for (auto It = BB.instr_begin(), End = BB.instr_end(); It != End; ++It) {
      const MachineInstr &MI = *It;
      if (MI.isBundle()) {
        if (auto KCFICall = matchKCFICallBundle(It, End)) {
          if (!Calls.preserves(**KCFICall))
            S = FinalizedBankState();
          It = *KCFICall;
          continue;
        }
        if (auto Found = BundleRecords.find(&MI); Found != BundleRecords.end()) {
          const auto &Rec = Analysis.Records[Found->second];
          const auto &WordIDs = RecordWordIDs[Found->second];
          uint32_t Mask =
              uint32_t(((uint64_t(1) << WordIDs.size()) - 1) << Rec.Start);
          S.RecordedMask |= Mask;
          for (size_t I = 0; I != WordIDs.size(); ++I)
            S.Slots[Rec.Start + I] = WordIDs[I];
          auto Window = getTensixIssueBundle(MI);
          assert(Window && "bundle already verified");
          It = Window->End->getIterator();
          continue;
        }
        if (!EnforceAllBundles && !isTensixNativeBundle(MI)) {
          auto Next = std::next(It);
          while (Next != End && Next->isBundledWithPred()) {
            if ((Next->isCall() || Next->isInlineAsm()) &&
                !Calls.preserves(*Next))
              S = FinalizedBankState();
            It = Next;
            ++Next;
          }
          continue;
        }
        auto Window = getTensixIssueBundle(MI);
        assert(Window && "bundle already verified");
        It = Window->End->getIterator();
        continue;
      }
      if (MI.isCall() || MI.isInlineAsm()) {
        if (!Calls.preserves(MI))
          S = FinalizedBankState();
        continue;
      }
      if (MI.getOpcode() == RISCV::PseudoTTExplicitSFPUReplay) {
        auto Mask = getTensixReplayMask(MI, 0);
        if (!Mask)
          return Mask.takeError();
        if (MI.getOperand(1).getImm() != 0)
          return createStringError(
              "explicit replay execution cannot set execute_while_loading");
        if (Check) {
          unsigned Len = static_cast<unsigned>(MI.getOperand(2).getImm());
          unsigned Start = static_cast<unsigned>(MI.getOperand(3).getImm());
          if ((S.RecordedMask & *Mask) != *Mask)
            return createStringError(
                "Tensix replay range is not recorded on every incoming path");
          SmallVector<TensixRecordedWord, 32> Words;
          Words.reserve(Len);
          for (unsigned I = 0; I != Len; ++I) {
            int ID = S.Slots[Start + I];
            if (ID < 0)
              return createStringError(
                  "Tensix replay execution lacks unique recorded words");
            Words.push_back(InternedWords[ID]);
          }
          auto Effects = getTensixExplicitReplayEffects(Words, MF);
          if (!Effects)
            return Effects.takeError();
          if (RequireNormalized &&
              !hasTensixReplayEffects(MI, Effects->Uses, Effects->Defs, true))
            return createStringError(
                "explicit replay execution effects differ from recorded words");
          Analysis.ExecutionWords.try_emplace(&MI, std::move(Words));
          Analysis.ExecutionEffects.try_emplace(&MI, std::move(*Effects));
        }
        continue;
      }
      if (MI.getOpcode() == RISCV::PseudoTTMOPControlWrite ||
          MI.getOpcode() == RISCV::PseudoTTMOPControlWriteImm) {
        bool Constant = MI.getOpcode() == RISCV::PseudoTTMOPControlWriteImm;
        unsigned First = Constant ? 2 : 1;
        if (MI.getNumOperands() < MI.getDesc().getNumOperands() ||
            MI.getNumOperands() < First + 2 ||
            MI.getNumExplicitOperands() != First + 2 ||
            !MI.getOperand(First).isImm() ||
            MI.getOperand(First).getImm() < 0 ||
            MI.getOperand(First).getImm() > 1 ||
            (Constant ? !MI.getOperand(First + 1).isImm()
                      : !MI.getOperand(First + 1).isReg()))
          return createStringError("Tensix MOP control write requires cell 0 or 1 "
                                   "and its captured scalar value");
        if (Error E = verifyTensixMachineEffects(MI))
          return E;
        if (Error E = verifyTensixMachineOperands(
                MI, MF.getRegInfo(),
                *MF.getSubtarget<RISCVSubtarget>().getRegisterInfo()))
          return E;
        S.MOP.MOPControlKnown |=
            1u << static_cast<unsigned>(MI.getOperand(First).getImm());
        continue;
      }
      if (MI.getOpcode() == RISCV::PseudoTTReplayTemplateMop) {
        if (MI.getNumOperands() < 4 || MI.getNumExplicitOperands() != 4 ||
            !MI.getOperand(2).isImm() || !MI.getOperand(3).isImm())
          return createStringError(
              "Tensix MOP symbolic binding requires immediate controls");
        int64_t RawSlot = MI.getOperand(3).getImm();
        if (RawSlot < 2 || RawSlot > 8)
          return createStringError(
              "Tensix MOP instruction slot must be in [2, 8]");
        if (!TemplateIDs ||
            !TemplateIDs->contains(
                static_cast<unsigned>(MI.getOperand(2).getImm())))
          return createStringError(
              "Tensix MOP symbolic binding has no native words");
        unsigned Slot = static_cast<unsigned>(RawSlot);
        S.MOP.MOPKnown |= 1u << (Slot - 2);
        S.MOP.MOPRequires[Slot - 2] = 0;
        continue;
      }
      const auto *MOP = RISCV::getTensixMachineInfoByMop(MI.getOpcode());
      bool Clear = MI.getOpcode() == RISCV::PseudoTTMOPClear;
      if (MOP || Clear) {
        if (MI.getNumOperands() < MI.getDesc().getNumOperands() ||
            MI.getNumOperands() < 3 || MI.getNumExplicitOperands() < 3 ||
            !MI.getOperand(2).isImm())
          return createStringError(
              "Tensix MOP slot configuration requires an immediate slot");
        int64_t RawSlot = MI.getOperand(2).getImm();
        if (RawSlot < 2 || RawSlot > 8)
          return createStringError(
              "Tensix MOP instruction slot must be in [2, 8]");
        unsigned Slot = static_cast<unsigned>(RawSlot);
        uint32_t Required = 0;
        if (MOP && MOP->Opcode == RISCV::TTREPLAY) {
          auto Mask = getTensixReplayMask(MI, 3);
          if (!Mask)
            return Mask.takeError();
          if (MI.getOperand(3).getImm() != 0 || MI.getOperand(4).getImm() != 0)
            return createStringError(
                "Tensix MOP replay slot must execute, not record");
          Required = *Mask;
        } else {
          unsigned Opcode = Clear ? unsigned(RISCV::TTNOP) : MOP->Opcode;
          if (!isOrdinaryRecordedOpcode(Opcode))
            return createStringError(
                "Tensix MOP slot has unsupported nested control");
          if (!Clear)
            for (unsigned I = 3; I != MI.getNumExplicitOperands(); ++I)
              if (!MI.getOperand(I).isImm())
                return createStringError(
                    "Tensix MOP slot fields must be immediate");
        }
        S.MOP.MOPKnown |= 1u << (Slot - 2);
        S.MOP.MOPRequires[Slot - 2] = Required;
        continue;
      }
      auto Issued = getTensixReplayIssue(MI);
      if (Issued && Issued->Opcode == RISCV::TTMOP && Check) {
        if (Issued->Stream != 0)
          return createStringError(
              "remote Tensix MOP requires a verified template preservation ABI");
        if (S.MOP.MOPKnown != 0x7f)
          return createStringError("Tensix MOP execution requires all seven "
                                   "instruction slots to be configured");
        const bool Wormhole =
            MI.getMF()->getSubtarget<RISCVSubtarget>().hasVendorXTTTensixWH();
        if (Wormhole &&
            (MI.getOpcode() != RISCV::TTMOP ||
             MI.getNumExplicitOperands() != 3 || !MI.getOperand(0).isImm() ||
             !MI.getOperand(1).isImm() || !MI.getOperand(2).isImm() ||
             MI.getOperand(2).getImm() != 1))
          return createStringError("Wormhole MOP requires local template 1");
        if (Wormhole &&
            (MI.getOperand(0).getImm() || MI.getOperand(1).getImm()))
          return createStringError(
              "Wormhole MOP template1 requires zero overrides");
        if (Wormhole && S.MOP.MOPControlKnown != 0x3)
          return createStringError(
              "Wormhole MOP execution requires control-cell 0 and 1 writes on "
              "every incoming path");
        if (Error E = verifyTensixMachineEffects(MI))
          return E;
        for (uint32_t Required : S.MOP.MOPRequires) {
          if (Required && (S.RecordedMask & Required) != Required)
            return createStringError("Tensix MOP replay reference is not "
                                     "recorded on every incoming path");
          for (unsigned Bit = 0; Bit != TensixReplaySlotCount; ++Bit) {
            if (!(Required & (1u << Bit)))
              continue;
            int ID = S.Slots[Bit];
            if (ID < 0 || !isOrdinaryRecordedOpcode(InternedWords[ID].Opcode))
              return createStringError(
                  "Tensix MOP replay reference requires unique ordinary words");
          }
        }
      }
    }
    return Error::success();
  };

  DenseMap<const MachineBasicBlock *, FinalizedBankState> Entries, Exits;
  for (const MachineBasicBlock &BB : MF)
    if (Reachable.contains(&BB))
      Exits[&BB] = FinalizedBankState::top();
  bool Changed;
  do {
    Changed = false;
    for (const MachineBasicBlock &BB : MF) {
      if (!Reachable.contains(&BB))
        continue;
      FinalizedBankState Incoming = &BB == &MF.front()
                                        ? FinalizedBankState()
                                        : FinalizedBankState::top();
      for (const MachineBasicBlock *Pred : BB.predecessors())
        if (Reachable.contains(Pred))
          Incoming.meet(Exits.lookup(Pred));
      Entries[&BB] = Incoming;
      if (Error E = transferBlock(BB, Incoming, false))
        return std::move(E);
      if (Incoming != Exits.lookup(&BB)) {
        Exits[&BB] = Incoming;
        Changed = true;
      }
    }
  } while (Changed);
  for (const MachineBasicBlock &BB : MF) {
    if (!Reachable.contains(&BB))
      continue;
    FinalizedBankState Incoming = Entries.lookup(&BB);
    if (Error E = transferBlock(BB, Incoming, true))
      return std::move(E);
  }
  return Analysis;
}

SmallVector<BitVector, 4>
computeInterference(const MachineFunction &MF,
                    const TemplateInventory &Inventory) {
  unsigned Count = Inventory.Templates.size();
  struct LiveState {
    BitVector Templates;
    uint8_t Slots = 0;
    bool operator==(const LiveState &Other) const {
      return Templates == Other.Templates && Slots == Other.Slots;
    }
  };
  DenseMap<const MachineBasicBlock *, LiveState> LiveIn, LiveOut;
  DenseMap<const MachineInstr *, const TemplateInventory::MOPBinding *> Bindings;
  for (const auto &Binding : Inventory.MOPBindings)
    Bindings.try_emplace(Binding.Instruction, &Binding);
  for (const MachineBasicBlock &MBB : MF) {
    LiveIn.try_emplace(&MBB, LiveState{BitVector(Count)});
    LiveOut.try_emplace(&MBB, LiveState{BitVector(Count)});
  }
  auto consume = [&](const MachineInstr &MI, LiveState &Live) {
    if (isMOPExecution(MI))
      Live.Slots = 0x7f;
    if (auto It = Inventory.Executions.find(&MI);
        It != Inventory.Executions.end())
      Live.Templates.set(It->second);
    if (auto It = Bindings.find(&MI); It != Bindings.end()) {
      Live.Templates.set(It->second->Template);
      Live.Slots &= ~(1u << (It->second->Slot - 2));
    } else if (RISCV::getTensixMachineInfoByMop(MI.getOpcode()) ||
               MI.getOpcode() == RISCV::PseudoTTMOPClear) {
      if (MI.getNumOperands() > 2 && MI.getOperand(2).isImm()) {
        int64_t RawSlot = MI.getOperand(2).getImm();
        if (RawSlot >= 2 && RawSlot <= 8)
          Live.Slots &= ~(1u << (unsigned(RawSlot) - 2));
      }
    }
  };
  auto killRecord = [&](const MachineInstr &MI, LiveState &Live) {
    if (auto It = Inventory.Begins.find(&MI); It != Inventory.Begins.end())
      Live.Templates.reset(It->second);
  };
  auto transfer = [&](const MachineBasicBlock &MBB, LiveState Live) {
    for (const MachineInstr &MI : reverse(MBB)) {
      consume(MI, Live);
      killRecord(MI, Live);
    }
    return Live;
  };
  bool Changed;
  do {
    Changed = false;
    for (const MachineBasicBlock &MBB : reverse(MF)) {
      LiveState Out{BitVector(Count)};
      for (const MachineBasicBlock *Successor : MBB.successors()) {
        const LiveState &Incoming = LiveIn.find(Successor)->second;
        Out.Templates |= Incoming.Templates;
        Out.Slots |= Incoming.Slots;
      }
      LiveState In = transfer(MBB, Out);
      if (!(LiveIn.find(&MBB)->second == In) ||
          !(LiveOut.find(&MBB)->second == Out)) {
        LiveIn[&MBB] = std::move(In);
        LiveOut[&MBB] = std::move(Out);
        Changed = true;
      }
    }
  } while (Changed);

  SmallVector<BitVector, 4> Conflicts(Count, BitVector(Count));
  for (const MachineBasicBlock &MBB : MF) {
    LiveState Live = LiveOut.find(&MBB)->second;
    for (const MachineInstr &MI : reverse(MBB)) {
      consume(MI, Live);
      auto Begin = Inventory.Begins.find(&MI);
      BitVector Occupants = Live.Templates;
      if (auto It = Inventory.MOPStates.find(&MI);
          It != Inventory.MOPStates.end())
        for (unsigned Slot = 0; Slot != 7; ++Slot)
          if (Live.Slots & (1u << Slot))
            Occupants |= It->second[Slot];
      if (Begin == Inventory.Begins.end()) {
        killRecord(MI, Live);
        continue;
      }
      unsigned Index = Begin->second;
      for (int Other = Occupants.find_first(); Other >= 0;
           Other = Occupants.find_next(Other))
        if (unsigned(Other) != Index) {
          Conflicts[Index].set(Other);
          Conflicts[Other].set(Index);
        }
      killRecord(MI, Live);
    }
  }
  return Conflicts;
}

Error placeTemplates(const MachineFunction &MF,
                     const TemplateInventory &Inventory,
                     SmallVectorImpl<FinalTemplate> &Final) {
  auto Conflicts = computeInterference(MF, Inventory);
  auto Fits = [&](unsigned Index, unsigned Start) {
    unsigned Length = Final[Index].Words.size();
    if (Start >= TensixReplaySlotCount || Length > TensixReplaySlotCount - Start)
      return false;
    for (int Other = Conflicts[Index].find_first(); Other >= 0;
         Other = Conflicts[Index].find_next(Other)) {
      const FinalTemplate &Placed = Final[Other];
      if (Placed.Start && Start < *Placed.Start + Placed.Words.size() &&
          *Placed.Start < Start + Length)
        return false;
    }
    return true;
  };
  for (auto [Index, T] : enumerate(Inventory.Templates)) {
    if (T.Placement != TensixReplayTemplatePlacement::Fixed)
      continue;
    if (!Fits(Index, T.FixedStart))
      return createStringError(
          "structured replay fixed placement conflicts or exceeds capacity");
    Final[Index].Start = T.FixedStart;
  }
  SmallVector<unsigned, 4> Automatic;
  for (unsigned Index = 0; Index < Final.size(); ++Index)
    if (!Final[Index].Start)
      Automatic.push_back(Index);
  llvm::stable_sort(Automatic, [&](unsigned Left, unsigned Right) {
    return Final[Left].Words.size() > Final[Right].Words.size();
  });
  for (unsigned Index : Automatic) {
    for (unsigned Start = 0; Start < TensixReplaySlotCount; ++Start)
      if (Fits(Index, Start)) {
        Final[Index].Start = Start;
        break;
      }
    if (!Final[Index].Start)
      return createStringError(
          "structured replay automatic placement exceeds available capacity");
  }
  return Error::success();
}

MachineInstr *replaceTemplateControl(MachineInstr &Original, unsigned Load,
                                     unsigned Execute,
                                     const FinalTemplate &Final,
                                     const RISCVInstrInfo &TII) {
  auto Builder = BuildMI(*Original.getParent(), Original, Original.getDebugLoc(),
                         TII.get(RISCV::PseudoTTExplicitSFPUReplay));
  Builder.addImm(Load)
      .addImm(Execute)
      .addImm(Final.Words.size())
      .addImm(*Final.Start)
      .cloneMemRefs(Original)
      .setMIFlags(Original.getFlags());
  if (!Load)
    addExecutionEffects(Builder, Final.Effects);
  MachineInstr *Created = Builder.getInstr();
  Original.eraseFromParent();
  return Created;
}

void commitTemplates(MachineFunction &MF, TemplateInventory &Inventory,
                     ArrayRef<FinalTemplate> Final) {
  const auto &TII = *MF.getSubtarget<RISCVSubtarget>().getInstrInfo();
  const TensixRecordedWord Nop{RISCV::TTSFPNOP, {}};
  for (auto [T, Plan] : zip(Inventory.Templates, Final)) {
    bool RecordOnly = T.Mode == TensixReplayTemplateMode::RecordOnly;
    for (auto [Original, Word, Gaps] : zip(T.Body, T.Words, Plan.Gaps)) {
      for (unsigned Gap = 0; Gap < Gaps; ++Gap) {
        if (RecordOnly)
          insertTensixRecordedPayload(*Original, Nop, TII, std::nullopt);
        else
          BuildMI(*Original->getParent(), *Original, Original->getDebugLoc(),
                  TII.get(RISCV::TTSFPNOP));
      }
      if (RecordOnly) {
        insertTensixRecordedPayload(*Original, Word, TII, std::nullopt)
            .setMIFlags(Original->getFlags());
        Original->eraseFromParent();
      }
    }
    MachineInstr *Header =
        replaceTemplateControl(*T.Begin, 1, !RecordOnly, Plan, TII);
    MachineInstr *End =
        BuildMI(*T.End->getParent(), *T.End, T.End->getDebugLoc(),
                TII.get(RISCV::PseudoTTReplayRecordEnd))
            .setMIFlags(T.End->getFlags())
            .getInstr();
    T.End->eraseFromParent();
    finalizeBundle(*Header->getParent(), Header->getIterator(),
                   std::next(End->getIterator()));
    for (MachineInstr *Execution : T.Executions)
      replaceTemplateControl(*Execution, 0, 0, Plan, TII);
  }
  for (const auto &Binding : Inventory.MOPBindings) {
    MachineInstr &Original = *Binding.Instruction;
    const FinalTemplate &Plan = Final[Binding.Template];
    auto Builder = BuildMI(*Original.getParent(), Original,
                           Original.getDebugLoc(),
                           TII.get(RISCV::PseudoTTREPLAYMop));
    Builder.add(Original.getOperand(0)).add(Original.getOperand(1));
    Builder.addImm(Binding.Slot)
        .addImm(0)
        .addImm(0)
        .addImm(Plan.Words.size())
        .addImm(*Plan.Start)
        .cloneMemRefs(Original)
        .setMIFlags(Original.getFlags());
    Original.eraseFromParent();
  }
}

bool failTemplatePass(MachineFunction &MF, Error E) {
  MF.getInfo<RISCVMachineFunctionInfo>()->setTensixCodegenFailed();
  MF.getFunction().getContext().diagnose(
      DiagnosticInfoUnsupported(MF.getFunction(), toString(std::move(E))));
  return false;
}

class RISCVTensixExplicitReplayTemplatePrepare final
    : public MachineFunctionPass {
public:
  static char ID;
  RISCVTensixExplicitReplayTemplatePrepare() : MachineFunctionPass(ID) {
    initializeRISCVTensixExplicitReplayTemplatePreparePass(
        *PassRegistry::getPassRegistry());
  }
  MachineFunctionProperties getRequiredProperties() const override {
    return MachineFunctionProperties().setIsSSA();
  }
  void getAnalysisUsage(AnalysisUsage &AU) const override {
    AU.setPreservesCFG();
    MachineFunctionPass::getAnalysisUsage(AU);
  }
  bool runOnMachineFunction(MachineFunction &MF) override {
    if (MF.getInfo<RISCVMachineFunctionInfo>()->hasTensixCodegenFailed() ||
        !hasTemplates(MF))
      return false;
    auto Inventory = collectTemplates(MF, /*RequirePrepared=*/false);
    if (!Inventory)
      return failTemplatePass(MF, Inventory.takeError());
    return prepareTemplates(MF, *Inventory);
  }
};

class RISCVTensixExplicitReplayTemplateFinalize final
    : public MachineFunctionPass {
public:
  static char ID;
  RISCVTensixExplicitReplayTemplateFinalize() : MachineFunctionPass(ID) {
    initializeRISCVTensixExplicitReplayTemplateFinalizePass(
        *PassRegistry::getPassRegistry());
  }
  void getAnalysisUsage(AnalysisUsage &AU) const override {
    AU.setPreservesCFG();
    MachineFunctionPass::getAnalysisUsage(AU);
  }
  bool runOnMachineFunction(MachineFunction &MF) override {
    if (MF.getInfo<RISCVMachineFunctionInfo>()->hasTensixCodegenFailed() ||
        !hasTemplates(MF))
      return false;
    auto Inventory = collectTemplates(MF, /*RequirePrepared=*/true);
    if (!Inventory)
      return failTemplatePass(MF, Inventory.takeError());
    SmallVector<FinalTemplate, 4> Final;
    for (const ReplayTemplate &T : Inventory->Templates) {
      auto Plan = finalizeBody(T, MF);
      if (!Plan)
        return failTemplatePass(MF, Plan.takeError());
      Final.push_back(std::move(*Plan));
    }
    if (Error E = placeTemplates(MF, *Inventory, Final))
      return failTemplatePass(MF, std::move(E));
    commitTemplates(MF, *Inventory, Final);
    return true;
  }
};

// KCFI's post-RA bundles need the historical unpacking behavior. A native
// capture is an independent issue-order contract: preserve it per bundle,
// even when the same function also contains a KCFI check/call bundle.
class RISCVTensixExplicitReplayBundleUnpack final : public MachineFunctionPass {
public:
  static char ID;
  RISCVTensixExplicitReplayBundleUnpack() : MachineFunctionPass(ID) {
    initializeRISCVTensixExplicitReplayBundleUnpackPass(
        *PassRegistry::getPassRegistry());
  }
  void getAnalysisUsage(AnalysisUsage &AU) const override {
    AU.setPreservesCFG();
    MachineFunctionPass::getAnalysisUsage(AU);
  }
  bool runOnMachineFunction(MachineFunction &MF) override {
    auto *Info = MF.getInfo<RISCVMachineFunctionInfo>();
    if (Info->hasTensixCodegenFailed())
      return false;
    const bool HasKCFI = MF.getFunction().getParent()->getModuleFlag("kcfi");
    if (!HasKCFI && (Info->usesTensixSFPU() || Info->usesBoundTensixSFPU()))
      return false;
    bool Changed = false;
    auto Fail = [&](const Twine &Message) {
      Info->setTensixCodegenFailed();
      MF.getFunction().getContext().diagnose(
          DiagnosticInfoUnsupported(MF.getFunction(), Message));
      return Changed;
    };
    for (auto &BB : MF) {
      for (auto It = BB.instr_begin(); It != BB.instr_end();) {
        if (!It->isBundle()) {
          ++It;
          continue;
        }
        MachineInstr &Bundle = *It;
        auto First = std::next(It);
        bool Native = First != BB.instr_end() &&
                      (First->getOpcode() == RISCV::PseudoTTExplicitSFPUReplay ||
                       First->getOpcode() == RISCV::TTSFPLOADMACROFP32Even);
        if (Native) {
          auto Window = getTensixIssueBundle(Bundle);
          if (!Window)
            return Fail(toString(Window.takeError()));
          It =
              std::next(const_cast<MachineInstr *>(Window->End)->getIterator());
          continue;
        }
        if (Info->usesBoundTensixSFPU()) {
          if (First == BB.instr_end() ||
              First->getOpcode() != RISCV::KCFI_CHECK ||
              !First->isBundledWithPred() || !First->isBundledWithSucc())
            return Fail("bound Tensix SFPU bundle has no verified issue order");
          auto Call = std::next(First);
          if (Call == BB.instr_end() || !Call->isCall() ||
              !Call->isBundledWithPred() || Call->isBundledWithSucc())
            return Fail("bound Tensix SFPU bundle has no verified issue order");
        }
        ++It;
        while (It != BB.instr_end() && It->isBundledWithPred()) {
          It->unbundleFromPred();
          for (MachineOperand &MO : It->operands())
            if (MO.isReg() && MO.isInternalRead())
              MO.setIsInternalRead(false);
          ++It;
        }
        Bundle.eraseFromParent();
        Changed = true;
      }
    }
    return Changed;
  }
};
} // namespace

Expected<TensixExplicitReplayAnalysis>
llvm::analyzeTensixExplicitReplay(const MachineFunction &MF) {
  return analyzeExplicitReplayImpl(MF, /*RequireNormalized=*/false);
}

Error llvm::verifyTensixExplicitReplay(
    const MachineFunction &MF,
    TensixSFPUReplayExecutionEffects *ExecutionEffects) {
  if (ExecutionEffects)
    ExecutionEffects->clear();
  auto Analysis = analyzeExplicitReplayImpl(MF, /*RequireNormalized=*/true);
  if (!Analysis)
    return Analysis.takeError();
  if (ExecutionEffects)
    *ExecutionEffects = std::move(Analysis->ExecutionEffects);
  return Error::success();
}

Error llvm::verifyTensixExplicitReplayTemplates(MachineFunction &MF) {
  if (!hasTemplates(MF))
    return Error::success();
  auto Inventory = collectTemplates(MF, /*RequirePrepared=*/true);
  if (!Inventory)
    return Inventory.takeError();
  return Error::success();
}

char RISCVTensixExplicitReplayBundleUnpack::ID = 0;
INITIALIZE_PASS(RISCVTensixExplicitReplayBundleUnpack,
                "riscv-tensix-replay-bundle-unpack",
                "Unpack ordinary bundles while preserving native Tensix replay",
                false, false)
FunctionPass *llvm::createRISCVTensixExplicitReplayBundleUnpackPass() {
  return new RISCVTensixExplicitReplayBundleUnpack();
}

bool llvm::isTensixNativeBundle(const MachineInstr &Bundle) {
  const MachineBasicBlock *BB = Bundle.getParent();
  if (!BB || !Bundle.isBundle())
    return false;
  for (auto It = std::next(Bundle.getIterator());
       It != BB->instr_end() && It->isBundledWithPred(); ++It) {
    unsigned Opc = It->getOpcode();
    if (Opc == RISCV::PseudoTTExplicitSFPUReplay ||
        Opc == RISCV::PseudoTTReplayRecordEnd ||
        Opc == RISCV::PseudoTTSFPURecordWord ||
        Opc == RISCV::PseudoTTSFPUDstRecordWord ||
        isTemplateControl(Opc) ||
        Opc == RISCV::PseudoTTReplayTemplateWord ||
        Opc == RISCV::PseudoTTReplayTemplateDstWord ||
        isMOPOwner(*It) || getTensixReplayIssue(*It) ||
        isTensixMacroInstruction(Opc))
      return true;
  }
  return false;
}

bool llvm::hasTensixReplayOrMOPOperations(const MachineFunction &MF) {
  if (hasTemplates(MF))
    return true;
  for (const MachineBasicBlock &BB : MF) {
    for (const MachineInstr &MI : BB.instrs()) {
      unsigned Opc = MI.getOpcode();
      if (Opc == RISCV::PseudoTTExplicitSFPUReplay ||
          Opc == RISCV::PseudoTTReplayRecordEnd ||
          Opc == RISCV::PseudoTTSFPURecordWord ||
          Opc == RISCV::PseudoTTSFPUDstRecordWord ||
          Opc == RISCV::TTREPLAY || Opc == RISCV::PseudoTTREPLAYPort ||
          isMOPOwner(MI) || isTensixMacroInstruction(Opc) ||
          getTensixReplayIssue(MI))
        return true;
    }
  }
  return false;
}

char RISCVTensixExplicitReplayTemplatePrepare::ID = 0;
char &llvm::RISCVTensixExplicitReplayTemplatePrepareID =
    RISCVTensixExplicitReplayTemplatePrepare::ID;
INITIALIZE_PASS(RISCVTensixExplicitReplayTemplatePrepare,
                "riscv-tensix-replay-template-prepare",
                "Prepare structured Tensix replay effects", false, false)
FunctionPass *llvm::createRISCVTensixExplicitReplayTemplatePreparePass() {
  return new RISCVTensixExplicitReplayTemplatePrepare();
}

char RISCVTensixExplicitReplayTemplateFinalize::ID = 0;
INITIALIZE_PASS(RISCVTensixExplicitReplayTemplateFinalize,
                "riscv-tensix-replay-template-finalize",
                "Finalize structured Tensix replay words and placement", false,
                false)
FunctionPass *llvm::createRISCVTensixExplicitReplayTemplateFinalizePass() {
  return new RISCVTensixExplicitReplayTemplateFinalize();
}
