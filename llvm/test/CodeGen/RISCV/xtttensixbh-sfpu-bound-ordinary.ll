; RUN: split-file %s %t
; RUN: llc -mtriple=riscv32 -mattr=+xtttensixbh -O0 -verify-machineinstrs -stop-after=finalize-isel %t/valid.ll -o - | FileCheck %s --check-prefix=ISEL
; RUN: llc -mtriple=riscv32 -mattr=+xtttensixbh -O2 -verify-machineinstrs -stop-after=finalize-isel %t/valid.ll -o - | FileCheck %s --check-prefix=ISEL
; RUN: llc -mtriple=riscv32 -mattr=+xtttensixbh -O0 -verify-machineinstrs %t/valid.ll -o - | FileCheck %s --check-prefix=NATIVE
; RUN: llc -mtriple=riscv32 -mattr=+xtttensixbh -O2 -verify-machineinstrs %t/valid.ll -o - | FileCheck %s --check-prefix=NATIVE
; RUN: not llc -mtriple=riscv32 -mattr=+xtttensixbh -O0 %t/unsafe-replay.ll -o /dev/null 2>&1 | FileCheck %s --check-prefix=REPLAY-REJECT
; RUN: not llc -mtriple=riscv32 -mattr=+xtttensixbh -O2 %t/unsafe-replay.ll -o /dev/null 2>&1 | FileCheck %s --check-prefix=REPLAY-REJECT
; RUN: llc -mtriple=riscv32 -mattr=+xtttensixbh -O0 -verify-machineinstrs %t/raw-bound-replay.ll -o - | FileCheck %s --check-prefix=RAW-REPLAY
; RUN: llc -mtriple=riscv32 -mattr=+xtttensixbh -O2 -verify-machineinstrs %t/raw-bound-replay.ll -o - | FileCheck %s --check-prefix=RAW-REPLAY
;
; A bound SFPU scope retains ordinary native issue, local dynamic instruction
; ports, complete MOP programming and ordinary scalar stack memory. GPR
; scratch and stack operations may be selected and allocated; none may become
; an SFPU temporary or an additional data move. Local port identity belongs to
; the selected TRISC issuer, not to a hard-coded Math wrapper.

;--- valid.ll
declare void @llvm.tt.bh.setadc(i32 immarg, i32 immarg, i32 immarg, i32 immarg)
declare void @llvm.tt.bh.setadc.port(i32 immarg, i32, i32, i32, i32)
declare void @llvm.tt.bh.setadc.mop(i32 immarg, i32 immarg, i32 immarg, i32 immarg, i32 immarg)
declare void @llvm.tt.bh.mop.clear(i32 immarg)
declare void @llvm.tt.bh.mop(i32 immarg, i32 immarg, i32 immarg)
declare void @llvm.tt.bh.sfpu.mov.all(i32 immarg, i32 immarg)
declare void @llvm.tt.bh.sfpu.store(i32 immarg, i32, i32 immarg, i32 immarg)

