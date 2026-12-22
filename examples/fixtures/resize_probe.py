"""Report PTY dimensions before and after one window-change signal."""
import os
import signal

window_change = {signal.SIGWINCH}
signal.pthread_sigmask(signal.SIG_BLOCK, window_change)


def report(prefix):
    size = os.get_terminal_size(0)
    print(f"{prefix} {size.lines}x{size.columns}", flush=True)


report("initial")
signal.sigwait(window_change)
report("resized")
