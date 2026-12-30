# RUN: llvm-mc -triple=riscv64 %s | FileCheck %s
# RUN: llvm-mc -triple=riscv32 %s | FileCheck %s
# RUN: llvm-mc -triple=riscv32 -mattr=+xtttensixbh %s | FileCheck %s
# RUN: llvm-mc -triple=riscv32 -mattr=+xtttensixwh %s | FileCheck %s

# Tensix SFPU register spellings (l0..l7, c8..c15) must never capture ordinary
# RISC-V label symbols outside Tensix instruction operands.
l2:
  beq a0, a1, l2
# CHECK: beq a0, a1, l2
c9:
  j c9
# CHECK: j c9
