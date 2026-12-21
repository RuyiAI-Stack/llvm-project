# RUN: llvm-mc -triple=riscv64 -mattr=+xbdlame,-xame -M no-aliases \
# RUN:   -show-encoding %s \
# RUN:   | FileCheck %s --check-prefixes=CHECK,ENC
# RUN: llvm-mc -triple=riscv64 -mattr=+xbdlame,-xame -filetype=obj %s -o %t
# RUN: llvm-objdump -d --mattr=+xbdlame,-xame -M no-aliases \
# RUN:   --no-print-imm-hex %t \
# RUN:   | FileCheck %s
# RUN: not llvm-mc -triple=riscv64 %s 2>&1 | FileCheck %s --check-prefix=NO-EXT
# RUN: llvm-objdump -d --mattr=-xbdlame %t | FileCheck %s --check-prefix=UNKNOWN

# Ztt v0.7 matrix size, mode and type configuration.
msettilem a0, t6
# CHECK: msettilem a0, t6
# ENC-SAME: encoding: [0x2b,0x85,0x0f,0xd6]
# NO-EXT: error: instruction requires the following: 'XBDLAME'
# UNKNOWN: d60f852b <unknown>

msettilek a1, a0
# CHECK: msettilek a1, a0
# ENC-SAME: encoding: [0xab,0x05,0x15,0xd6]

msettilen a2, a1
# CHECK: msettilen a2, a1
# ENC-SAME: encoding: [0x2b,0x86,0x25,0xd6]

msetgroupmode a3, a2
# CHECK: msetgroupmode a3, a2
# ENC-SAME: encoding: [0xab,0x06,0x36,0xd6]

msetgroupmodei zero, 0
# CHECK: msetgroupmodei zero, 0
# ENC-SAME: encoding: [0x2b,0x00,0x40,0xd6]

msetgroupmodei a4, 2
# CHECK: msetgroupmodei a4, 2
# ENC-SAME: encoding: [0x2b,0x07,0x41,0xd6]

# Md is spelled mN in assembly. Ad uses the same encodings as Acc (8-15).
mgettyp a0, m7
# CHECK: mgettyp a0, m7
# ENC-SAME: encoding: [0x2b,0x85,0x23,0xa2]

msettyp m7, t6
# CHECK: msettyp m7, t6
# ENC-SAME: encoding: [0xab,0x83,0x3f,0xa2]

agettyp a1, ad0
# CHECK: agettyp a1, ad0
# ENC-SAME: encoding: [0xab,0x05,0x04,0xa2]

asettyp ad7, a1
# CHECK: asettyp ad7, a1
# ENC-SAME: encoding: [0xab,0x87,0x15,0xa2]

mconv.ew m4, m7
# CHECK: mconv.ew m4, m7
# ENC-SAME: encoding: [0x2b,0x82,0xd3,0xa2]

mmul.2d acc0, m7, m1
# CHECK: mmul.2d acc0, m7, m1
# ENC-SAME: encoding: [0x2b,0x84,0x13,0xd8]

mmulacc.2d acc7, m1, m7
# CHECK: mmulacc.2d acc7, m1, m7
# ENC-SAME: encoding: [0xab,0x87,0x70,0x94]

mmulsp.2d acc4, m0, m7
# CHECK: mmulsp.2d acc4, m0, m7
# ENC-SAME: encoding: [0x2b,0x06,0x70,0xdc]

mmulspacc.2d acc1, m7, m0
# CHECK: mmulspacc.2d acc1, m7, m0
# ENC-SAME: encoding: [0xab,0x84,0x03,0xde]

# Keep the base and stride fixed to isolate ab and mr4 in Inst[11:7].
mls.st m7, (t5), t6, A
# CHECK: mls.st m7, (t5), t6, A
# ENC-SAME: encoding: [0xab,0x03,0xff,0xa9]

