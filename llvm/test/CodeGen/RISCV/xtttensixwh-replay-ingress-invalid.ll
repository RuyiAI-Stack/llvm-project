; RUN: split-file %s %t
; RUN: not llc -mtriple=riscv32 -mattr=+xtttensixwh -verify-machineinstrs %t/raw.ll -o /dev/null 2>&1 | FileCheck %s --check-prefix=RETIRED
; RUN: not llc -mtriple=riscv32 -mattr=+xtttensixwh -verify-machineinstrs %t/port.ll -o /dev/null 2>&1 | FileCheck %s --check-prefix=RETIRED
; RUN: not llc -mtriple=riscv32 -mattr=+xtttensixwh -verify-machineinstrs %t/mop.ll -o /dev/null 2>&1 | FileCheck %s --check-prefix=RETIRED
; RUN: not llc -mtriple=riscv32 -mattr=+xtttensixwh -verify-machineinstrs %t/legacy-template.ll -o /dev/null 2>&1 | FileCheck %s --check-prefix=RETIRED
; RUN: not llc -mtriple=riscv32 -mattr=+xtttensixwh -verify-machineinstrs %t/legacy-end.ll -o /dev/null 2>&1 | FileCheck %s --check-prefix=RETIRED
; RUN: not llc -mtriple=riscv32 -mattr=+xtttensixwh -verify-machineinstrs %t/cross-gen.ll -o /dev/null 2>&1 | FileCheck %s --check-prefix=CROSSGEN
;
; Retired raw/unprefixed replay controls have no LLVM intrinsic declaration,
; and Blackhole-qualified replay templates are rejected on Wormhole.
; Native MC REPLAY is a serialization boundary, not a second LLVM ingress.
; RETIRED: unsupported Tensix intrinsic ABI
; CROSSGEN: Replay intrinsic architecture does not match target feature

;--- raw.ll
declare void @llvm.tt.replay(i32 immarg, i32 immarg, i32 immarg, i32 immarg)
define void @raw_control() "tensix-executor"="trisc1" {
  call void @llvm.tt.replay(i32 1, i32 1, i32 1, i32 0)
  ret void
}

;--- port.ll
declare void @llvm.tt.replay.port(i32 immarg, i32, i32, i32, i32)
define void @port_control() "tensix-executor"="trisc1" {
  call void @llvm.tt.replay.port(i32 0, i32 1, i32 1, i32 1, i32 0)
  ret void
}

;--- mop.ll
declare void @llvm.tt.replay.mop(i32 immarg, i32, i32, i32, i32)
define void @mop_control() "tensix-executor"="trisc1" {
  call void @llvm.tt.replay.mop(i32 2, i32 1, i32 1, i32 1, i32 0)
  ret void
}

;--- legacy-template.ll
declare void @llvm.tt.replay.template.begin(i32 immarg, i32 immarg, i32 immarg, i32 immarg)
declare void @llvm.tt.replay.template.end(i32 immarg)
declare void @llvm.tt.replay.template.execute(i32 immarg)
define void @legacy_template() "tensix-executor"="trisc1" {
  call void @llvm.tt.replay.template.begin(i32 41, i32 1, i32 0, i32 0)
  call void @llvm.tt.replay.template.end(i32 41)
  call void @llvm.tt.replay.template.execute(i32 41)
  ret void
}

;--- legacy-end.ll
declare void @llvm.tt.replay.record.end()
define void @legacy_record_end() "tensix-executor"="trisc1" {
  call void @llvm.tt.replay.record.end()
  ret void
}

;--- cross-gen.ll
declare void @llvm.tt.bh.replay.template.begin(i32 immarg, i32 immarg, i32 immarg, i32 immarg)
declare void @llvm.tt.bh.replay.template.end(i32 immarg)
declare void @llvm.tt.bh.replay.template.execute(i32 immarg)
define void @bh_template_on_wh() "tensix-executor"="trisc1" {
  call void @llvm.tt.bh.replay.template.begin(i32 41, i32 1, i32 0, i32 0)
  call void @llvm.tt.bh.replay.template.end(i32 41)
  call void @llvm.tt.bh.replay.template.execute(i32 41)
  ret void
}
