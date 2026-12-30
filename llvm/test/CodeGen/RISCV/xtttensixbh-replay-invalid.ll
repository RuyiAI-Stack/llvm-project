; RUN: split-file %s %t
; RUN: not llc -mtriple=riscv32 -mattr=+xtttensixbh %t/raw-retired.ll -o /dev/null 2>&1 | FileCheck %s --check-prefix=RETIRED
; RUN: not llc -mtriple=riscv32 -mattr=+xtttensixbh %t/no-end.ll -o /dev/null 2>&1 | FileCheck %s --check-prefix=END
; RUN: not llc -mtriple=riscv32 -mattr=+xtttensixbh %t/join.ll -o /dev/null 2>&1 | FileCheck %s --check-prefix=JOIN
; RUN: not llc -mtriple=riscv32 -mattr=+xtttensixbh %t/slot.ll -o /dev/null 2>&1 | FileCheck %s --check-prefix=SLOT
; RUN: not llc -mtriple=riscv32 -mattr=+xtttensixbh %t/dynamic.ll -o /dev/null 2>&1 | FileCheck %s --check-prefix=DYNAMIC
; RETIRED: unsupported Tensix intrinsic ABI: llvm.tt.replay
; END: replay template body cannot cross scalar control or observable memory/call effects
; JOIN: replay template execute requires a dominating record
; SLOT: immediate operand 0 must be in [2, 8]
; DYNAMIC: immarg operand has non-immediate parameter

;--- raw-retired.ll
declare void @llvm.tt.replay(i32 immarg, i32 immarg, i32 immarg, i32 immarg)
declare void @llvm.tt.bh.nop()
define void @bad() "tensix-executor"="trisc1" {
  call void @llvm.tt.replay(i32 1, i32 0, i32 1, i32 0)
  call void @llvm.tt.bh.nop()
  ret void
}
;--- no-end.ll
declare void @llvm.tt.bh.replay.template.begin(i32 immarg, i32 immarg, i32 immarg, i32 immarg)
declare void @llvm.tt.bh.nop()
define void @bad() "tensix-executor"="trisc1" {
  call void @llvm.tt.bh.replay.template.begin(i32 1, i32 0, i32 1, i32 0)
  call void @llvm.tt.bh.nop()
  ret void
}
;--- join.ll
declare void @llvm.tt.bh.replay.template.begin(i32 immarg, i32 immarg, i32 immarg, i32 immarg)
declare void @llvm.tt.bh.replay.template.end(i32 immarg)
declare void @llvm.tt.bh.replay.template.execute(i32 immarg)
declare void @llvm.tt.bh.nop()
define void @bad(i1 %condition) "tensix-executor"="trisc1" {
entry:
  br i1 %condition, label %record, label %run
record:
  call void @llvm.tt.bh.replay.template.begin(i32 1, i32 0, i32 1, i32 0)
  call void @llvm.tt.bh.nop()
  call void @llvm.tt.bh.replay.template.end(i32 1)
  br label %run
run:
  call void @llvm.tt.bh.replay.template.execute(i32 1)
  ret void
}
;--- slot.ll
declare void @llvm.tt.bh.nop.mop(i32 immarg)
define void @bad() "tensix-executor"="trisc1" {
  call void @llvm.tt.bh.nop.mop(i32 1)
  ret void
}
;--- dynamic.ll
declare void @llvm.tt.bh.replay.template.begin(i32 immarg, i32 immarg, i32 immarg, i32 immarg)
define void @bad(i32 noundef %start) "tensix-executor"="trisc1" {
  call void @llvm.tt.bh.replay.template.begin(i32 1, i32 0, i32 1, i32 %start)
  ret void
}