define i32 @bound_with_ordinary(i8 noundef %field) "tensix-executor"="trisc2" {
; ISEL-LABEL: name: bound_with_ordinary
; ISEL-NOT: class: sfpr
; ISEL: TTSETADC 7, 0, 0, 1,
; ISEL: PseudoTTSETADCPort 0, {{(killed )?}}%{{[0-9]+}}, {{(killed )?}}%{{[0-9]+}},
; ISEL: early-clobber %{{[0-9]+}}:gpr, early-clobber %{{[0-9]+}}:gpr = PseudoTTSETADCMop 2, 1, 0, 0, 1,
; ISEL: PseudoTTMOPClear 3,
; ISEL: PseudoTTMOPClear 8,
; ISEL: TTMOP 0, 0, 1,
; ISEL: $tt_l0 = TTSFPMOVAll $tt_c9,
; ISEL-NOT: class: sfpr
; ISEL: TTSFPSTORE $tt_l0, 0, 0, 4,
; NATIVE-LABEL: bound_with_ordinary:
; NATIVE: sw {{[a-z0-9]+}}, {{[0-9]+}}(sp)
; NATIVE: .word
; NATIVE: sw
; NATIVE: .word 0x06000000
; Direct issue rotates each raw ISA word left by two bits.
; SFPMOV(all, l0, c9): rol32(0x7c000902, 2) = 0xf0002409.
; SFPSTORE(l0, offset=0, addrmod=0, format=4):
; rol32(0x72040000, 2) = 0xc8100001. These are fixed encoding oracles,
; independent of the LLVM-generated text checked above.
; NATIVE-NEXT: .word 0xf0002409
; NATIVE-NEXT: .word 0xc8100001
; NATIVE: lw {{[a-z0-9]+}}, {{[0-9]+}}(sp)
; NATIVE: ret
entry:
  %slot = alloca i32, align 4
  %value = zext i8 %field to i32
  store volatile i32 %value, ptr %slot, align 4
  call void @llvm.tt.bh.setadc(i32 7, i32 0, i32 0, i32 1)
  call void @llvm.tt.bh.setadc.port(i32 0, i32 %value, i32 0, i32 0, i32 1)
  call void @llvm.tt.bh.setadc.mop(i32 2, i32 1, i32 0, i32 0, i32 1)
  call void @llvm.tt.bh.mop.clear(i32 3)
  call void @llvm.tt.bh.mop.clear(i32 4)
  call void @llvm.tt.bh.mop.clear(i32 5)
  call void @llvm.tt.bh.mop.clear(i32 6)
  call void @llvm.tt.bh.mop.clear(i32 7)
  call void @llvm.tt.bh.mop.clear(i32 8)
  call void @llvm.tt.bh.mop(i32 0, i32 0, i32 1)
  call void @llvm.tt.bh.sfpu.mov.all(i32 0, i32 9)
  call void @llvm.tt.bh.sfpu.store(i32 0, i32 0, i32 0, i32 4)
  %result = load volatile i32, ptr %slot, align 4
  ret i32 %result
}

; A bound function may still own an explicit ordinary recording and execute
; it while an LReg value stays live. The explicit replay owner prevents
; automatic selection, and the final physical value remains in L0.
declare void @llvm.tt.bh.replay.template.begin(i32 immarg, i32 immarg, i32 immarg, i32 immarg)
declare void @llvm.tt.bh.replay.template.end(i32 immarg)
declare void @llvm.tt.bh.replay.template.execute(i32 immarg)
declare void @llvm.tt.bh.nop()
define void @bound_with_explicit_replay() "tensix-executor"="trisc0" {
; ISEL-LABEL: name: bound_with_explicit_replay
; ISEL-NOT: class: sfpr
; ISEL: $tt_l0 = TTSFPMOVAll $tt_c9,
; ISEL-NEXT: PseudoTTReplayTemplateBegin 1, 0, 1, 0,
; ISEL-NEXT: PseudoTTReplayTemplateWord 1,
; ISEL-NEXT: PseudoTTReplayTemplateEnd 1,
; ISEL-NEXT: PseudoTTReplayTemplateExecute 1,
; ISEL-NEXT: TTSFPSTORE $tt_l0, 0, 0, 4,
; ISEL-NEXT: PseudoRET
; NATIVE-LABEL: bound_with_explicit_replay:
; NATIVE: .word 0xf0002409
; REPLAY encodes raw opcode 0x04, length at bit 4 and load at bit 0;
; direct issue rotates left by two. TTNOP's raw opcode is 0x02.
; NATIVE-NEXT: .word 0x10000044
; NATIVE-NEXT: .word 0x08000000
; NATIVE-NEXT: .word 0x10000040
; NATIVE-NEXT: .word 0xc8100001
; NATIVE-NEXT: ret
  call void @llvm.tt.bh.sfpu.mov.all(i32 0, i32 9)
  call void @llvm.tt.bh.replay.template.begin(i32 1, i32 0, i32 1, i32 0)
  call void @llvm.tt.bh.nop()
  call void @llvm.tt.bh.replay.template.end(i32 1)
  call void @llvm.tt.bh.replay.template.execute(i32 1)
  call void @llvm.tt.bh.sfpu.store(i32 0, i32 0, i32 0, i32 4)
  ret void
}

