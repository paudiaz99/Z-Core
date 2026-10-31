import argparse
from pathlib import Path
import re
import shutil
import struct
import subprocess
import tempfile


def main():
    root = Path(__file__).resolve().parents[1]
    parser = argparse.ArgumentParser(description="Replay D_DoomMain through sprite initialization on Z-Core RTL")
    parser.add_argument("--elf", type=Path, default=root / "software/doom_riscv/src/riscv/doom-zcore.elf")
    parser.add_argument("--wad", type=Path, default=root / "software/doom_riscv/doom1.wad")
    parser.add_argument("--prefix", default="/opt/riscv/bin/riscv32-unknown-elf-")
    parser.add_argument("--latency", type=int, default=6)
    parser.add_argument("--simulator", choices=["iverilog", "verilator"], default="iverilog")
    parser.add_argument("--verilator", default="verilator")
    parser.add_argument("--timeout", type=int, default=3600)
    parser.add_argument("--prepare-only", action="store_true")
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    out = args.output or Path(tempfile.mkdtemp(prefix="doom-replay-"))
    out = out.resolve()
    out.mkdir(parents=True, exist_ok=True)
    elf = args.elf.resolve()
    symbols = {}
    for line in subprocess.check_output([args.prefix + "nm", "-n", str(elf)], text=True).splitlines():
        fields = line.split()
        if len(fields) == 3:
            symbols[fields[2]] = int(fields[0], 16)
    disasm = subprocess.check_output([args.prefix + "objdump", "-d", "--disassemble=R_InitSpriteDefs", str(elf)], text=True)
    returns = re.findall(r"^\s*([0-9a-f]+):\s+00008067\s+ret\s*$", disasm, re.M)
    if not returns:
        raise RuntimeError("Cannot locate R_InitSpriteDefs return")
    subprocess.run([args.prefix + "objcopy", "-O", "binary", str(elf), str(out / "elf.bin")], check=True)
    binary = (out / "elf.bin").read_bytes()
    wad = args.wad.read_bytes()
    if wad[:4] != b"IWAD":
        raise RuntimeError("Expected an IWAD")
    def write_hex(name, data):
        data += bytes(-len(data) % 4)
        (out / name).write_text("".join(f"{word[0]:08x}\n" for word in struct.iter_unpack("<I", data)))
    write_hex("ram.hex", binary)
    write_hex("wad.hex", wad)
    (out / "boot.S").write_text(f""".section .text
.global _start
_start:
li sp, {symbols['__stacktop']}
li t0, {symbols['D_DoomMain']}
jalr ra, t0, 0
1: j 1b
""")
    subprocess.run([args.prefix + "gcc", "-march=rv32im_zicsr", "-mabi=ilp32", "-nostdlib", "-Wl,-Ttext=0", "-o", str(out / "boot.elf"), str(out / "boot.S")], check=True)
    subprocess.run([args.prefix + "objcopy", "-O", "binary", str(out / "boot.elf"), str(out / "boot.bin")], check=True)
    write_hex("boot.hex", (out / "boot.bin").read_bytes())
    (out / "doom_replay_symbols.vh").write_text(
        f"localparam ERROR_PC=32'h{symbols['I_Error']:08x};\n"
        f"localparam SPRITE_RETURN_PC=32'h{int(returns[0], 16):08x};\n"
        f"localparam WAD_BYTES={len(wad)}, WAD_WORDS={(len(wad)+3)//4};\n"
    )
    sources = [str(root / "rtl" / name) for name in (root / "rtl/flist.vc").read_text().splitlines() if name.strip()]
    if args.simulator == "verilator":
        top = "z_core_doom_axi_replay"
        with (out / "build.log").open("w") as log:
            subprocess.run([args.verilator, "--cc", "-Wno-fatal", "--unroll-count", "8192", "--unroll-stmts", "1000000", "--top-module", top,
                            "-I" + str(root), "-I" + str(root / "rtl"), "-I" + str(out),
                            *sources, str(root / "tb" / (top + ".v")), "--Mdir", str(out / "obj_dir"),
                            "--exe", str(root / "tb/doom_axi_replay.cpp")], stdout=log, stderr=subprocess.STDOUT, check=True)
            subprocess.run(["make", "-C", str(out / "obj_dir"), "-f", "V" + top + ".mk", "-j2"], stdout=log, stderr=subprocess.STDOUT, check=True)
        command = [str(out / "obj_dir" / ("V" + top)), str(args.latency)]
    else:
        shutil.copyfile(root / "tb/z_core_doom_replay_tb.sv", out / "replay.sv")
        subprocess.run(["iverilog", "-g2012", "-I", str(root), "-I", str(root / "rtl"), "-I", str(out), "-s", "z_core_doom_replay_tb", "-o", str(out / "replay.vvp"), *sources, str(out / "replay.sv")], check=True)
        command = ["vvp", str(out / "replay.vvp"), f"+latency={args.latency}"]
    print(f"Replay artifacts: {out}", flush=True)
    if not args.prepare_only:
        subprocess.run(command, cwd=out, timeout=args.timeout, check=True)


if __name__ == "__main__":
    main()
