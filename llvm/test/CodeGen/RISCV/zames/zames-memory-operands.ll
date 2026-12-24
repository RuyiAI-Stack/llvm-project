; RUN: llc -mtriple=riscv64 -mattr=+zames \
; RUN:   -stop-after=finalize-isel -o - %s \
; RUN:   | FileCheck %s --check-prefix=ISEL
; RUN: llc -mtriple=riscv64 -mattr=+zames \
; RUN:   -stop-after=riscv-expand-pseudo-pre-ra -o - %s \
; RUN:   | FileCheck %s --check-prefix=PRERA
; RUN: llc -mtriple=riscv64 -mattr=+zames \
; RUN:   -stop-after=riscv-expand-pseudo-pre-emit -o - %s \
; RUN:   | FileCheck %s --check-prefix=POSTRA

; Every ZAMES load/store MachineInstr must carry a MachineMemOperand through
; all three expansion stages. Normal/transpose accesses use the conservative
; address-space fallback (no %ir value), whole accesses keep the exact base
; pointer. Load results feed matching stores so nothing is deleted as unused.

define void @zames_mem_ab_i8(ptr %src, ptr %dst, i64 %s) {
; ISEL-LABEL: name: zames_mem_ab_i8
; ISEL: PSEUDO_XSAI_ZAMES_MLA_A_I8_PRE {{.*}}:: (load unknown-size
; ISEL: PSEUDO_XSAI_ZAMES_MLAT_A_I8_PRE {{.*}}:: (load unknown-size
; ISEL: PSEUDO_XSAI_ZAMES_MLB_B_I8_PRE {{.*}}:: (load unknown-size
; ISEL: PSEUDO_XSAI_ZAMES_MLBT_B_I8_PRE {{.*}}:: (load unknown-size
; ISEL: PSEUDO_XSAI_ZAMES_MSA_A_I8_PRE {{.*}}:: (store unknown-size
; ISEL: PSEUDO_XSAI_ZAMES_MSAT_A_I8_PRE {{.*}}:: (store unknown-size
; ISEL: PSEUDO_XSAI_ZAMES_MSB_B_I8_PRE {{.*}}:: (store unknown-size
; ISEL: PSEUDO_XSAI_ZAMES_MSBT_B_I8_PRE {{.*}}:: (store unknown-size
; PRERA-LABEL: name: zames_mem_ab_i8
; PRERA: PSEUDO_XSAI_ZAMES_MLA_A_I8 {{.*}}:: (load unknown-size
; PRERA: PSEUDO_XSAI_ZAMES_MLAT_A_I8 {{.*}}:: (load unknown-size
; PRERA: PSEUDO_XSAI_ZAMES_MLB_B_I8 {{.*}}:: (load unknown-size
; PRERA: PSEUDO_XSAI_ZAMES_MLBT_B_I8 {{.*}}:: (load unknown-size
; PRERA: PSEUDO_XSAI_ZAMES_MSA_A_I8 {{.*}}:: (store unknown-size
; PRERA: PSEUDO_XSAI_ZAMES_MSAT_A_I8 {{.*}}:: (store unknown-size
; PRERA: PSEUDO_XSAI_ZAMES_MSB_B_I8 {{.*}}:: (store unknown-size
; PRERA: PSEUDO_XSAI_ZAMES_MSBT_B_I8 {{.*}}:: (store unknown-size
; POSTRA-LABEL: name: zames_mem_ab_i8
; POSTRA: XSAI_ZAMES_MSETCFG {{[^:]*$}}
; POSTRA: XSAI_ZAMES_MLA {{.*}}:: (load unknown-size
; POSTRA: XSAI_ZAMES_MLAT {{.*}}:: (load unknown-size
; POSTRA: XSAI_ZAMES_MLB {{.*}}:: (load unknown-size
; POSTRA: XSAI_ZAMES_MLBT {{.*}}:: (load unknown-size
; POSTRA: XSAI_ZAMES_MSA {{.*}}:: (store unknown-size
; POSTRA: XSAI_ZAMES_MSAT {{.*}}:: (store unknown-size
; POSTRA: XSAI_ZAMES_MSB {{.*}}:: (store unknown-size
; POSTRA: XSAI_ZAMES_MSBT {{.*}}:: (store unknown-size
  %ta = call target("riscv.xsai.zames.tile.int8") @llvm.riscv.xsai.zames.mla.triscv.xsai.zames.tile.int8t(ptr %src, i64 %s)
  %tat = call target("riscv.xsai.zames.tile.int8") @llvm.riscv.xsai.zames.mlat.triscv.xsai.zames.tile.int8t(ptr %src, i64 %s)
  %tb = call target("riscv.xsai.zames.tile.int8") @llvm.riscv.xsai.zames.mlb.triscv.xsai.zames.tile.int8t(ptr %src, i64 %s)
  %tbt = call target("riscv.xsai.zames.tile.int8") @llvm.riscv.xsai.zames.mlbt.triscv.xsai.zames.tile.int8t(ptr %src, i64 %s)
  call void @llvm.riscv.xsai.zames.msa.triscv.xsai.zames.tile.int8t(target("riscv.xsai.zames.tile.int8") %ta, ptr %dst, i64 %s)
  call void @llvm.riscv.xsai.zames.msat.triscv.xsai.zames.tile.int8t(target("riscv.xsai.zames.tile.int8") %tat, ptr %dst, i64 %s)
  call void @llvm.riscv.xsai.zames.msb.triscv.xsai.zames.tile.int8t(target("riscv.xsai.zames.tile.int8") %tb, ptr %dst, i64 %s)
  call void @llvm.riscv.xsai.zames.msbt.triscv.xsai.zames.tile.int8t(target("riscv.xsai.zames.tile.int8") %tbt, ptr %dst, i64 %s)
  ret void
}

define void @zames_mem_c_i32(ptr %src, ptr %dst, i64 %s) {
; ISEL-LABEL: name: zames_mem_c_i32
; ISEL: PSEUDO_XSAI_ZAMES_MLC_C_I32_PRE {{.*}}:: (load unknown-size
; ISEL: PSEUDO_XSAI_ZAMES_MLCT_C_I32_PRE {{.*}}:: (load unknown-size
; ISEL: PSEUDO_XSAI_ZAMES_MSC_C_I32_PRE {{.*}}:: (store unknown-size
; ISEL: PSEUDO_XSAI_ZAMES_MSCT_C_I32_PRE {{.*}}:: (store unknown-size
; PRERA-LABEL: name: zames_mem_c_i32
; PRERA: PSEUDO_XSAI_ZAMES_MLC_C_I32 {{.*}}:: (load unknown-size
; PRERA: PSEUDO_XSAI_ZAMES_MLCT_C_I32 {{.*}}:: (load unknown-size
; PRERA: PSEUDO_XSAI_ZAMES_MSC_C_I32 {{.*}}:: (store unknown-size
; PRERA: PSEUDO_XSAI_ZAMES_MSCT_C_I32 {{.*}}:: (store unknown-size
; POSTRA-LABEL: name: zames_mem_c_i32
; POSTRA: XSAI_ZAMES_MLC {{.*}}:: (load unknown-size
; POSTRA: XSAI_ZAMES_MLCT {{.*}}:: (load unknown-size
; POSTRA: XSAI_ZAMES_MSC {{.*}}:: (store unknown-size
; POSTRA: XSAI_ZAMES_MSCT {{.*}}:: (store unknown-size
  %tc = call target("riscv.xsai.zames.tile.int32") @llvm.riscv.xsai.zames.mlc.triscv.xsai.zames.tile.int32t(ptr %src, i64 %s)
  %tct = call target("riscv.xsai.zames.tile.int32") @llvm.riscv.xsai.zames.mlct.triscv.xsai.zames.tile.int32t(ptr %src, i64 %s)
  call void @llvm.riscv.xsai.zames.msc.triscv.xsai.zames.tile.int32t(target("riscv.xsai.zames.tile.int32") %tc, ptr %dst, i64 %s)
  call void @llvm.riscv.xsai.zames.msct.triscv.xsai.zames.tile.int32t(target("riscv.xsai.zames.tile.int32") %tct, ptr %dst, i64 %s)
  ret void
}

define void @zames_mem_whole(ptr %src, ptr %dst) {
; ISEL-LABEL: name: zames_mem_whole
; ISEL: XSAI_ZAMES_MLA {{.*}}$x0 {{.*}}:: (load unknown-size from %ir.src
; ISEL: XSAI_ZAMES_MLB {{.*}}$x0 {{.*}}:: (load unknown-size from %ir.src
; ISEL: XSAI_ZAMES_MLC {{.*}}$x0 {{.*}}:: (load unknown-size from %ir.src
; ISEL: XSAI_ZAMES_MSA {{.*}}$x0 {{.*}}:: (store unknown-size into %ir.dst
; ISEL: XSAI_ZAMES_MSB {{.*}}$x0 {{.*}}:: (store unknown-size into %ir.dst
; ISEL: XSAI_ZAMES_MSC {{.*}}$x0 {{.*}}:: (store unknown-size into %ir.dst
; PRERA-LABEL: name: zames_mem_whole
; PRERA: XSAI_ZAMES_MLA {{.*}}$x0 {{.*}}:: (load unknown-size from %ir.src
; PRERA: XSAI_ZAMES_MLB {{.*}}$x0 {{.*}}:: (load unknown-size from %ir.src
; PRERA: XSAI_ZAMES_MLC {{.*}}$x0 {{.*}}:: (load unknown-size from %ir.src
; PRERA: XSAI_ZAMES_MSA {{.*}}$x0 {{.*}}:: (store unknown-size into %ir.dst
; PRERA: XSAI_ZAMES_MSB {{.*}}$x0 {{.*}}:: (store unknown-size into %ir.dst
; PRERA: XSAI_ZAMES_MSC {{.*}}$x0 {{.*}}:: (store unknown-size into %ir.dst
; POSTRA-LABEL: name: zames_mem_whole
; POSTRA: XSAI_ZAMES_MLA {{.*}}$x0 {{.*}}:: (load unknown-size from %ir.src
; POSTRA: XSAI_ZAMES_MLB {{.*}}$x0 {{.*}}:: (load unknown-size from %ir.src
; POSTRA: XSAI_ZAMES_MLC {{.*}}$x0 {{.*}}:: (load unknown-size from %ir.src
; POSTRA: XSAI_ZAMES_MSA {{.*}}$x0 {{.*}}:: (store unknown-size into %ir.dst
; POSTRA: XSAI_ZAMES_MSB {{.*}}$x0 {{.*}}:: (store unknown-size into %ir.dst
; POSTRA: XSAI_ZAMES_MSC {{.*}}$x0 {{.*}}:: (store unknown-size into %ir.dst
  %a = call target("riscv.xsai.zames.tile.int8") @llvm.riscv.xsai.zames.mla.whole.triscv.xsai.zames.tile.int8t(ptr %src)
  %b = call target("riscv.xsai.zames.tile.int8") @llvm.riscv.xsai.zames.mlb.whole.triscv.xsai.zames.tile.int8t(ptr %src)
  %c = call target("riscv.xsai.zames.tile.int32") @llvm.riscv.xsai.zames.mlc.whole.triscv.xsai.zames.tile.int32t(ptr %src)
  call void @llvm.riscv.xsai.zames.msa.whole.triscv.xsai.zames.tile.int8t(target("riscv.xsai.zames.tile.int8") %a, ptr %dst)
  call void @llvm.riscv.xsai.zames.msb.whole.triscv.xsai.zames.tile.int8t(target("riscv.xsai.zames.tile.int8") %b, ptr %dst)
  call void @llvm.riscv.xsai.zames.msc.whole.triscv.xsai.zames.tile.int32t(target("riscv.xsai.zames.tile.int32") %c, ptr %dst)
  ret void
}

declare target("riscv.xsai.zames.tile.int8") @llvm.riscv.xsai.zames.mla.triscv.xsai.zames.tile.int8t(ptr, i64)
declare target("riscv.xsai.zames.tile.int8") @llvm.riscv.xsai.zames.mlat.triscv.xsai.zames.tile.int8t(ptr, i64)
declare target("riscv.xsai.zames.tile.int8") @llvm.riscv.xsai.zames.mlb.triscv.xsai.zames.tile.int8t(ptr, i64)
declare target("riscv.xsai.zames.tile.int8") @llvm.riscv.xsai.zames.mlbt.triscv.xsai.zames.tile.int8t(ptr, i64)
declare target("riscv.xsai.zames.tile.int32") @llvm.riscv.xsai.zames.mlc.triscv.xsai.zames.tile.int32t(ptr, i64)
declare target("riscv.xsai.zames.tile.int32") @llvm.riscv.xsai.zames.mlct.triscv.xsai.zames.tile.int32t(ptr, i64)
declare void @llvm.riscv.xsai.zames.msa.triscv.xsai.zames.tile.int8t(target("riscv.xsai.zames.tile.int8"), ptr, i64)
declare void @llvm.riscv.xsai.zames.msat.triscv.xsai.zames.tile.int8t(target("riscv.xsai.zames.tile.int8"), ptr, i64)
declare void @llvm.riscv.xsai.zames.msb.triscv.xsai.zames.tile.int8t(target("riscv.xsai.zames.tile.int8"), ptr, i64)
declare void @llvm.riscv.xsai.zames.msbt.triscv.xsai.zames.tile.int8t(target("riscv.xsai.zames.tile.int8"), ptr, i64)
declare void @llvm.riscv.xsai.zames.msc.triscv.xsai.zames.tile.int32t(target("riscv.xsai.zames.tile.int32"), ptr, i64)
declare void @llvm.riscv.xsai.zames.msct.triscv.xsai.zames.tile.int32t(target("riscv.xsai.zames.tile.int32"), ptr, i64)
declare target("riscv.xsai.zames.tile.int8") @llvm.riscv.xsai.zames.mla.whole.triscv.xsai.zames.tile.int8t(ptr)
declare target("riscv.xsai.zames.tile.int8") @llvm.riscv.xsai.zames.mlb.whole.triscv.xsai.zames.tile.int8t(ptr)
declare target("riscv.xsai.zames.tile.int32") @llvm.riscv.xsai.zames.mlc.whole.triscv.xsai.zames.tile.int32t(ptr)
declare void @llvm.riscv.xsai.zames.msa.whole.triscv.xsai.zames.tile.int8t(target("riscv.xsai.zames.tile.int8"), ptr)
declare void @llvm.riscv.xsai.zames.msb.whole.triscv.xsai.zames.tile.int8t(target("riscv.xsai.zames.tile.int8"), ptr)
declare void @llvm.riscv.xsai.zames.msc.whole.triscv.xsai.zames.tile.int32t(target("riscv.xsai.zames.tile.int32"), ptr)
