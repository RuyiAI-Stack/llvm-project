; RUN: llc -mtriple=riscv64 -mattr=+xbdlame -verify-machineinstrs < %s \
; RUN:   | FileCheck %s --check-prefix=CHECK
; RUN: llc -mtriple=riscv32 -mattr=+xbdlame -verify-machineinstrs < %s \
; RUN:   | FileCheck %s --check-prefix=CHECK

declare target("riscv.bdlame.md") @llvm.riscv.bdlame.msettyp(i32)
declare i32 @llvm.riscv.bdlame.mgettyp(target("riscv.bdlame.md"))
declare target("riscv.bdlame.ad") @llvm.riscv.bdlame.asettyp(i32)
declare i32 @llvm.riscv.bdlame.agettyp(target("riscv.bdlame.ad"))
declare i32 @llvm.riscv.bdlame.msettilem.i32(i32)
declare i32 @llvm.riscv.bdlame.msettilek.i32(i32)
declare i32 @llvm.riscv.bdlame.msettilen.i32(i32)
declare i32 @llvm.riscv.bdlame.msetgroupmode.i32(i32)
declare i32 @llvm.riscv.bdlame.msetgroupmodei.i32(i32)
declare target("riscv.bdlame.matrix") @llvm.riscv.bdlame.mconv.ew(
    target("riscv.bdlame.matrix"))
declare target("riscv.bdlame.acc") @llvm.riscv.bdlame.mmul.2d(
    target("riscv.bdlame.matrix"), target("riscv.bdlame.matrix"))
declare target("riscv.bdlame.acc") @llvm.riscv.bdlame.mmulacc.2d(
    target("riscv.bdlame.acc"), target("riscv.bdlame.matrix"),
    target("riscv.bdlame.matrix"))
declare target("riscv.bdlame.acc") @llvm.riscv.bdlame.mmulsp.2d(
    target("riscv.bdlame.matrix"), target("riscv.bdlame.matrix"))
declare target("riscv.bdlame.acc") @llvm.riscv.bdlame.mmulspacc.2d(
    target("riscv.bdlame.acc"), target("riscv.bdlame.matrix"),
    target("riscv.bdlame.matrix"))
declare target("riscv.bdlame.matrix") @llvm.riscv.bdlame.mls.st.a(ptr, i32)
declare target("riscv.bdlame.matrix") @llvm.riscv.bdlame.mls.st.b(ptr, i32)
declare target("riscv.bdlame.acc") @llvm.riscv.bdlame.mls.st.c(ptr, i32)
declare void @llvm.riscv.bdlame.mss.st.a(
    target("riscv.bdlame.matrix"), ptr, i32)
declare void @llvm.riscv.bdlame.mss.st.b(
    target("riscv.bdlame.matrix"), ptr, i32)
declare void @llvm.riscv.bdlame.mss.st.c(
    target("riscv.bdlame.acc"), ptr, i32)
declare void @llvm.riscv.bdlame.mss.tst(target("riscv.bdlame.acc"), ptr, i32)
declare void @llvm.riscv.bdlame.mlfactor.mx.a(
    target("riscv.bdlame.matrix"), ptr, i32)
declare void @llvm.riscv.bdlame.mlfactor.mx.b(
    target("riscv.bdlame.matrix"), ptr, i32)
declare void @llvm.riscv.bdlame.mlfactor.nv.a(
    target("riscv.bdlame.matrix"), ptr, i32)
declare void @llvm.riscv.bdlame.mlfactor.nv.b(
    target("riscv.bdlame.matrix"), ptr, i32)
declare void @llvm.riscv.bdlame.mlsparse(
    target("riscv.bdlame.matrix"), ptr, i32)
declare void @llvm.riscv.bdlame.m.inquire.eventid(i32 immarg)
declare void @llvm.riscv.bdlame.m.arrive.eventid(i32 immarg)
declare void @llvm.riscv.bdlame.m.wfe.eventid(i32 immarg, i16)
declare void @llvm.riscv.bdlame.m.clear.eventid(i32 immarg)

