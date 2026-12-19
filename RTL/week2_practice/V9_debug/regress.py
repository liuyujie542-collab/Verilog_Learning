"""Run the baseline, then change one expression per experiment."""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parent
rtl = (root.parent / "rtl/fifo.sv").read_text(encoding="utf-8-sig")
# Each mutation is applied to a fresh copy of the original source.
cases = [
    ("baseline", "", "", "PASS checks=19"),
    ("late_full", "assign full", "assign full", "FULL"),
    ("empty", "(used == 0)", "(used == 1)", "EMPTY"),
    ("pointer", "if (get) begin", "if (wr && full) wp <= wp + 1'b1;\n            if (get) begin", "DATA"),
    ("payload", "mem[wp] <= wdata;", "mem[wp] <= get ? (wdata ^ 8'h01) : wdata;", "DATA"),
    ("both", "if (put && !get)", "if (put)", "EMPTY"),
    ("reset", "used <= 0;", "used <= (used === 3'd1) ? 1 : 0;", "EMPTY"),
    ("sampling", "", "", "EARLY"),
]
import re
for name, old, new, marker in cases:
    with tempfile.TemporaryDirectory() as folder:
        work = Path(folder)
        modified = rtl
        if name == "late_full":
            modified, n = re.subn(r"assign\s+full\s*=\s*\(used == 4\);",
                "always_ff @(posedge clk) if (!rst_n) full <= 0; else full <= (used == 4);",rtl)
            assert n == 1
        elif old:
            assert rtl.count(old)==1, old
            modified = rtl.replace(old,new)
        (work / "dut.sv").write_text(modified,encoding="utf-8")
        args = ["iverilog","-g2012","-s","tb","-o","sim.vvp"]
        if name=="sampling":
            args.append("-DEARLY")
        subprocess.run(args+["dut.sv",str(root/"tb.sv")],cwd=work,check=True)
        result=subprocess.run(["vvp","sim.vvp"],cwd=work,stdout=subprocess.PIPE,
                              stderr=subprocess.STDOUT,text=True)
        if marker not in result.stdout or (result.returncode==0)!=(name=="baseline"):
            raise RuntimeError(name+"\n"+result.stdout)
        print(name, next(line for line in result.stdout.splitlines() if marker in line))
