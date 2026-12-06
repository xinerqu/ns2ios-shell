"""steps.log must carry a run's failure, not stop at the last step line.

FINAL FANTASY RESONANCE, 2026-12-06: the pack stopped on a FileNotFoundError and steps.log ended at
"[18:21:18] v65536: taking the shader code archives out of 1 pak(s)" with nothing after it, so the reason existed only
in a window that had already been closed. Two ways a run ends badly, both now logged: die(), and any exception that
escapes main().
"""
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
PACKER = REPO / 'scripts' / 'nxn_pack.py'

# Both probes import the script (its imports are side-effect free) and then only use the logging helpers, so neither
# one needs a game, a shell or a key file.
PROBE = r'''
import importlib.util, sys
spec = importlib.util.spec_from_file_location('nxn', r'%s')
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
m.keep_steps(r'%s')
m.say('taking the shader code archives out of 1 pak(s)')
%s
'''


class FailureLandsInTheLog(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix='stepslog-'))
        self.log = self.tmp / 'steps.log'

    def tearDown(self):
        import shutil
        shutil.rmtree(self.tmp, ignore_errors=True)

    def run_probe(self, tail):
        script = PROBE % (PACKER, self.log, tail)
        r = subprocess.run([sys.executable, '-c', script], capture_output=True, text=True,
                           encoding='utf-8', errors='replace')
        return r, self.log.read_text(encoding='utf-8')

    def test_die_writes_its_reason(self):
        r, log = self.run_probe('m.die("its shaders are Oodle-compressed")')
        self.assertEqual(r.returncode, 1)
        # sys.exit's message goes to stderr (the window merges both into one box, an exit code is all it says after).
        self.assertIn('[x] its shaders are Oodle-compressed', r.stderr)
        self.assertIn('taking the shader code archives out of 1 pak(s)', log)
        self.assertIn('die: its shaders are Oodle-compressed', log)

    def test_an_exception_writes_its_traceback(self):
        r, log = self.run_probe('m.sys.excepthook = m._failures_to_the_log\nraise FileNotFoundError(r"FFRS-Switch.ucas")')
        self.assertEqual(r.returncode, 1)
        self.assertIn('FileNotFoundError', r.stderr)          # the console keeps its traceback
        self.assertIn('the run stopped with an exception', log)
        self.assertIn('FileNotFoundError', log)               # ... and the log has it too
        self.assertIn('FFRS-Switch.ucas', log)

    def test_a_run_that_succeeds_says_nothing_extra(self):
        r, log = self.run_probe('pass')
        self.assertEqual(r.returncode, 0)
        self.assertEqual(log.count('\n'), 1)
        self.assertNotIn('exception', log)
        self.assertNotIn('die:', log)


if __name__ == '__main__':
    unittest.main()
