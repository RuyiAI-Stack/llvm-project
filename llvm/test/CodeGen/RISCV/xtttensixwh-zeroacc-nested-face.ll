; RUN: sed s/FACE_BASE/16/g %s | llc -mtriple=riscv32 -mattr=+xtttensixwh -o /dev/null
; RUN: sed s/FACE_BASE/17/g %s | not llc -mtriple=riscv32 -mattr=+xtttensixwh -o /dev/null 2>&1 | FileCheck %s
; CHECK: ZEROACC field where must be proven in [0, 31]
;
; The address after loop strength reduction is base + tile * 4 + i.
; The guarded iteration bounds hold at the issue even for the last tile.
target triple = "riscv32-unknown-elf"
declare void @llvm.tt.wh.zeroacc.port(i32 immarg, i32, i32, i32, i32, i32)
define void @kernel_main() "target-features"="+xtttensixwh" "tensix-executor"="trisc1" {
entry:
  br label %outer
outer:
  %base = phi i32 [FACE_BASE, %entry], [%nextbase, %advance]
  %tile = phi i32 [0, %entry], [%nexttile, %advance]
  %more = icmp samesign ult i32 %tile, 4
  br i1 %more, label %inner, label %exit
inner:
  %face = phi i32 [%base, %outer], [%nextface, %issue]
  %i = phi i32 [0, %outer], [%nexti, %issue]
  %active = icmp samesign ult i32 %i, 4
  br i1 %active, label %issue, label %advance
issue:
  call void @llvm.tt.wh.zeroacc.port(i32 0, i32 %face, i32 0, i32 0, i32 1, i32 1)
  %nextface = add nuw nsw i32 %face, 1
  %nexti = add nuw nsw i32 %i, 1
  br label %inner
advance:
  %nexttile = add nuw nsw i32 %tile, 1
  %nextbase = add nuw nsw i32 %base, 4
  br label %outer
exit:
  ret void
}
