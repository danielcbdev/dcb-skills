# Git Bash installer signal investigation

## Setup

GitHub Actions `windows-latest`, Git Bash, Bats 1.11.0 and `DCB_SH=bash`. The temporary debug branch copied the installer to a test directory and instrumented only that copy using `sed`. It logged process IDs, `/proc/<pid>/winpid`, trap activity, pending signals and the stub's exit status. The initial run was 50950806907; the follow-up was 50950912617.

| Hypothesis | Evidence | Assessment |
|---|---|---|
| H1: the stub's parent is not the installer MSYS PID | Run 50950806907: installer `pid=1299`, `winpid=3612`; stub `ppid=1299`, parent `winpid=3612`. | Not observed in this run. |
| H2: the shell delays a pending trap until a later builtin | The stub logged `kill_parent_status=0`; the installer logged `trap INT ... pending-before=0` before the next shielded `mv`, then `resume ... pending=130`. | The trap ran before the next child; the trace does not establish the exact instant the child exited. |
| H3: an ignored signal is not inherited across `exec` | The shielded executable stub logged `survived_self_INT status=0`, and its real `mv` returned 0. | The stub inherited ignored SIGINT. This does not independently prove how a signal delivered during the real `mv` behaves. |
| H4: Bats reports a different status for a trap's `exit 130` | `BATS TRAP STATUS: 130`; the instrumented installer also reported `INSTALL STATUS: 130`. | Not observed in this run. |

## Conclusion

The follow-up run executed all seven installer signal cases in the foreground on Git Bash: all seven passed without skips. The Windows CI suite runs Bats shards as background jobs, which inherit ignored SIGINT; the existing detection helper correctly skips signal cases in that situation. No MSYS signal defect was established. The CI additionally runs those cases in the foreground on Windows, while the background shards retain the ignored-SIGINT skip. Other causes remain possible for environments unlike this runner.
