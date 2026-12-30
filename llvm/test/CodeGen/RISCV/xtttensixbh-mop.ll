; RUN: llc -mtriple=riscv32 -mattr=+xtttensixbh -O2 -verify-machineinstrs %s -o - | FileCheck %s
; RUN: llc -mtriple=riscv32 -mattr=+xtttensixbh -O0 -stop-after=finalize-isel %s -o - | FileCheck %s --check-prefix=ISEL

declare void @llvm.tt.bh.nop.mop(i32 immarg)
declare void @llvm.tt.bh.mvmul.mop(i32 immarg, i32 immarg, i32 immarg, i32 immarg, i32 immarg)
declare void @llvm.tt.bh.replay.template.mop(i32 immarg, i32 immarg)
declare void @llvm.tt.bh.mop.clear(i32 immarg)
declare void @llvm.tt.bh.replay.template.begin(i32 immarg, i32 immarg, i32 immarg, i32 immarg)
declare void @llvm.tt.bh.replay.template.end(i32 immarg)
declare void @llvm.tt.bh.nop()
declare void @llvm.tt.bh.mop(i32 immarg, i32 immarg, i32 immarg)

; Slot programming must not execute its instruction. In particular, an MVMUL
; slot becomes a configuration SW, and the REPLAY template reference may be
; configured before its record is materialized.
define void @mop_template() "tensix-executor"="trisc1" {
; CHECK-LABEL: mop_template:
; CHECK: .word 0x10000084
; CHECK: .word 0x08000000
; CHECK: .word 0x08000000
; CHECK: lui [[ADDR:[a-z0-9]+]], 1047424
; CHECK: sw {{[a-z0-9]+}}, 8([[ADDR]])
; CHECK: sw
; CHECK: .word 0x06000000
; CHECK: ret
; ISEL-LABEL: name: mop_template
; ISEL: PseudoTTReplayTemplateBegin 1, 0, 1, 0
; ISEL: PseudoTTReplayTemplateEnd 1
; ISEL: PseudoTTNOPMop 2
; ISEL: PseudoTTMVMULMop 3, 0, 0, 0, 0
; ISEL: PseudoTTReplayTemplateMop 1, 7
  call void @llvm.tt.bh.replay.template.begin(i32 1, i32 0, i32 1, i32 0)
  call void @llvm.tt.bh.nop()
  call void @llvm.tt.bh.nop()
  call void @llvm.tt.bh.replay.template.end(i32 1)
  call void @llvm.tt.bh.nop.mop(i32 2)
  call void @llvm.tt.bh.mvmul.mop(i32 3, i32 0, i32 0, i32 0, i32 0)
  call void @llvm.tt.bh.mop.clear(i32 4)
  call void @llvm.tt.bh.mop.clear(i32 5)
  call void @llvm.tt.bh.mop.clear(i32 6)
  call void @llvm.tt.bh.replay.template.mop(i32 1, i32 7)
  call void @llvm.tt.bh.nop.mop(i32 8)
  call void @llvm.tt.bh.mop(i32 0, i32 0, i32 1)
  ret void
}

; A cleared slot must contain the architectural NOP word, not zero. MOP
; template 1 recognizes only opcode 0x02 as disabling its second loop slot.
; Configuration stores receive raw 0x02000000, not rotated 0x08000000.
define void @mop_clear_nop() "tensix-executor"="trisc1" {
; CHECK-LABEL: mop_clear_nop:
; CHECK: lui [[CLEAR_WORD:[a-z0-9]+]], 8192
; CHECK-NEXT: lui [[CLEAR_ADDR:[a-z0-9]+]], 1047424
; CHECK-NEXT: sw [[CLEAR_WORD]], 24([[CLEAR_ADDR]])
; CHECK-NEXT: ret
; ISEL-LABEL: name: mop_clear_nop
; ISEL: PseudoTTMOPClear 6
  call void @llvm.tt.bh.mop.clear(i32 6)
  ret void
}

; Explicit NOP programming must have the same configuration payload.
define void @mop_explicit_nop() "tensix-executor"="trisc1" {
; CHECK-LABEL: mop_explicit_nop:
; CHECK: lui [[NOP_WORD:[a-z0-9]+]], 8192
; CHECK-NEXT: lui [[NOP_ADDR:[a-z0-9]+]], 1047424
; CHECK-NEXT: sw [[NOP_WORD]], 24([[NOP_ADDR]])
; CHECK-NEXT: ret
; ISEL-LABEL: name: mop_explicit_nop
; ISEL: PseudoTTNOPMop 6
  call void @llvm.tt.bh.nop.mop(i32 6)
  ret void
}
