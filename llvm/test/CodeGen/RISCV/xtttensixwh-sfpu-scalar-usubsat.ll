; RUN: split-file %s %t
; RUN: llc -mtriple=riscv32 -mattr=+xtttensixwh -O0 -verify-machineinstrs %t/word.ll -o - | FileCheck %s --implicit-check-not=call --implicit-check-not=tail
; RUN: llc -mtriple=riscv32 -mattr=+xtttensixwh -O2 -verify-machineinstrs %t/word.ll -o - | FileCheck %s --implicit-check-not=call --implicit-check-not=tail
; RUN: not llc -mtriple=riscv32 -mattr=+xtttensixwh %t/wide.ll -o /dev/null 2>&1 | FileCheck %s --check-prefix=WIDE
;
; An unsigned saturating word subtraction between SFPU operations is
; implemented entirely in scalar GPRs. The two dynamic operands keep
; constant folding from eliminating the operation under test.
;
;--- word.ll
declare i32 @llvm.usub.sat.i32(i32, i32)
declare void @llvm.tt.wh.sfpu.mov.all(i32 immarg, i32 immarg)
declare void @llvm.tt.wh.sfpu.store(i32 immarg, i32, i32 immarg, i32 immarg)

define i32 @credit(i32 %step, i32 %distance) "tensix-executor"="trisc1" {
; CHECK-LABEL: credit:
; CHECK-DAG: .word
; CHECK-DAG: sub
; CHECK: .word
; CHECK: ret
  call void @llvm.tt.wh.sfpu.mov.all(i32 3, i32 9)
  %threshold = call i32 @llvm.usub.sat.i32(i32 %step, i32 %distance)
  call void @llvm.tt.wh.sfpu.store(i32 3, i32 0, i32 0, i32 3)
  ret i32 %threshold
}

;--- wide.ll
declare i64 @llvm.usub.sat.i64(i64, i64)
declare void @llvm.tt.wh.sfpu.mov.all(i32 immarg, i32 immarg)

define i64 @wide(i64 %a, i64 %b) "tensix-executor"="trisc1" {
; WIDE: call has no verified SFPU preservation ABI
  call void @llvm.tt.wh.sfpu.mov.all(i32 3, i32 9)
  %threshold = call i64 @llvm.usub.sat.i64(i64 %a, i64 %b)
  ret i64 %threshold
}
