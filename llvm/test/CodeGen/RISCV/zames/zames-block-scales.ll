; RUN: llc -mtriple=riscv64 -mattr=+zames -verify-machineinstrs -filetype=obj %s -o %t
; RUN: llvm-objdump --mattr=+zames -d %t | FileCheck %s

define void @gemm_nvfp4(ptr %x, ptr %y, ptr %sa, ptr %sb, ptr %d, i64 %stride) {
; CHECK-LABEL: <gemm_nvfp4>:
; CHECK: li [[CFG:[ast][0-9]+]], 0x5{{[[:space:]]*$}}
; CHECK: mlb tr
; CHECK: msetcfg mcfg[[#A:]], [[CFG]]
; CHECK-NEXT: mlascale tr[[#A]],
; CHECK: msetcfg mcfg[[#B:]], [[CFG]]
; CHECK-NEXT: mlbscalet tr[[#B]],
; CHECK: li [[F32:[ast][0-9]+]], 0xc
; CHECK-NEXT: msetcfg mcfg[[#C:]], [[F32]]
; CHECK: msetcfg mcfg[[#B]], [[CFG]]
; CHECK-NEXT: msetcfg mcfg[[#A]], [[CFG]]
; CHECK-NEXT: mmacc acc[[#C - 4]], tr[[#B]], tr[[#A]]
; CHECK: msc acc[[#C - 4]],
  %a = call target("riscv.xsai.zames.tile.nvfp4") @llvm.riscv.xsai.zames.mla.triscv.xsai.zames.tile.nvfp4t(ptr %x, i64 %stride)
  %as = call target("riscv.xsai.zames.tile.nvfp4") @llvm.riscv.xsai.zames.mlascale.triscv.xsai.zames.tile.nvfp4t(target("riscv.xsai.zames.tile.nvfp4") %a, ptr %sa, i64 %stride)
  %b = call target("riscv.xsai.zames.tile.nvfp4") @llvm.riscv.xsai.zames.mlb.triscv.xsai.zames.tile.nvfp4t(ptr %y, i64 %stride)
  %bs = call target("riscv.xsai.zames.tile.nvfp4") @llvm.riscv.xsai.zames.mlbscalet.triscv.xsai.zames.tile.nvfp4t(target("riscv.xsai.zames.tile.nvfp4") %b, ptr %sb, i64 %stride)
  %c = call target("riscv.xsai.zames.tile.fp32") @llvm.riscv.xsai.zames.mzero.triscv.xsai.zames.tile.fp32t()
  %v = call target("riscv.xsai.zames.tile.fp32") @llvm.riscv.xsai.zames.mmacc.triscv.xsai.zames.tile.fp32t.triscv.xsai.zames.tile.nvfp4t.triscv.xsai.zames.tile.nvfp4t(target("riscv.xsai.zames.tile.nvfp4") %as, target("riscv.xsai.zames.tile.nvfp4") %bs, target("riscv.xsai.zames.tile.fp32") %c)
  call void @llvm.riscv.xsai.zames.msc.triscv.xsai.zames.tile.fp32t(target("riscv.xsai.zames.tile.fp32") %v, ptr %d, i64 %stride)
  ret void
}

define void @gemm_mxfp4(ptr %x, ptr %y, ptr %sa, ptr %sb, ptr %d, i64 %stride) {
; CHECK-LABEL: <gemm_mxfp4>:
; CHECK: li [[CFG:[ast][0-9]+]], 0x6{{[[:space:]]*$}}
; CHECK: mlb tr
; CHECK: msetcfg mcfg[[#A:]], [[CFG]]
; CHECK-NEXT: mlascale tr[[#A]],
; CHECK: msetcfg mcfg[[#B:]], [[CFG]]
; CHECK-NEXT: mlbscalet tr[[#B]],
; CHECK: li [[F32:[ast][0-9]+]], 0xc
; CHECK-NEXT: msetcfg mcfg[[#C:]], [[F32]]
; CHECK: msetcfg mcfg[[#B]], [[CFG]]
; CHECK-NEXT: msetcfg mcfg[[#A]], [[CFG]]
; CHECK-NEXT: mmacc acc[[#C - 4]], tr[[#B]], tr[[#A]]
; CHECK: msc acc[[#C - 4]],
  %a = call target("riscv.xsai.zames.tile.mxfp4") @llvm.riscv.xsai.zames.mla.triscv.xsai.zames.tile.mxfp4t(ptr %x, i64 %stride)
  %as = call target("riscv.xsai.zames.tile.mxfp4") @llvm.riscv.xsai.zames.mlascale.triscv.xsai.zames.tile.mxfp4t(target("riscv.xsai.zames.tile.mxfp4") %a, ptr %sa, i64 %stride)
  %b = call target("riscv.xsai.zames.tile.mxfp4") @llvm.riscv.xsai.zames.mlb.triscv.xsai.zames.tile.mxfp4t(ptr %y, i64 %stride)
  %bs = call target("riscv.xsai.zames.tile.mxfp4") @llvm.riscv.xsai.zames.mlbscalet.triscv.xsai.zames.tile.mxfp4t(target("riscv.xsai.zames.tile.mxfp4") %b, ptr %sb, i64 %stride)
  %c = call target("riscv.xsai.zames.tile.fp32") @llvm.riscv.xsai.zames.mzero.triscv.xsai.zames.tile.fp32t()
  %v = call target("riscv.xsai.zames.tile.fp32") @llvm.riscv.xsai.zames.mmacc.triscv.xsai.zames.tile.fp32t.triscv.xsai.zames.tile.mxfp4t.triscv.xsai.zames.tile.mxfp4t(target("riscv.xsai.zames.tile.mxfp4") %as, target("riscv.xsai.zames.tile.mxfp4") %bs, target("riscv.xsai.zames.tile.fp32") %c)
  call void @llvm.riscv.xsai.zames.msc.triscv.xsai.zames.tile.fp32t(target("riscv.xsai.zames.tile.fp32") %v, ptr %d, i64 %stride)
  ret void
}

define void @gemm_mxint4(ptr %x, ptr %y, ptr %sa, ptr %sb, ptr %d, i64 %stride) {
; CHECK-LABEL: <gemm_mxint4>:
; CHECK: li [[CFG:[ast][0-9]+]], 0xd{{[[:space:]]*$}}
; CHECK: mlb tr
; CHECK: msetcfg mcfg[[#A:]], [[CFG]]
; CHECK-NEXT: mlascale tr[[#A]],
; CHECK: msetcfg mcfg[[#B:]], [[CFG]]
; CHECK-NEXT: mlbscalet tr[[#B]],
; CHECK: li [[F32:[ast][0-9]+]], 0xc
; CHECK-NEXT: msetcfg mcfg[[#C:]], [[F32]]
; CHECK: msetcfg mcfg[[#B]], [[CFG]]
; CHECK-NEXT: msetcfg mcfg[[#A]], [[CFG]]
; CHECK-NEXT: mmacc acc[[#C - 4]], tr[[#B]], tr[[#A]]
; CHECK: msc acc[[#C - 4]],
  %a = call target("riscv.xsai.zames.tile.mxint4") @llvm.riscv.xsai.zames.mla.triscv.xsai.zames.tile.mxint4t(ptr %x, i64 %stride)
  %as = call target("riscv.xsai.zames.tile.mxint4") @llvm.riscv.xsai.zames.mlascale.triscv.xsai.zames.tile.mxint4t(target("riscv.xsai.zames.tile.mxint4") %a, ptr %sa, i64 %stride)
  %b = call target("riscv.xsai.zames.tile.mxint4") @llvm.riscv.xsai.zames.mlb.triscv.xsai.zames.tile.mxint4t(ptr %y, i64 %stride)
  %bs = call target("riscv.xsai.zames.tile.mxint4") @llvm.riscv.xsai.zames.mlbscalet.triscv.xsai.zames.tile.mxint4t(target("riscv.xsai.zames.tile.mxint4") %b, ptr %sb, i64 %stride)
  %c = call target("riscv.xsai.zames.tile.fp32") @llvm.riscv.xsai.zames.mzero.triscv.xsai.zames.tile.fp32t()
  %v = call target("riscv.xsai.zames.tile.fp32") @llvm.riscv.xsai.zames.mmacc.triscv.xsai.zames.tile.fp32t.triscv.xsai.zames.tile.mxint4t.triscv.xsai.zames.tile.mxint4t(target("riscv.xsai.zames.tile.mxint4") %as, target("riscv.xsai.zames.tile.mxint4") %bs, target("riscv.xsai.zames.tile.fp32") %c)
  call void @llvm.riscv.xsai.zames.msc.triscv.xsai.zames.tile.fp32t(target("riscv.xsai.zames.tile.fp32") %v, ptr %d, i64 %stride)
  ret void
}

define void @gemm_mxfp8e5m2(ptr %x, ptr %y, ptr %sa, ptr %sb, ptr %d, i64 %stride) {
; CHECK-LABEL: <gemm_mxfp8e5m2>:
; CHECK: li [[CFG:[ast][0-9]+]], 0xe{{[[:space:]]*$}}
; CHECK: mlb tr
; CHECK: msetcfg mcfg[[#A:]], [[CFG]]
; CHECK-NEXT: mlascale tr[[#A]],
; CHECK: msetcfg mcfg[[#B:]], [[CFG]]
; CHECK-NEXT: mlbscalet tr[[#B]],
; CHECK: li [[F32:[ast][0-9]+]], 0xc
; CHECK-NEXT: msetcfg mcfg[[#C:]], [[F32]]
; CHECK: msetcfg mcfg[[#B]], [[CFG]]
; CHECK-NEXT: msetcfg mcfg[[#A]], [[CFG]]
; CHECK-NEXT: mmacc acc[[#C - 4]], tr[[#B]], tr[[#A]]
; CHECK: msc acc[[#C - 4]],
  %a = call target("riscv.xsai.zames.tile.mxfp8e5m2") @llvm.riscv.xsai.zames.mla.triscv.xsai.zames.tile.mxfp8e5m2t(ptr %x, i64 %stride)
  %as = call target("riscv.xsai.zames.tile.mxfp8e5m2") @llvm.riscv.xsai.zames.mlascale.triscv.xsai.zames.tile.mxfp8e5m2t(target("riscv.xsai.zames.tile.mxfp8e5m2") %a, ptr %sa, i64 %stride)
  %b = call target("riscv.xsai.zames.tile.mxfp8e5m2") @llvm.riscv.xsai.zames.mlb.triscv.xsai.zames.tile.mxfp8e5m2t(ptr %y, i64 %stride)
  %bs = call target("riscv.xsai.zames.tile.mxfp8e5m2") @llvm.riscv.xsai.zames.mlbscalet.triscv.xsai.zames.tile.mxfp8e5m2t(target("riscv.xsai.zames.tile.mxfp8e5m2") %b, ptr %sb, i64 %stride)
  %c = call target("riscv.xsai.zames.tile.fp32") @llvm.riscv.xsai.zames.mzero.triscv.xsai.zames.tile.fp32t()
  %v = call target("riscv.xsai.zames.tile.fp32") @llvm.riscv.xsai.zames.mmacc.triscv.xsai.zames.tile.fp32t.triscv.xsai.zames.tile.mxfp8e5m2t.triscv.xsai.zames.tile.mxfp8e5m2t(target("riscv.xsai.zames.tile.mxfp8e5m2") %as, target("riscv.xsai.zames.tile.mxfp8e5m2") %bs, target("riscv.xsai.zames.tile.fp32") %c)
  call void @llvm.riscv.xsai.zames.msc.triscv.xsai.zames.tile.fp32t(target("riscv.xsai.zames.tile.fp32") %v, ptr %d, i64 %stride)
  ret void
}

define void @gemm_mxfp8e4m3(ptr %x, ptr %y, ptr %sa, ptr %sb, ptr %d, i64 %stride) {
; CHECK-LABEL: <gemm_mxfp8e4m3>:
; CHECK: li [[CFG:[ast][0-9]+]], 0xf{{[[:space:]]*$}}
; CHECK: mlb tr
; CHECK: msetcfg mcfg[[#A:]], [[CFG]]
; CHECK-NEXT: mlascale tr[[#A]],
; CHECK: msetcfg mcfg[[#B:]], [[CFG]]
; CHECK-NEXT: mlbscalet tr[[#B]],
; CHECK: li [[F32:[ast][0-9]+]], 0xc
; CHECK-NEXT: msetcfg mcfg[[#C:]], [[F32]]
; CHECK: msetcfg mcfg[[#B]], [[CFG]]
; CHECK-NEXT: msetcfg mcfg[[#A]], [[CFG]]
; CHECK-NEXT: mmacc acc[[#C - 4]], tr[[#B]], tr[[#A]]
; CHECK: msc acc[[#C - 4]],
  %a = call target("riscv.xsai.zames.tile.mxfp8e4m3") @llvm.riscv.xsai.zames.mla.triscv.xsai.zames.tile.mxfp8e4m3t(ptr %x, i64 %stride)
  %as = call target("riscv.xsai.zames.tile.mxfp8e4m3") @llvm.riscv.xsai.zames.mlascale.triscv.xsai.zames.tile.mxfp8e4m3t(target("riscv.xsai.zames.tile.mxfp8e4m3") %a, ptr %sa, i64 %stride)
  %b = call target("riscv.xsai.zames.tile.mxfp8e4m3") @llvm.riscv.xsai.zames.mlb.triscv.xsai.zames.tile.mxfp8e4m3t(ptr %y, i64 %stride)
  %bs = call target("riscv.xsai.zames.tile.mxfp8e4m3") @llvm.riscv.xsai.zames.mlbscalet.triscv.xsai.zames.tile.mxfp8e4m3t(target("riscv.xsai.zames.tile.mxfp8e4m3") %b, ptr %sb, i64 %stride)
  %c = call target("riscv.xsai.zames.tile.fp32") @llvm.riscv.xsai.zames.mzero.triscv.xsai.zames.tile.fp32t()
  %v = call target("riscv.xsai.zames.tile.fp32") @llvm.riscv.xsai.zames.mmacc.triscv.xsai.zames.tile.fp32t.triscv.xsai.zames.tile.mxfp8e4m3t.triscv.xsai.zames.tile.mxfp8e4m3t(target("riscv.xsai.zames.tile.mxfp8e4m3") %as, target("riscv.xsai.zames.tile.mxfp8e4m3") %bs, target("riscv.xsai.zames.tile.fp32") %c)
  call void @llvm.riscv.xsai.zames.msc.triscv.xsai.zames.tile.fp32t(target("riscv.xsai.zames.tile.fp32") %v, ptr %d, i64 %stride)
  ret void
}

declare target("riscv.xsai.zames.tile.nvfp4") @llvm.riscv.xsai.zames.mla.triscv.xsai.zames.tile.nvfp4t(ptr, i64)
declare target("riscv.xsai.zames.tile.nvfp4") @llvm.riscv.xsai.zames.mlascale.triscv.xsai.zames.tile.nvfp4t(target("riscv.xsai.zames.tile.nvfp4"), ptr, i64)
declare target("riscv.xsai.zames.tile.nvfp4") @llvm.riscv.xsai.zames.mlb.triscv.xsai.zames.tile.nvfp4t(ptr, i64)
declare target("riscv.xsai.zames.tile.nvfp4") @llvm.riscv.xsai.zames.mlbscalet.triscv.xsai.zames.tile.nvfp4t(target("riscv.xsai.zames.tile.nvfp4"), ptr, i64)
declare target("riscv.xsai.zames.tile.fp32") @llvm.riscv.xsai.zames.mzero.triscv.xsai.zames.tile.fp32t()
declare target("riscv.xsai.zames.tile.fp32") @llvm.riscv.xsai.zames.mmacc.triscv.xsai.zames.tile.fp32t.triscv.xsai.zames.tile.nvfp4t.triscv.xsai.zames.tile.nvfp4t(target("riscv.xsai.zames.tile.nvfp4"), target("riscv.xsai.zames.tile.nvfp4"), target("riscv.xsai.zames.tile.fp32"))
declare void @llvm.riscv.xsai.zames.msc.triscv.xsai.zames.tile.fp32t(target("riscv.xsai.zames.tile.fp32"), ptr, i64)
declare target("riscv.xsai.zames.tile.mxfp4") @llvm.riscv.xsai.zames.mla.triscv.xsai.zames.tile.mxfp4t(ptr, i64)
declare target("riscv.xsai.zames.tile.mxfp4") @llvm.riscv.xsai.zames.mlascale.triscv.xsai.zames.tile.mxfp4t(target("riscv.xsai.zames.tile.mxfp4"), ptr, i64)
declare target("riscv.xsai.zames.tile.mxfp4") @llvm.riscv.xsai.zames.mlb.triscv.xsai.zames.tile.mxfp4t(ptr, i64)
declare target("riscv.xsai.zames.tile.mxfp4") @llvm.riscv.xsai.zames.mlbscalet.triscv.xsai.zames.tile.mxfp4t(target("riscv.xsai.zames.tile.mxfp4"), ptr, i64)
declare target("riscv.xsai.zames.tile.fp32") @llvm.riscv.xsai.zames.mmacc.triscv.xsai.zames.tile.fp32t.triscv.xsai.zames.tile.mxfp4t.triscv.xsai.zames.tile.mxfp4t(target("riscv.xsai.zames.tile.mxfp4"), target("riscv.xsai.zames.tile.mxfp4"), target("riscv.xsai.zames.tile.fp32"))
declare target("riscv.xsai.zames.tile.mxint4") @llvm.riscv.xsai.zames.mla.triscv.xsai.zames.tile.mxint4t(ptr, i64)
declare target("riscv.xsai.zames.tile.mxint4") @llvm.riscv.xsai.zames.mlascale.triscv.xsai.zames.tile.mxint4t(target("riscv.xsai.zames.tile.mxint4"), ptr, i64)
declare target("riscv.xsai.zames.tile.mxint4") @llvm.riscv.xsai.zames.mlb.triscv.xsai.zames.tile.mxint4t(ptr, i64)
declare target("riscv.xsai.zames.tile.mxint4") @llvm.riscv.xsai.zames.mlbscalet.triscv.xsai.zames.tile.mxint4t(target("riscv.xsai.zames.tile.mxint4"), ptr, i64)
declare target("riscv.xsai.zames.tile.fp32") @llvm.riscv.xsai.zames.mmacc.triscv.xsai.zames.tile.fp32t.triscv.xsai.zames.tile.mxint4t.triscv.xsai.zames.tile.mxint4t(target("riscv.xsai.zames.tile.mxint4"), target("riscv.xsai.zames.tile.mxint4"), target("riscv.xsai.zames.tile.fp32"))
declare target("riscv.xsai.zames.tile.mxfp8e5m2") @llvm.riscv.xsai.zames.mla.triscv.xsai.zames.tile.mxfp8e5m2t(ptr, i64)
declare target("riscv.xsai.zames.tile.mxfp8e5m2") @llvm.riscv.xsai.zames.mlascale.triscv.xsai.zames.tile.mxfp8e5m2t(target("riscv.xsai.zames.tile.mxfp8e5m2"), ptr, i64)
declare target("riscv.xsai.zames.tile.mxfp8e5m2") @llvm.riscv.xsai.zames.mlb.triscv.xsai.zames.tile.mxfp8e5m2t(ptr, i64)
declare target("riscv.xsai.zames.tile.mxfp8e5m2") @llvm.riscv.xsai.zames.mlbscalet.triscv.xsai.zames.tile.mxfp8e5m2t(target("riscv.xsai.zames.tile.mxfp8e5m2"), ptr, i64)
declare target("riscv.xsai.zames.tile.fp32") @llvm.riscv.xsai.zames.mmacc.triscv.xsai.zames.tile.fp32t.triscv.xsai.zames.tile.mxfp8e5m2t.triscv.xsai.zames.tile.mxfp8e5m2t(target("riscv.xsai.zames.tile.mxfp8e5m2"), target("riscv.xsai.zames.tile.mxfp8e5m2"), target("riscv.xsai.zames.tile.fp32"))
declare target("riscv.xsai.zames.tile.mxfp8e4m3") @llvm.riscv.xsai.zames.mla.triscv.xsai.zames.tile.mxfp8e4m3t(ptr, i64)
declare target("riscv.xsai.zames.tile.mxfp8e4m3") @llvm.riscv.xsai.zames.mlascale.triscv.xsai.zames.tile.mxfp8e4m3t(target("riscv.xsai.zames.tile.mxfp8e4m3"), ptr, i64)
declare target("riscv.xsai.zames.tile.mxfp8e4m3") @llvm.riscv.xsai.zames.mlb.triscv.xsai.zames.tile.mxfp8e4m3t(ptr, i64)
declare target("riscv.xsai.zames.tile.mxfp8e4m3") @llvm.riscv.xsai.zames.mlbscalet.triscv.xsai.zames.tile.mxfp8e4m3t(target("riscv.xsai.zames.tile.mxfp8e4m3"), ptr, i64)
declare target("riscv.xsai.zames.tile.fp32") @llvm.riscv.xsai.zames.mmacc.triscv.xsai.zames.tile.fp32t.triscv.xsai.zames.tile.mxfp8e4m3t.triscv.xsai.zames.tile.mxfp8e4m3t(target("riscv.xsai.zames.tile.mxfp8e4m3"), target("riscv.xsai.zames.tile.mxfp8e4m3"), target("riscv.xsai.zames.tile.fp32"))

; A zero tile stride requires a GPR other than x0.
define void @zero_stride(ptr %src, ptr %dst) {
; CHECK-LABEL: <zero_stride>:
; CHECK: li [[ZERO:[ast][0-9]+]], 0x0
; CHECK: mla [[TR:tr[0-3]]], (a0), [[ZERO]]
; CHECK: mlascale [[TR]], (a0), [[ZERO]]
; CHECK: msascale [[TR]], (a1), [[ZERO]]
  %d = call target("riscv.xsai.zames.tile.mxfp4") @llvm.riscv.xsai.zames.mla.triscv.xsai.zames.tile.mxfp4t(ptr %src, i64 0)
  %t = call target("riscv.xsai.zames.tile.mxfp4") @llvm.riscv.xsai.zames.mlascale.triscv.xsai.zames.tile.mxfp4t(target("riscv.xsai.zames.tile.mxfp4") %d, ptr %src, i64 0)
  call void @llvm.riscv.xsai.zames.msascale.triscv.xsai.zames.tile.mxfp4t(target("riscv.xsai.zames.tile.mxfp4") %t, ptr %dst, i64 0)
  ret void
}

; Whole transfers carry no per-format configuration, and each scale load
; updates the same physical TR as the tile whose data it preserves.
define void @scale_images(ptr %src, ptr %dst, i64 %stride) {
; CHECK-LABEL: <scale_images>:
; CHECK-NOT: msetcfg
; CHECK: mla.whole [[TR:tr[0-3]]],
; CHECK-NEXT: mlbscale.whole [[TR]],
; CHECK-NEXT: msascale.whole [[TR]],
  %d = call target("riscv.xsai.zames.tile.mxfp4") @llvm.riscv.xsai.zames.mla.whole.triscv.xsai.zames.tile.mxfp4t(ptr %src)
  %t = call target("riscv.xsai.zames.tile.mxfp4") @llvm.riscv.xsai.zames.mlbscale.whole.triscv.xsai.zames.tile.mxfp4t(target("riscv.xsai.zames.tile.mxfp4") %d, ptr %src)
  call void @llvm.riscv.xsai.zames.msascale.whole.triscv.xsai.zames.tile.mxfp4t(target("riscv.xsai.zames.tile.mxfp4") %t, ptr %dst)
; CHECK: mlascalet [[TR]],
; CHECK: msbscalet [[TR]],
; CHECK: mlbscale [[TR]],
; CHECK: msascalet [[TR]],
; CHECK: msascale [[TR]],
; CHECK: msbscale [[TR]],
  %at = call target("riscv.xsai.zames.tile.mxfp4") @llvm.riscv.xsai.zames.mlascalet.triscv.xsai.zames.tile.mxfp4t(target("riscv.xsai.zames.tile.mxfp4") %t, ptr %src, i64 %stride)
  call void @llvm.riscv.xsai.zames.msbscalet.triscv.xsai.zames.tile.mxfp4t(target("riscv.xsai.zames.tile.mxfp4") %at, ptr %dst, i64 %stride)
  %b = call target("riscv.xsai.zames.tile.mxfp4") @llvm.riscv.xsai.zames.mlbscale.triscv.xsai.zames.tile.mxfp4t(target("riscv.xsai.zames.tile.mxfp4") %at, ptr %src, i64 %stride)
  call void @llvm.riscv.xsai.zames.msascalet.triscv.xsai.zames.tile.mxfp4t(target("riscv.xsai.zames.tile.mxfp4") %b, ptr %dst, i64 %stride)
  call void @llvm.riscv.xsai.zames.msascale.triscv.xsai.zames.tile.mxfp4t(target("riscv.xsai.zames.tile.mxfp4") %b, ptr %dst, i64 %stride)
  call void @llvm.riscv.xsai.zames.msbscale.triscv.xsai.zames.tile.mxfp4t(target("riscv.xsai.zames.tile.mxfp4") %b, ptr %dst, i64 %stride)
  ret void
}

declare target("riscv.xsai.zames.tile.mxfp4") @llvm.riscv.xsai.zames.mla.whole.triscv.xsai.zames.tile.mxfp4t(ptr)
declare target("riscv.xsai.zames.tile.mxfp4") @llvm.riscv.xsai.zames.mlbscale.whole.triscv.xsai.zames.tile.mxfp4t(target("riscv.xsai.zames.tile.mxfp4"), ptr)
declare void @llvm.riscv.xsai.zames.msascale.whole.triscv.xsai.zames.tile.mxfp4t(target("riscv.xsai.zames.tile.mxfp4"), ptr)
declare target("riscv.xsai.zames.tile.mxfp4") @llvm.riscv.xsai.zames.mlascalet.triscv.xsai.zames.tile.mxfp4t(target("riscv.xsai.zames.tile.mxfp4"), ptr, i64)
declare target("riscv.xsai.zames.tile.mxfp4") @llvm.riscv.xsai.zames.mlbscale.triscv.xsai.zames.tile.mxfp4t(target("riscv.xsai.zames.tile.mxfp4"), ptr, i64)
declare void @llvm.riscv.xsai.zames.msascalet.triscv.xsai.zames.tile.mxfp4t(target("riscv.xsai.zames.tile.mxfp4"), ptr, i64)
declare void @llvm.riscv.xsai.zames.msbscalet.triscv.xsai.zames.tile.mxfp4t(target("riscv.xsai.zames.tile.mxfp4"), ptr, i64)
declare void @llvm.riscv.xsai.zames.msascale.triscv.xsai.zames.tile.mxfp4t(target("riscv.xsai.zames.tile.mxfp4"), ptr, i64)
declare void @llvm.riscv.xsai.zames.msbscale.triscv.xsai.zames.tile.mxfp4t(target("riscv.xsai.zames.tile.mxfp4"), ptr, i64)
