import errno
import os
from pathlib import Path
import pty
import select
import signal
import statistics
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parent.parent
MARKER = b"ZLINE_BENCH_READY"
RC = """
if [[ "$ZLINE_BENCH_CASE" == baseline ]]; then
  PROMPT='ZLINE_BENCH_READY '
  RPROMPT=''
else
  source "$ZLINE_BENCH_ROOT/zline.zsh"
  zline preset lean --no-osc --no-title --ascii
  zline_left[-1]='prompt_char --symbol ZLINE_BENCH_READY --root ZLINE_BENCH_READY'
  if [[ "$ZLINE_BENCH_CASE" == no-git ]]; then
    zline_left=( "${(@)zline_left:#git *}" )
  fi
  zline init
fi
"""


def measure(repo, scenario):
    env = dict(os.environ, ZDOTDIR=str(repo), TERM="xterm-256color",
               ZLINE_BENCH_ROOT=str(ROOT), ZLINE_BENCH_CASE=scenario)
    start = time.monotonic()
    pid, fd = pty.fork()
    if not pid:
        os.chdir(repo)
        os.execvpe("zsh", ["zsh", "-i"], env)
    try:
        output = b""
        while MARKER not in output:
            remaining = start + 5 - time.monotonic()
            if remaining <= 0 or not select.select([fd], [], [], remaining)[0]:
                raise RuntimeError(f"No first prompt for {scenario}: {output!r}")
            chunk = os.read(fd, 4096)
            if not chunk:
                raise RuntimeError(f"Shell exited before first prompt: {output!r}")
            output += chunk
        elapsed = (time.monotonic() - start) * 1000
        os.write(fd, b"exit\n")
        deadline = time.monotonic() + 5
        while True:
            remaining = deadline - time.monotonic()
            if remaining <= 0 or not select.select([fd], [], [], remaining)[0]:
                raise RuntimeError(f"Shell did not exit for {scenario}")
            try:
                if not os.read(fd, 4096):
                    break
            except OSError as exc:
                if exc.errno != errno.EIO:
                    raise
                break
        return elapsed
    finally:
        os.close(fd)
        try:
            os.kill(pid, signal.SIGHUP)
        except ProcessLookupError:
            pass
        os.waitpid(pid, 0)


def main():
    runs = int(sys.argv[1]) if len(sys.argv) > 1 else 30
    if runs < 1:
        sys.exit("startup benchmark requires a positive iteration count")
    scenarios = {
        "baseline": "Interactive zsh baseline",
        "no-git": "zline lean without Git segment",
        "git": "zline lean with Git segment",
    }
    with tempfile.TemporaryDirectory(prefix="zline-startup.") as tmp:
        repo = Path(tmp)
        subprocess.run(["git", "init", "-q", tmp], check=True)
        (repo / ".zshenv").write_text("unsetopt GLOBAL_RCS\n")
        (repo / ".zshrc").write_text(RC)
        samples = {scenario: [] for scenario in scenarios}
        for _ in range(runs):
            for scenario in scenarios:
                samples[scenario].append(measure(repo, scenario))
    print(f"{'Time to first prompt':36} {'Runs':>6} {'Median':>10} {'Min':>10} {'Max':>10}")
    for scenario, name in scenarios.items():
        times = samples[scenario]
        print(f"{name:36} {runs:6} {statistics.median(times):7.2f} ms"
              f" {min(times):7.2f} ms {max(times):7.2f} ms")


if __name__ == "__main__":
    main()
