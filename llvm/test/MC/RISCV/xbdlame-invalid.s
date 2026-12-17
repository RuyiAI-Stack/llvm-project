# RUN: split-file %s %t
# RUN: not llvm-mc -triple=riscv64 -mattr=+xbdlame %t/operands.s 2>&1 \
# RUN:   | FileCheck %t/operands.s --check-prefix=ERR
# RUN: llvm-mc -triple=riscv64 -mattr=+xbdlame -filetype=obj %t/encodings.s \
# RUN:   | llvm-objdump -d --mattr=+xbdlame - \
# RUN:   | FileCheck %t/encodings.s --check-prefix=UNKNOWN

#--- operands.s
# ERR: :[[#@LINE+1]]:{{[0-9]+}}: error:
mgettyp a0, m8

# ERR: :[[#@LINE+1]]:{{[0-9]+}}: error:
agettyp a0, ad8

# ERR: :[[#@LINE+1]]:{{[0-9]+}}: error:
asettyp acc0, a1

# ERR: :[[#@LINE+1]]:{{[0-9]+}}: error:
mmul.2d acc8, m0, m1

# ERR: :[[#@LINE+1]]:{{[0-9]+}}: error:
mmulacc.2d acc0, acc3, m1

# ERR: :[[#@LINE+1]]:{{[0-9]+}}: error:
mls.st acc0, (a0), a1, B

# ERR: :[[#@LINE+1]]:{{[0-9]+}}: error:
mss.st m0, (a0), a1, C

# ERR: :[[#@LINE+1]]:{{[0-9]+}}: error:
mss.tst m0, (a0), a1, A

# ERR: :[[#@LINE+1]]:{{[0-9]+}}: error:
mlfactor.nv acc0, (a0), a1, C

# ERR: :[[#@LINE+1]]:{{[0-9]+}}: error:
mlsparse m0, (a0), a1, A

# ERR: :[[#@LINE+1]]:{{[0-9]+}}: error:
msetgroupmodei a0, 1

# ERR: :[[#@LINE+1]]:{{[0-9]+}}: error:
msetgroupmodei a0, 4

# ERR: :[[#@LINE+1]]:{{[0-9]+}}: error:
m.arrive.64 a0

#--- encodings.s
.insn 4, 0xd81383ab # mmul.2d with invalid Acc encoding
# UNKNOWN: d81383ab <unknown>
.insn 4, 0xd814042b # mmul.2d with invalid M encoding
# UNKNOWN-NEXT: {{.*}}d814042b <unknown>
.insn 4, 0xd640852b # msetgroupmodei with reserved mode 1
# UNKNOWN-NEXT: {{.*}}d640852b <unknown>
.insn 4, 0xa8b50c2b # mls.st with B role bit and Acc encoding
# UNKNOWN-NEXT: {{.*}}a8b50c2b <unknown>
.insn 4, 0xaeb503ab # mss.tst with A encoding
# UNKNOWN-NEXT: {{.*}}aeb503ab <unknown>
.insn 4, 0xdab503ab # mlsparse with A role
# UNKNOWN-NEXT: {{.*}}dab503ab <unknown>
.insn 4, 0x0fd5308b # m.arrive.63 with nonzero rd
# UNKNOWN-NEXT: {{.*}}0fd5308b <unknown>