mls.st m7, (t5), t6, B
# CHECK: mls.st m7, (t5), t6, B
# ENC-SAME: encoding: [0xab,0x0b,0xff,0xa9]

mls.st acc7, (t5), t6, C
# CHECK: mls.st acc7, (t5), t6, C
# ENC-SAME: encoding: [0xab,0x07,0xff,0xa9]

mss.st m0, (a0), a1, A
# CHECK: mss.st m0, (a0), a1, A
# ENC-SAME: encoding: [0x2b,0x00,0xb5,0xac]

mss.st m0, (a0), a1, B
# CHECK: mss.st m0, (a0), a1, B
# ENC-SAME: encoding: [0x2b,0x08,0xb5,0xac]

mss.st acc0, (a0), a1, C
# CHECK: mss.st acc0, (a0), a1, C
# ENC-SAME: encoding: [0x2b,0x04,0xb5,0xac]

mss.tst acc7, (a4), a5, C
# CHECK: mss.tst acc7, (a4), a5, C
# ENC-SAME: encoding: [0xab,0x07,0xf7,0xae]

mlfactor.mx m2, (a4), a5, A
# CHECK: mlfactor.mx m2, (a4), a5, A
# ENC-SAME: encoding: [0x2b,0x01,0xf7,0xd0]

mlfactor.mx m2, (a4), a5, B
# CHECK: mlfactor.mx m2, (a4), a5, B
# ENC-SAME: encoding: [0x2b,0x09,0xf7,0xd0]

mlfactor.nv m3, (a4), a5, A
# CHECK: mlfactor.nv m3, (a4), a5, A
# ENC-SAME: encoding: [0xab,0x01,0xf7,0xd4]

mlfactor.nv m3, (a4), a5, B
# CHECK: mlfactor.nv m3, (a4), a5, B
# ENC-SAME: encoding: [0xab,0x09,0xf7,0xd4]

mlsparse m7, (a4), a5, B
# CHECK: mlsparse m7, (a4), a5, B
# ENC-SAME: encoding: [0xab,0x0b,0xf7,0xda]

# Event IDs occupy Inst[27:22], with the operation in Inst[21:20].
m.inquire.0 a0
# CHECK: m.inquire.0 a0
# ENC-SAME: encoding: [0x0b,0x30,0x05,0x00]

m.arrive.63 t6
# CHECK: m.arrive.63 t6
# ENC-SAME: encoding: [0x0b,0xb0,0xdf,0x0f]

m.wfe.32 a2
# CHECK: m.wfe.32 a2
# ENC-SAME: encoding: [0x0b,0x30,0x26,0x08]

m.clear.17 a3
# CHECK: m.clear.17 a3
# ENC-SAME: encoding: [0x0b,0xb0,0x76,0x04]

# The standard CSR and fence instructions use the base RISC-V encodings.
csrrw a0, amestatus, a1
# CHECK: csrrw a0, amestatus, a1
# ENC-SAME: encoding: [0x73,0x95,0x05,0x80]

csrrs a0, meventphase, zero
# CHECK: csrrs a0, meventphase, zero
# ENC-SAME: encoding: [0x73,0x25,0x10,0x81]

csrrc a0, amestatus, a1
# CHECK: csrrc a0, amestatus, a1
# ENC-SAME: encoding: [0x73,0xb5,0x05,0x80]

csrrwi a0, mgroupmode, 2
# CHECK: csrrwi a0, mgroupmode, 2
# ENC-SAME: encoding: [0x73,0x55,0x01,0x81]

csrrsi a0, mgroupmode, 2
# CHECK: csrrsi a0, mgroupmode, 2
# ENC-SAME: encoding: [0x73,0x65,0x01,0x81]

csrrci a0, amestatus, 1
# CHECK: csrrci a0, amestatus, 1
# ENC-SAME: encoding: [0x73,0xf5,0x00,0x80]

fence rw, rw
# CHECK: fence rw, rw
# ENC-SAME: encoding: [0x0f,0x00,0x30,0x03]