define void @bdlame_intrinsics(ptr %base, i32 %stride, i32 %value,
                               i16 %count) {
entry:
  %md = call target("riscv.bdlame.md") @llvm.riscv.bdlame.msettyp(i32 %value)
  %md.bits = call i32 @llvm.riscv.bdlame.mgettyp(
      target("riscv.bdlame.md") %md)
  %ad = call target("riscv.bdlame.ad") @llvm.riscv.bdlame.asettyp(i32 %value)
  %ad.bits = call i32 @llvm.riscv.bdlame.agettyp(
      target("riscv.bdlame.ad") %ad)
  %tile.m = call i32 @llvm.riscv.bdlame.msettilem.i32(i32 %value)
  %tile.k = call i32 @llvm.riscv.bdlame.msettilek.i32(i32 %value)
  %tile.n = call i32 @llvm.riscv.bdlame.msettilen.i32(i32 %value)
  %mode = call i32 @llvm.riscv.bdlame.msetgroupmode.i32(i32 %value)
  %mode.imm = call i32 @llvm.riscv.bdlame.msetgroupmodei.i32(i32 2)
  %a = call target("riscv.bdlame.matrix") @llvm.riscv.bdlame.mls.st.a(
      ptr %base, i32 %stride)
  %b = call target("riscv.bdlame.matrix") @llvm.riscv.bdlame.mls.st.b(
      ptr %base, i32 %stride)
  %converted = call target("riscv.bdlame.matrix") @llvm.riscv.bdlame.mconv.ew(
      target("riscv.bdlame.matrix") %a)
  %acc = call target("riscv.bdlame.acc") @llvm.riscv.bdlame.mmul.2d(
      target("riscv.bdlame.matrix") %converted,
      target("riscv.bdlame.matrix") %b)
  %acc.updated = call target("riscv.bdlame.acc")
      @llvm.riscv.bdlame.mmulacc.2d(target("riscv.bdlame.acc") %acc,
                                    target("riscv.bdlame.matrix") %a,
                                    target("riscv.bdlame.matrix") %b)
  %acc.sp = call target("riscv.bdlame.acc") @llvm.riscv.bdlame.mmulsp.2d(
      target("riscv.bdlame.matrix") %a,
      target("riscv.bdlame.matrix") %b)
  %acc.sp.updated = call target("riscv.bdlame.acc")
      @llvm.riscv.bdlame.mmulspacc.2d(target("riscv.bdlame.acc") %acc.sp,
                                      target("riscv.bdlame.matrix") %a,
                                      target("riscv.bdlame.matrix") %b)
  %c = call target("riscv.bdlame.acc") @llvm.riscv.bdlame.mls.st.c(
      ptr %base, i32 %stride)
  call void @llvm.riscv.bdlame.mss.st.a(
      target("riscv.bdlame.matrix") %a, ptr %base, i32 %stride)
  call void @llvm.riscv.bdlame.mss.st.b(
      target("riscv.bdlame.matrix") %b, ptr %base, i32 %stride)
  call void @llvm.riscv.bdlame.mss.st.c(
      target("riscv.bdlame.acc") %c, ptr %base, i32 %stride)
  call void @llvm.riscv.bdlame.mss.tst(
      target("riscv.bdlame.acc") %acc.updated, ptr %base, i32 %stride)
  call void @llvm.riscv.bdlame.mlfactor.mx.a(
      target("riscv.bdlame.matrix") %a, ptr %base, i32 %stride)
  call void @llvm.riscv.bdlame.mlfactor.mx.b(
      target("riscv.bdlame.matrix") %b, ptr %base, i32 %stride)
  call void @llvm.riscv.bdlame.mlfactor.nv.a(
      target("riscv.bdlame.matrix") %a, ptr %base, i32 %stride)
  call void @llvm.riscv.bdlame.mlfactor.nv.b(
      target("riscv.bdlame.matrix") %b, ptr %base, i32 %stride)
  call void @llvm.riscv.bdlame.mlsparse(
      target("riscv.bdlame.matrix") %a, ptr %base, i32 %stride)
  call void @llvm.riscv.bdlame.m.inquire.eventid(i32 0)
  call void @llvm.riscv.bdlame.m.inquire.eventid(i32 63)
  call void @llvm.riscv.bdlame.m.arrive.eventid(i32 0)
  call void @llvm.riscv.bdlame.m.arrive.eventid(i32 63)
  call void @llvm.riscv.bdlame.m.wfe.eventid(i32 0, i16 %count)
  call void @llvm.riscv.bdlame.m.wfe.eventid(i32 63, i16 %count)
  call void @llvm.riscv.bdlame.m.clear.eventid(i32 0)
  call void @llvm.riscv.bdlame.m.clear.eventid(i32 63)
  ret void
}

; CHECK-LABEL: bdlame_intrinsics:
; CHECK: msettyp
; CHECK: mgettyp
; CHECK: asettyp
; CHECK: agettyp
; CHECK: msettilem
; CHECK: msettilek
; CHECK: msettilen
; CHECK: msetgroupmode
; CHECK: msetgroupmodei
; CHECK: mls.st {{.*}}, A
; CHECK: mls.st {{.*}}, B
; CHECK: mconv.ew
; CHECK: mmul.2d
; CHECK: mmulacc.2d
; CHECK: mmulsp.2d
; CHECK: mmulspacc.2d
; CHECK: mls.st {{.*}}, C
; CHECK: mss.st {{.*}}, A
; CHECK: mss.st {{.*}}, B
; CHECK: mss.st {{.*}}, C
; CHECK: mss.tst
; CHECK: mlfactor.mx {{.*}}, A
; CHECK: mlfactor.mx {{.*}}, B
; CHECK: mlfactor.nv {{.*}}, A
; CHECK: mlfactor.nv {{.*}}, B
; CHECK: mlsparse
; CHECK: m.inquire.0 zero
; CHECK: m.inquire.63 zero
; CHECK: m.arrive.0 zero
; CHECK: m.arrive.63 zero
; CHECK: m.wfe.0
; CHECK: m.wfe.63
; CHECK: m.clear.0 zero
; CHECK: m.clear.63 zero
