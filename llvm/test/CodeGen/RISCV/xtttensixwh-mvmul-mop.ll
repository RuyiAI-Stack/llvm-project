; RUN: split-file %s %t
; RUN: not llc -mtriple=riscv32 -mattr=+xtttensixwh -verify-machineinstrs -filetype=obj %t/missing.ll -o /dev/null 2>&1 | FileCheck %s --check-prefix=MISSING
; RUN: llc -mtriple=riscv32 -mattr=+xtttensixwh -verify-machineinstrs %t/row.ll -o - | FileCheck %s
; RUN: not llc -mtriple=riscv32 -mattr=+xtttensixwh -verify-machineinstrs %t/width.ll -o /dev/null 2>&1 | FileCheck %s --check-prefix=WIDTH
; RUN: not llc -mtriple=riscv32 -mattr=+xtttensixwh -verify-machineinstrs %t/slot.ll -o /dev/null 2>&1 | FileCheck %s --check-prefix=SLOT
; RUN: not llc -mtriple=riscv32 -mattr=+xtttensixwh -verify-machineinstrs %t/dynamic.ll -o /dev/null 2>&1 | FileCheck %s --check-prefix=DYNAMIC

; Bug Hypothesis: WH accepts direct MVMUL but not its legal MOP form, or
; stores the BH layout or rotated issue word instead of the WH raw word.
; Check the actual word and MMIO address of each tail; no slot executes at setup.
; CHECK-LABEL: kernel:
; CHECK: lui [[WORD0:[a-z0-9]+]], 155656
; CHECK-NEXT: lui [[ADDR0:[a-z0-9]+]], 1047424
; CHECK-NEXT: sw [[WORD0]], 28([[ADDR0]])
; CHECK: lui [[WORD1:[a-z0-9]+]], 155664
; CHECK-NEXT: lui [[ADDR1:[a-z0-9]+]], 1047424
; CHECK-NEXT: sw [[WORD1]], 32([[ADDR1]])
; CHECK: lui [[WORD2:[a-z0-9]+]], 157840
; CHECK-NEXT: addi [[WORD2]], [[WORD2]], 16
; CHECK-NEXT: lui [[ADDR2:[a-z0-9]+]], 1047424
; CHECK-NEXT: sw [[WORD2]], 24([[ADDR2]])
; CHECK-LABEL: dynamic_control:
; CHECK: sw a0,
; CHECK: sw a1,
; MISSING: Tensix MOP execution requires all seven instruction slots to be configured
; WIDTH: must be in [0, 3]
; SLOT: immediate operand 0 must be in [2, 8]
; DYNAMIC: immarg operand has non-immediate parameter

;--- row.ll
target triple = "riscv32"
declare void @llvm.tt.wh.mvmul.mop(i32 immarg, i32 immarg, i32 immarg, i32 immarg, i32 immarg)
declare void @llvm.tt.wh.mop.execute(i32 immarg, i32 immarg, i32 immarg)
declare void @llvm.tt.wh.mop.control.write(i32 immarg, i32)
declare void @llvm.tt.wh.mop.clear(i32 immarg)
define void @kernel() "tensix-executor"="trisc1" {
  call void @llvm.tt.wh.mop.control.write(i32 0, i32 2)
  call void @llvm.tt.wh.mop.control.write(i32 1, i32 2)
  call void @llvm.tt.wh.mop.clear(i32 2)
  call void @llvm.tt.wh.mop.clear(i32 3)
  call void @llvm.tt.wh.mop.clear(i32 4)
  call void @llvm.tt.wh.mop.clear(i32 5)
  call void @llvm.tt.wh.mvmul.mop(i32 7, i32 0, i32 1, i32 0, i32 0)
  call void @llvm.tt.wh.mvmul.mop(i32 8, i32 0, i32 2, i32 0, i32 0)
  call void @llvm.tt.wh.mvmul.mop(i32 6, i32 16, i32 2, i32 1, i32 2)
  call void @llvm.tt.wh.mop.execute(i32 0, i32 0, i32 1)
  ret void
}

define void @dynamic_control(i32 noundef %outer, i32 noundef %inner) "tensix-executor"="trisc1" {
  call void @llvm.tt.wh.mop.control.write(i32 0, i32 %outer)
  call void @llvm.tt.wh.mop.control.write(i32 1, i32 %inner)
  call void @llvm.tt.wh.mop.clear(i32 2)
  call void @llvm.tt.wh.mop.clear(i32 3)
  call void @llvm.tt.wh.mop.clear(i32 4)
  call void @llvm.tt.wh.mop.clear(i32 5)
  call void @llvm.tt.wh.mop.clear(i32 6)
  call void @llvm.tt.wh.mop.clear(i32 7)
  call void @llvm.tt.wh.mop.clear(i32 8)
  call void @llvm.tt.wh.mop.execute(i32 0, i32 0, i32 1)
  ret void
}

;--- width.ll
declare void @llvm.tt.wh.mvmul.mop(i32 immarg, i32 immarg, i32 immarg, i32 immarg, i32 immarg)
define void @bad() "tensix-executor"="trisc1" {
  call void @llvm.tt.wh.mvmul.mop(i32 6, i32 16, i32 4, i32 1, i32 2)
  ret void
}

;--- slot.ll
declare void @llvm.tt.wh.mvmul.mop(i32 immarg, i32 immarg, i32 immarg, i32 immarg, i32 immarg)
define void @bad() "tensix-executor"="trisc1" {
  call void @llvm.tt.wh.mvmul.mop(i32 9, i32 16, i32 2, i32 1, i32 2)
  ret void
}

;--- dynamic.ll
declare void @llvm.tt.wh.mvmul.mop(i32 immarg, i32 immarg, i32 immarg, i32 immarg, i32 immarg)
define void @bad(i32 %arg) "tensix-executor"="trisc1" {
  call void @llvm.tt.wh.mvmul.mop(i32 6, i32 16, i32 %arg, i32 1, i32 2)
  ret void
}

;--- missing.ll
declare void @llvm.tt.wh.mvmul.mop(i32 immarg, i32 immarg, i32 immarg, i32 immarg, i32 immarg)
declare void @llvm.tt.wh.mop.execute(i32 immarg, i32 immarg, i32 immarg)
define void @missing() "tensix-executor"="trisc1" {
  call void @llvm.tt.wh.mvmul.mop(i32 6, i32 16, i32 2, i32 1, i32 2)
  call void @llvm.tt.wh.mop.execute(i32 0, i32 0, i32 1)
  ret void
}
