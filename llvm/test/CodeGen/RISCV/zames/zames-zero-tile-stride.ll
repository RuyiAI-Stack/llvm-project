; RUN: llc -mtriple=riscv64 -mattr=+zames -verify-machineinstrs -filetype=obj %s -o %t
; RUN: llvm-objdump --mattr=+zames -d %t | FileCheck %s

; rs2 names a nonzero GPR holding zero for these tile transfers.
define void @zero_stride_a(ptr %src, ptr %dst) {
; CHECK-LABEL: <zero_stride_a>:
; CHECK: li [[ZERO:[ast][0-9]+]], 0x0
; CHECK: mla [[TILE:tr[0-3]]], (a0), [[ZERO]]
; CHECK: msa [[TILE]], (a1), [[ZERO]]
  %tile = call target("riscv.xsai.zames.tile.int8") @llvm.riscv.xsai.zames.mla.triscv.xsai.zames.tile.int8t(ptr %src, i64 0)
  call void @llvm.riscv.xsai.zames.msa.triscv.xsai.zames.tile.int8t(target("riscv.xsai.zames.tile.int8") %tile, ptr %dst, i64 0)
  ret void
}

define void @zero_stride_b(ptr %src, ptr %dst) {
; CHECK-LABEL: <zero_stride_b>:
; CHECK: li [[ZERO:[ast][0-9]+]], 0x0
; CHECK: mlb [[TILE:tr[0-3]]], (a0), [[ZERO]]
; CHECK: msb [[TILE]], (a1), [[ZERO]]
  %tile = call target("riscv.xsai.zames.tile.int8") @llvm.riscv.xsai.zames.mlb.triscv.xsai.zames.tile.int8t(ptr %src, i64 0)
  call void @llvm.riscv.xsai.zames.msb.triscv.xsai.zames.tile.int8t(target("riscv.xsai.zames.tile.int8") %tile, ptr %dst, i64 0)
  ret void
}

define void @zero_stride_c(ptr %src, ptr %dst) {
; CHECK-LABEL: <zero_stride_c>:
; CHECK: li [[ZERO:[ast][0-9]+]], 0x0
; CHECK: mlc [[TILE:acc[0-3]]], (a0), [[ZERO]]
; CHECK: msc [[TILE]], (a1), [[ZERO]]
  %tile = call target("riscv.xsai.zames.tile.fp32") @llvm.riscv.xsai.zames.mlc.triscv.xsai.zames.tile.fp32t(ptr %src, i64 0)
  call void @llvm.riscv.xsai.zames.msc.triscv.xsai.zames.tile.fp32t(target("riscv.xsai.zames.tile.fp32") %tile, ptr %dst, i64 0)
  ret void
}

declare target("riscv.xsai.zames.tile.int8") @llvm.riscv.xsai.zames.mla.triscv.xsai.zames.tile.int8t(ptr, i64)
declare void @llvm.riscv.xsai.zames.msa.triscv.xsai.zames.tile.int8t(target("riscv.xsai.zames.tile.int8"), ptr, i64)
declare target("riscv.xsai.zames.tile.int8") @llvm.riscv.xsai.zames.mlb.triscv.xsai.zames.tile.int8t(ptr, i64)
declare void @llvm.riscv.xsai.zames.msb.triscv.xsai.zames.tile.int8t(target("riscv.xsai.zames.tile.int8"), ptr, i64)
declare target("riscv.xsai.zames.tile.fp32") @llvm.riscv.xsai.zames.mlc.triscv.xsai.zames.tile.fp32t(ptr, i64)
declare void @llvm.riscv.xsai.zames.msc.triscv.xsai.zames.tile.fp32t(target("riscv.xsai.zames.tile.fp32"), ptr, i64)
