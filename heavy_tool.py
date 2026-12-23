"""heavy_tool: makes the small Python tools join the Mac's one queue by themselves (23 Dec 2026; ~/scripts/heavy).

One night about 750 of them (checking buildings, finishing film frames, 1 to 4 GB each) started whenever they liked, and that was behind nearly every big spill
to the disk. A line in each script doesn't work, because sessions write new scripts every day. So the Python setups those projects use run this file at every start
(a one-line `heavy_tool.pth` in their site-packages; `heavy_tool.py --install VENV...` puts it there, `--remove` takes it away).

  first run   the script just runs, and what it used is written down when it ends (~/.heavy/tools.json), if that was BIG or more
  after that  a script known to be BIG takes a turn in the small tools' lane before it loads anything; the turn ends when the script ends
  always      the picture model (mflux), as an "ai" job
  never       for anything small, for a script that already runs inside a turn, or when the queue is broken: then it simply starts
HEAVY_TURN=1 in front of a command skips it."""
BIG = .8                                                                     # GB

def main():
    import os, sys
    if os.environ.get('HEAVY_TURN') or not hasattr(sys, 'orig_argv') or hasattr(sys, '_heavy_tool'): return   # (some setups read the .pth twice)
    sys._heavy_tool = True
    d = os.environ.get('HEAVY_DIR') or os.path.expanduser('~/.heavy'); a = sys.orig_argv[1:]
    while a and a[0].startswith('-'):                                        # python's own options, up to the script's name
        if a[0] in ('-c', '-m') or a[0].startswith('-c'): return
        a = a[2:] if a[0] in ('-X', '-W') else a[1:]
    ai = bool(a) and 'mflux-generate' in os.path.basename(a[0])                # the picture model (CREED's concept pictures): about 10 GB, always asks
    if not a or not (ai or a[0].endswith('.py')) or not os.path.isdir(d): return
    path = os.path.realpath(a[0]); home = os.path.expanduser('~') + '/'; p = path.replace(home, '').split('/')
    if path == os.path.realpath(home + 'scripts/heavy_tool.py'): return
    key = f'{p[0] if path.startswith(home) else "tmp"} {"/".join(p[-2:])}'   # "dad-60-film s08/finish.py"
    import atexit, json
    f = d + '/tools.json'
    try: known = json.load(open(f)).get(key)
    except Exception: known = None
    if ai or known and max(known) >= BIG:
        import subprocess
        os.environ['HEAVY_TURN'] = '1'                                       # its own helpers go along with it
        subprocess.run([os.environ.get('HEAVY') or home + 'scripts/heavy', 'take', '--kind', 'ai' if ai else 'tool', '--key', key, *(['--gb', str(max(known))] if known else []), '--pid', str(os.getpid())], stdin=subprocess.DEVNULL)
    me = os.getpid()
    def note():
        import fcntl, resource
        gb = round(resource.getrusage(resource.RUSAGE_SELF).ru_maxrss / 1e9, 1)
        if os.getpid() != me or gb < BIG and not known: return
        with open(f + '.lock', 'a') as l:
            fcntl.flock(l, fcntl.LOCK_EX)
            try: all = json.load(open(f))
            except Exception: all = {}
            all[key] = (all.get(key, []) + [gb])[-5:]; open(f + '.new', 'w').write(json.dumps(all, indent=1)); os.replace(f + '.new', f)
    atexit.register(note)

def setup(argv):
    import glob, os, sys
    line = "import os; p = os.path.expanduser('~/scripts/heavy_tool.py'); os.path.exists(p) and exec(compile(open(p).read(), p, 'exec'), {'__name__': 'heavy_tool'})\n"
    for v in argv[1:]:
        for s in glob.glob(os.path.join(os.path.expanduser(v), 'lib/python3*/site-packages')):
            f = s + '/heavy_tool.pth'
            if argv[0] == '--install': open(f, 'w').write(line)
            elif os.path.exists(f): os.remove(f)
            print(argv[0][2:], f)
    if len(argv) < 2: sys.exit(__doc__)

if __name__ == '__main__':
    import sys
    setup(sys.argv[1:])
else:
    try: main()
    except Exception: pass                                                   # never in the way of the work
