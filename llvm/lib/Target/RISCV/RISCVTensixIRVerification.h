//===-- RISCVTensixIRVerification.h -----------------------*- C++ -*-===//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#ifndef LLVM_LIB_TARGET_RISCV_RISCVTENSIXIRVERIFICATION_H
#define LLVM_LIB_TARGET_RISCV_RISCVTENSIXIRVERIFICATION_H

#include "llvm/ADT/StringRef.h"
#include "llvm/IR/Intrinsics.h"
#include "llvm/Support/Error.h"
#include "llvm/Target/RISCV/RISCVTensix.h"
#include <cstdint>

namespace llvm {
class Function;
class ScalarEvolution;
class AssumptionCache;
class DominatorTree;
bool isTensixSFPUIntrinsic(Intrinsic::ID ID);

enum class TensixReplayTemplateKind : uint8_t {
  Begin,
  End,
  Execute,
  Mop,
};

/// Classify architecture-qualified structured replay template controls.
std::optional<TensixReplayTemplateKind>
getTensixReplayTemplateKind(Intrinsic::ID ID);
std::optional<RISCV::TensixSFPUArchitecture>
getTensixIntrinsicArchitecture(Intrinsic::ID ID);

/// Return true for the pre-bound LLVM ABI names retired by the physical
/// ingress cutover.  This name-based check remains available while old
/// textual IR can still declare these symbols as ordinary calls; it does not
/// classify RVV values or the explicit `llvm.tt.{wh,bh}.sfpu.*` ABI.
bool isRetiredTensixSFPUIntrinsicName(StringRef Name);

struct TensixSFPUFunctionFacts {
  bool UsesSFPU = false;
  uint8_t ExplicitFixedLRegs = 0;
};

// Run on each Tensix function before either selector, including at -O0.
// Selection/ABI integration consumes these facts; no string metadata is
// trusted.
Expected<TensixSFPUFunctionFacts>
verifyTensixSFPUFunction(Function &F, ScalarEvolution &SE,
                          AssumptionCache &AC, DominatorTree &DT,
                          RISCV::TensixSFPUArchitecture Architecture);
} // namespace llvm
#endif