; An authored SFPU drain keeps its exact condition, full thread block, and
; ordinary NOP witness through both ISel and the O0/O2 native pipelines.
; L2 remains live across the first drain; neither physical binding nor the
; following store can acquire a repair copy, spill, or SFPU temporary.
; This is a native codegen regression, not whole-program mixed admission,
; Dst initialization, or a RISC-side observation/visibility proof.
declare void @llvm.tt.bh.stallwait(i32 immarg, i32 immarg)
define void @bound_with_sfpu_completion() "tensix-executor"="trisc1" {
; ISEL-LABEL: name: bound_with_sfpu_completion
; ISEL-NOT: class: sfpr
; ISEL-NOT: PseudoTTBound
; ISEL: $tt_l2 = TTSFPMOVAll $tt_c9,
; ISEL-NEXT: TTSTALLWAIT 2048, 511,
; ISEL-NEXT: TTNOP
; ISEL-NEXT: TTSFPSTORE $tt_l2, 8, 0, 3,
; ISEL-NEXT: TTSTALLWAIT 2048, 511,
; ISEL-NEXT: TTNOP
; ISEL-NEXT: PseudoRET
; NATIVE-LABEL: bound_with_sfpu_completion:
; NATIVE-NOT: sw
; NATIVE-NOT: lw
; NATIVE-NOT: .word
; NATIVE: .word 0xf0002489
; STALLWAIT has raw opcode 0xa2, stall_res at bit 15, wait_res at bit 0.
; rol32(0xa2000000 | (0x1ff << 15) | 0x800, 2) = 0x8bfe2002.
; TTNOP is raw 0x02000000, distinct from the SFPU-local hazard NOP.
; NEXT checks require exactly the authored native sequence and physical L2.
; NATIVE-NEXT: .word 0x8bfe2002
; NATIVE-NEXT: .word 0x08000000
; NATIVE-NEXT: .word 0xc88c0021
; NATIVE-NEXT: .word 0x8bfe2002
; NATIVE-NEXT: .word 0x08000000
; NATIVE-NEXT: ret
; NATIVE-NOT: .word
; NATIVE-NOT: sw
; NATIVE-NOT: lw
  call void @llvm.tt.bh.sfpu.mov.all(i32 2, i32 9)
  call void @llvm.tt.bh.stallwait(i32 2048, i32 511)
  call void @llvm.tt.bh.nop()
  call void @llvm.tt.bh.sfpu.store(i32 2, i32 8, i32 0, i32 3)
  call void @llvm.tt.bh.stallwait(i32 2048, i32 511)
  call void @llvm.tt.bh.nop()
  ret void
}

;--- raw-bound-replay.ll
; Structured record-only template retains its one recorded word at both
; optimization levels.
declare void @llvm.tt.bh.replay.template.begin(i32 immarg, i32 immarg, i32 immarg, i32 immarg)
declare void @llvm.tt.bh.replay.template.end(i32 immarg)
declare void @llvm.tt.bh.sfpu.mov.all(i32 immarg, i32 immarg)
define void @raw_bound_replay() "tensix-executor"="trisc2" {
; RAW-REPLAY-LABEL: raw_bound_replay:
; RAW-REPLAY-NOT: .word
; RAW-REPLAY: .word 0x10000044
; RAW-REPLAY-NEXT: .word 0xf0002409
; RAW-REPLAY-NEXT: ret
; RAW-REPLAY-NOT: .word
  call void @llvm.tt.bh.replay.template.begin(i32 1, i32 0, i32 1, i32 0)
  call void @llvm.tt.bh.sfpu.mov.all(i32 0, i32 9)
  call void @llvm.tt.bh.replay.template.end(i32 1)
  ret void
}

; A replay recording that still carries the retired SFPU intrinsic ABI is
; rejected before selection. The bound ordinary path must not silently infer
; a virtual carrier or synthesize a copy/spill to make the recording legal.
;--- unsafe-replay.ll
; REPLAY-REJECT: unsupported Tensix intrinsic ABI: llvm.tt.sfpencc
declare void @llvm.tt.bh.replay.template.begin(i32 immarg, i32 immarg, i32 immarg, i32 immarg)
declare void @llvm.tt.bh.replay.template.end(i32 immarg)
declare void @llvm.tt.sfpencc(i32, i32)
define void @unsafe_bound_replay() "tensix-executor"="trisc2" {
  call void @llvm.tt.bh.replay.template.begin(i32 1, i32 0, i32 1, i32 0)
  call void @llvm.tt.sfpencc(i32 0, i32 0)
  call void @llvm.tt.bh.replay.template.end(i32 1)
  ret void
}
