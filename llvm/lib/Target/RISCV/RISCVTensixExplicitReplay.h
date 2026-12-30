//===-- RISCVTensixExplicitReplay.h ----------------------*- C++ -*-===//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#ifndef LLVM_LIB_TARGET_RISCV_RISCVTENSIXEXPLICITREPLAY_H
#define LLVM_LIB_TARGET_RISCV_RISCVTENSIXEXPLICITREPLAY_H
#include "llvm/ADT/ArrayRef.h"
#include "llvm/ADT/DenseMap.h"
#include "llvm/ADT/SmallPtrSet.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/MC/MCRegister.h"
#include "llvm/Support/Error.h"
#include <array>
#include <cstdint>
#include <optional>
namespace llvm {
class FunctionPass;
class MachineBasicBlock;
class MachineFunction;
class MachineInstr;
class MachineInstrBuilder;
class RISCVInstrInfo;
class PassRegistry;
class RISCVSubtarget;

/// One complete native issue window with verified aggregate dependencies.
struct TensixIssueBundle {
  const MachineInstr *Bundle;
  const MachineInstr *Header;
  const MachineInstr *End;
  SmallVector<const MachineInstr *, 32> Members;
  bool IsMacro = false;
};
Expected<TensixIssueBundle> getTensixIssueBundle(const MachineInstr &Bundle);
bool isTensixNativeBundle(const MachineInstr &Bundle);
bool hasTensixReplayOrMOPOperations(const MachineFunction &MF);
bool isTensixIssueBundleMember(const MachineInstr &MI);
/// True only for an actual member of the currently verified live window.
bool isTensixReplayBundleMember(const MachineInstr &MI);
inline constexpr unsigned TensixReplaySlotCount = 32;
// Shared native latency transfer for verified, non-REPLAY/MOP body words.
// Neither templates nor their MC emitter maintain another opcode table.
struct TensixReplayHazardState {
  unsigned SFPU = 0;
  unsigned DstCycles = 0;
  bool operator==(const TensixReplayHazardState &Other) const {
    return SFPU == Other.SFPU && DstCycles == Other.DstCycles;
  }
};
// Reconstructed words are detached MIs. Their owner must supply the actual
// subtarget; neither a parent MBB nor an implicit BH model is available here.
bool needsTensixReplayHazardGap(const MachineInstr &MI,
                                const RISCVSubtarget &ST,
                                TensixReplayHazardState State);
TensixReplayHazardState
advanceTensixReplayHazard(const MachineInstr &MI, const RISCVSubtarget &ST,
                          TensixReplayHazardState State);
struct TensixSFPUReplayEffects {
  SmallVector<MCRegister, 16> Uses;
  SmallVector<MCRegister, 8> Defs;
  // Exact exit dependency/cooldown from the shared native hazard transfer.
  // A trailing NOP clears the state; an explicit grouped rotate retains it.
  unsigned PendingSFPU = 0;
};
// Shared physical predicates and transfer used by the transitional receiver.
// Candidate selection and automatic profitability remain in the legacy owner.
bool isDirectSFPUArithmetic(unsigned Opcode);
bool isDirectSFPURecordedCandidate(const MachineInstr &MI);
bool isOrdinaryRecordedOpcode(unsigned Opcode);
bool isOrdinaryRecordedCandidate(const MachineInstr &MI);
void composeSFPUReplayWord(const MachineInstr &MI, const RISCVSubtarget &ST,
                           TensixSFPUReplayEffects &Effects);

/// Compiler-private native word identity. Registers are physical MC register
/// numbers, not value snapshots, and never become record-only numerical defs.
struct TensixRecordedOperand {
  enum class Kind { Register, Immediate, CapturedScalar };
  Kind OperandKind;
  int64_t Value;
  bool operator==(const TensixRecordedOperand &Other) const {
    return OperandKind == Other.OperandKind && Value == Other.Value;
  }
};
struct TensixRecordedWord {
  unsigned Opcode;
  SmallVector<TensixRecordedOperand, 8> Operands;
  // Query-local identity of the actual instruction which captures a dynamic
  // field. Never dereferenced or retained across machine IR mutation. Equal
  // physical GPR numbers at different recording sites do not mean equal bits.
  const MachineInstr *Capture = nullptr;
  // Symbolic encoding/effect-shape equality, not runtime word-bit equality.
  // One capture site can run repeatedly with different scalar values. Its
  // numerical register/hazard shape stays fixed; clients must not constant-fold
  // captured bits, reuse a former dynamic generation, or reissue its GPR here.
  bool operator==(const TensixRecordedWord &Other) const {
    return Opcode == Other.Opcode && Operands == Other.Operands &&
           Capture == Other.Capture;
  }
};
/// Record-only payloads keep scalar capture/scratch/MMIO, not numerical
/// effects.
MachineInstrBuilder insertTensixRecordedPayload(
    MachineInstr &Before, const TensixRecordedWord &Word,
    const RISCVInstrInfo &TII, std::optional<unsigned> Identity);

Expected<TensixRecordedWord> getTensixRecordedWord(const MachineInstr &MI,
                                                   const MachineFunction &MF);
Error verifyTensixRecordedWord(const TensixRecordedWord &Word,
                               const MachineFunction &MF);
/// Return a verified, uninserted native instruction; the caller must release
/// it with MF.deleteMachineInstr. No encoding or latency table is duplicated.
Expected<MachineInstr *>
createTensixRecordedInstruction(const TensixRecordedWord &Word,
                                MachineFunction &MF);
Expected<TensixSFPUReplayEffects>
getTensixExplicitReplayEffects(ArrayRef<TensixRecordedWord> Words,
                               const MachineFunction &MF);

bool hasTensixReplayEffects(const MachineInstr &MI, ArrayRef<MCRegister> Uses,
                           ArrayRef<MCRegister> Defs,
                           bool AllowMemory = false);

struct TensixReplayIssue {
  unsigned Opcode;
  unsigned Stream;
  unsigned First;
};
std::optional<TensixReplayIssue> getTensixReplayIssue(const MachineInstr &MI);
Expected<uint32_t> getTensixReplayMask(const MachineInstr &MI, unsigned First);

struct TensixExplicitReplayRecord {
  const MachineInstr *Header;
  const MachineInstr *End;
  unsigned Stream;
  unsigned Start;
  bool ExecuteWhileLoading;
  SmallVector<const MachineInstr *, 32> Body;
  SmallVector<TensixRecordedWord, 32> Words;
};
using TensixSFPUReplayExecutionEffects =
    DenseMap<const MachineInstr *, TensixSFPUReplayEffects>;

enum class TensixReplayTemplateMode : uint8_t {
  RecordOnly = 0,
  RecordAndExecute = 1,
};

enum class TensixReplayTemplatePlacement : uint8_t {
  Automatic = 0,
  Fixed = 1,
};

/// Query-local finalized replay summary. Invalidated by any MF mutation.
struct TensixExplicitReplayAnalysis {
  SmallVector<TensixExplicitReplayRecord, 4> Records;
  DenseMap<const MachineInstr *, SmallVector<TensixRecordedWord, 32>>
      ExecutionWords;
  TensixSFPUReplayExecutionEffects ExecutionEffects;
};

Expected<TensixExplicitReplayAnalysis>
analyzeTensixExplicitReplay(const MachineFunction &MF);
Error verifyTensixExplicitReplay(
    const MachineFunction &MF,
    TensixSFPUReplayExecutionEffects *ExecutionEffects = nullptr);
Error verifyTensixExplicitReplayTemplates(MachineFunction &MF);

extern char &RISCVTensixExplicitReplayTemplatePrepareID;
FunctionPass *createRISCVTensixExplicitReplayTemplatePreparePass();
void initializeRISCVTensixExplicitReplayTemplatePreparePass(PassRegistry &);
FunctionPass *createRISCVTensixExplicitReplayTemplateFinalizePass();
void initializeRISCVTensixExplicitReplayTemplateFinalizePass(PassRegistry &);
FunctionPass *createRISCVTensixExplicitReplayBundleUnpackPass();
void initializeRISCVTensixExplicitReplayBundleUnpackPass(PassRegistry &);
} // namespace llvm
#endif
