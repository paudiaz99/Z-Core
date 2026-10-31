#!/usr/bin/env python3
import argparse
from pathlib import Path
import struct
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
p = argparse.ArgumentParser(description='Run demand-miss and CSR rollover checks on the actual core RTL.')
p.add_argument('--cross', default='riscv32-unknown-elf-')
a = p.parse_args()
with tempfile.TemporaryDirectory(prefix='zcore-dcache-counter-') as directory:
    out = Path(directory)
    elf = out / 'counter.elf'
    subprocess.run([a.cross+'gcc', '-march=rv32im_zicsr', '-mabi=ilp32', '-nostdlib',
                    '-nostartfiles', '-T', str(ROOT/'tb/dcache-counter.ld'),
                    '-o', str(elf), str(ROOT/'tb/dcache-counter.S')], check=True)
    data = elf.read_bytes()
    phoff = struct.unpack_from('<I', data, 28)[0]
    phsize, count = struct.unpack_from('<HH', data, 42)
    memory = bytearray(16384)
    for i in range(count):
        kind, offset, address, _, size, _, _, _ = struct.unpack_from('<8I', data, phoff+i*phsize)
        if kind == 1:
            if address+size > len(memory):
                raise SystemExit('Test program exceeds fixture RAM')
            memory[address:address+size] = data[offset:offset+size]
    hexfile = out/'counter.hex'
    hexfile.write_text(''.join(f'{word[0]:08x}\n' for word in struct.iter_unpack('<I', memory)))
    sources = [str(ROOT/'rtl'/name) for name in (ROOT/'rtl/flist.vc').read_text().split()]
    exe = out/'counter.vvp'
    subprocess.run(['iverilog', '-g2012', '-I', str(ROOT), '-I', str(ROOT/'rtl'),
                    '-s', 'z_core_counter_tb', '-o', str(exe), *sources,
                    str(ROOT/'tb/z_core_counter_tb.sv')], cwd=ROOT, check=True)
    subprocess.run(['vvp', str(exe), '+counter_hex='+str(hexfile)], cwd=out, check=True, timeout=180)
