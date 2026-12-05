"""Run the simulators in this folder against the programs in ../turtle, ../bin and the rest.

    pip install lupa
    python sim/run.py                    every simulator, then a summary
    python sim/run.py farm_clone ...     just these (".lua" optional)
    python sim/run.py --fuel-limit N ... a turtle's tank of N fuel (default
                                         100000, an advanced turtle's)
    python sim/run.py --check            syntax-check the programs only (and
                                         that help/ and turtle/tl/index.txt are
                                         made from them, every public function of
                                         turtlelib has a comment)

On a ComputerCraft computer, use sim/runsim.lua instead (sim/watchsim.lua
plays one out on a monitor).

Each simulator is a Lua script that sets a scenario up in one of the mock
worlds in lib/ (farmworld, mineworld, composter: the CC:Tweaked APIs the
program needs, around a small block world), runs the real program and
prints what happened.  It gets the repo root as its argument (`local PROJ
= ...`).  Each one runs in its own process so a hang only costs that one
simulator.
"""
import glob
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
TIMEOUT = 300   # seconds per simulator


def lua():
    try:
        from lupa import LuaRuntime
    except ImportError:
        sys.exit("needs lupa: pip install lupa")
    return LuaRuntime()


# The wall clock, pinned so two runs print the same: os.time() starts at
# 2026-01-01 00:00:00 UTC and steps a second each time it is asked (a loop
# waiting for a time still ends), and os.date with no time uses it; and
# math.random seeded the same.
CLOCK = """
local start, ticks, time, date = 1767225600, 0, os.time, os.date
os.time = function(t) if t ~= nil then return time(t) end; ticks = ticks + 1; return start + ticks end
os.date = function(f, t) return date(f, t == nil and os.time() or t) end
math.randomseed(1)
"""


def run_one(path):
    src = open(path, encoding="utf-8").read()
    rt = lua()
    rt.execute(CLOCK)
    limit = os.environ.get("SIM_FUEL_LIMIT")
    if limit:
        rt.execute("SIM_FUEL_LIMIT = %d" % int(limit))
    runner = rt.eval("function(src, name, root) return assert(load(src, '@' .. name))(root) end")
    runner(src, os.path.basename(path), ROOT.replace("\\", "/"))


def check():
    """Syntax, CC's limit of 200 locals in scope (see locals.py), and
    libraries hidden by locals of the same name (see shadow.py)."""
    import locals as cclocals
    import shadow
    load = lua().eval("function(s, n) local f, e = load(s, '@' .. n); return e end")
    bad = 0
    dirs = ["bin", "lib", os.path.join("lib", "ircscripts"), "turtle", os.path.join("turtle", "tl"), "pc", "deploy", "sim",
            os.path.join("sim", "lib")]
    for path in sorted(sum((glob.glob(os.path.join(ROOT, d, "*.lua")) for d in dirs), [])):
        src = open(path, encoding="utf-8").read()
        name = os.path.relpath(path, ROOT)
        err = load(src, name)
        if not err:
            most, line = cclocals.peak(src)
            if most > cclocals.LIMIT:
                err = "%s:%d: %d locals in scope; CC's Lua allows %d, counting enclosing functions'" % (
                    name, line, most, cclocals.LIMIT)
            elif most > cclocals.LIMIT - 15:
                print("warn %s:%d: %d locals in scope, close to CC's %d" % (name, line, most, cclocals.LIMIT))
        if not err:
            hidden = shadow.check(src)
            if hidden:
                err = "; ".join("%s:%d: %s.x used where a local %s hides the library" % (name, n, lib, lib)
                                for n, lib in hidden)
        print(("FAIL " + err) if err else ("ok   " + name))
        bad += err is not None
    import mkhelp
    stale = mkhelp.main(["--check"])
    print(("FAIL help/ out of date (python sim/mkhelp.py): " + " ".join(stale)) if stale else "ok   help/")
    # turtlelib's reference and the index claude reads are made from the comments above its functions
    comments = mkhelp.undocumented()
    for problem in comments:
        print("FAIL " + problem)
    print("ok   turtlelib comments" if not comments else "FAIL turtlelib comments: %d to fix" % len(comments))
    # the mod's ROM is a data pack: a path there is a ResourceLocation's, a-z 0-9 / . _ - (no capitals)
    import re
    unnamed = []
    for d in ["bin", "lib", "turtle", "pc", "help", "deploy"]:
        for dirpath, _, names in os.walk(os.path.join(ROOT, d)):
            for n in names:
                rel = os.path.relpath(os.path.join(dirpath, n), ROOT).replace("\\", "/")
                if not re.fullmatch(r"[a-z0-9/._-]+", rel):
                    unnamed.append(rel)
    print(("FAIL names the mod's ROM can't carry (a-z 0-9 / . _ - only): " + " ".join(unnamed)) if unnamed else "ok   ROM names")
    bad += len(unnamed)
    import vendor
    copies = vendor.main(["--check"])
    print(("FAIL vendored copies out of date (python sim/vendor.py): " + " ".join(copies)) if copies else "ok   vendor/")
    return 1 if bad or stale or comments or copies else 0


def main(args):
    if args[:1] == ["--fuel-limit"] and len(args) > 1:
        os.environ["SIM_FUEL_LIMIT"] = str(int(args[1]))   # (the simulators' processes inherit it)
        args = args[2:]
    if args[:1] == ["--one"]:
        run_one(args[1])
        return 0
    if args[:1] == ["--check"]:
        return check()
    if args:
        paths = [os.path.join(HERE, a if a.endswith(".lua") else a + ".lua") for a in args]
    else:
        paths = sorted(p for p in glob.glob(os.path.join(HERE, "*.lua"))
                       if os.path.basename(p) not in ("runsim.lua", "watchsim.lua"))
    results = []
    for path in paths:
        name = os.path.basename(path)[:-4]
        print("#" * 8, name)
        sys.stdout.flush()
        try:
            p = subprocess.run([sys.executable, __file__, "--one", path], timeout=TIMEOUT,
                               stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
                               errors="replace")   # (a sim may print bytes that aren't text)
            out = p.stdout
            status = "ERROR" if p.returncode != 0 or "   ERROR:" in out else "ok"
        except subprocess.TimeoutExpired as e:
            out = e.stdout.decode(errors="replace") if isinstance(e.stdout, bytes) else (e.stdout or "")
            status = "TIMEOUT"
        print(out, end="" if out.endswith("\n") else "\n")
        results.append((name, status))
    if len(results) > 1:
        print("#" * 8, "summary")
        for name, status in results:
            print("%-8s %s" % (status, name))
    return 0 if all(s == "ok" for _, s in results) else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
