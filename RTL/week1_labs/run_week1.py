"""Run from any directory. Each case gets its own simulation files."""
from pathlib import Path
import subprocess
import sys

root = Path(__file__).resolve().parent
out = root / "results"

def run(name, lab, top, marker, change=None, failure=None):
    folder = out / name
    folder.mkdir(parents=True, exist_ok=True)
    source = (root / ("lab_" + lab + ".sv")).read_text(encoding="utf-8-sig")
    if change:
        old, new = change
        if source.count(old) != 1:
            raise ValueError("Check mutation site: " + old)
        source = source.replace(old, new)
    (folder / "design.sv").write_text(source, encoding="utf-8")
    cmd = ["iverilog", "-g2012", "-s", top, "-o", "sim.vvp", "design.sv"]
    if top in ("tb_tick", "tb_burst"):
        cmd.append(str(root / (top + ".sv")))
    subprocess.run(cmd, cwd=folder, check=True)
    sim = subprocess.run(["vvp","sim.vvp"], cwd=folder, stdout=subprocess.PIPE,
                         stderr=subprocess.STDOUT, text=True)
    log = sim.stdout
    (folder / "run.log").write_text(log,encoding="utf-8")
    if failure:
        ok = sim.returncode != 0 and failure in log and "FATAL:" in log
        status = "DETECTED"
    else:
        ok = sim.returncode == 0 and all(m in log for m in marker.split("|"))
        status = "MISSED" if change else "PASS"
    print(name, status if ok else "UNEXPECTED", log.strip(), sep="\n")
    return ok

cases = [("a","a","tb_a","PASS A:"), ("b","b","tb_b","PASS B1:|PASS B2:"),
         ("c","c","tb_c","PASS C:"), ("burst","a","tb_burst","PASS BURST:"),
         ("tick","c","tb_tick","PASS TICK:")]
if "--demo" in sys.argv:
    late = ("full <= (wg_next ==", "full <= (wg ==")
    early = ("count==3'd7", "count==3'd6")
    cases += [("late_old","a","tb_a","PASS A:",late),
              ("late_new","a","tb_burst","",late,"FULL_LATE"),
              ("early_old","c","tb_c","PASS C:",early),
              ("early_new","c","tb_tick","",early,"TICK_PHASE")]
results = [run(*case) for case in cases]
print("Expected outcomes: %d/%d" % (sum(results),len(results)))
sys.exit(0 if all(results) else 1)
