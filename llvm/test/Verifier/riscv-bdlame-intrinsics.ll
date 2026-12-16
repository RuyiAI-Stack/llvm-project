; RUN: split-file %s %t
; RUN: llvm-as %t/valid.ll -o - | llvm-dis -o - \
; RUN:   | FileCheck %s --check-prefix=VALID
; RUN: not llvm-as %t/wrong-register-bank.ll -o /dev/null 2>&1 \
; RUN:   | FileCheck %s --check-prefix=BANK

;--- valid.ll
declare target("riscv.bdlame.md") @llvm.riscv.bdlame.msettyp(
    i32)
declare target("riscv.bdlame.ad") @llvm.riscv.bdlame.asettyp(
    i32)
declare i32 @llvm.riscv.bdlame.mgettyp(target("riscv.bdlame.md"))
declare i32 @llvm.riscv.bdlame.agettyp(target("riscv.bdlame.ad"))
declare target("riscv.bdlame.matrix") @llvm.riscv.bdlame.mls.st.a(
    ptr, i64)
declare target("riscv.bdlame.matrix") @llvm.riscv.bdlame.mconv.ew(
    target("riscv.bdlame.matrix"))
declare target("riscv.bdlame.acc") @llvm.riscv.bdlame.mmul.2d(
    target("riscv.bdlame.matrix"), target("riscv.bdlame.matrix"))
define void @valid(ptr %base, i64 %stride) {
  %md = call target("riscv.bdlame.md") @llvm.riscv.bdlame.msettyp(
      i32 0)
  %ad = call target("riscv.bdlame.ad") @llvm.riscv.bdlame.asettyp(
      i32 0)
  %md.bits = call i32 @llvm.riscv.bdlame.mgettyp(
      target("riscv.bdlame.md") %md)
  %ad.bits = call i32 @llvm.riscv.bdlame.agettyp(
      target("riscv.bdlame.ad") %ad)
  %a = call target("riscv.bdlame.matrix") @llvm.riscv.bdlame.mls.st.a(
      ptr %base, i64 %stride)
  %b = call target("riscv.bdlame.matrix") @llvm.riscv.bdlame.mls.st.a(
      ptr %base, i64 %stride)
  %converted = call target("riscv.bdlame.matrix")
      @llvm.riscv.bdlame.mconv.ew(target("riscv.bdlame.matrix") %a)
  %acc = call target("riscv.bdlame.acc") @llvm.riscv.bdlame.mmul.2d(
      target("riscv.bdlame.matrix") %converted,
      target("riscv.bdlame.matrix") %b)
  ret void
}

; VALID: target("riscv.bdlame.md") @llvm.riscv.bdlame.msettyp
; VALID: target("riscv.bdlame.ad") @llvm.riscv.bdlame.asettyp

;--- wrong-register-bank.ll
declare target("riscv.bdlame.ad") @llvm.riscv.bdlame.asettyp(i32)
declare i32 @llvm.riscv.bdlame.mgettyp(target("riscv.bdlame.md"))

define i32 @wrong_bank() {
  %ad = call target("riscv.bdlame.ad") @llvm.riscv.bdlame.asettyp(i32 0)
  %result = call i32 @llvm.riscv.bdlame.mgettyp(
      target("riscv.bdlame.ad") %ad)
  ret i32 %result
}
; BANK: Intrinsic called with incompatible signature
