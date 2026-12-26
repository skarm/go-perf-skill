# go-perf-skill

**go-performance** is an Agent Skill for diagnosing Go performance problems, comparing benchmarks and checking regressions. It covers CPU, memory, GC, concurrency, I/O and application-level load testing. The instructions and all 19 references are in English. The skill responds in the language of your request.

## Example requests

- **Review** — “Investigate the p99 regression after this Go upgrade. Separate confirmed causes from hypotheses. Leave the working tree unchanged.”
- **Optimize** — “Remove allocations from AppendKey when the caller provides enough capacity. Preserve the output and prefix. Add a benchmark, test boundary cases and compare both versions.”
- **[Audit](go-performance/references/project-audit.md)** — “Review all first-party modules. Report which packages ran directly, which ran through callers and which remain unmeasured. Rank changes by impact on the full import.”

For fixed batches, report a measured count such as `rows/op` and pass `--same-work rows/op` to the [comparison script](go-performance/scripts/compare-benchmarks.sh). This rejects mismatched work even if both versions meet a memory budget. [Try the runnable example](go-performance/references/benchmark-examples.md#check-one-case-end-to-end). Test the values separately, since equal counts alone cannot prove correctness.

For [CPU scaling](go-performance/references/benchmarking.md#verify-parallelism), replace `--cpu 1,3` with separate runs using `--cpu 1` and `--cpu 3`. Give each run its own output directory.

## Install

From the repository root, run one of the following commands. The installer uses Bash and standard macOS or Linux utilities. It downloads nothing.

- `bash install.sh` installs both user-level copies.
- `bash install.sh --shared` installs to `~/.agents/skills/go-performance/` for Codex, Kimi Code CLI and Qwen Code.
- `bash install.sh --claude` installs to `~/.claude/skills/go-performance/` for Claude Code.
- `bash install.sh --project "/path/to/repo"` installs both copies in an existing project. Add `--shared` or `--claude` to select one. Use the Git root for Kimi.
- `bash install.sh --dir "$HOME/.qwen/skills"` installs into a custom skills directory. Use this separately from `--project`.

For DeepSeek and other models, choose the directory supported by the client running the model. The installer leaves model settings and credentials alone.

To update, back up local changes and move the old skill outside the client's skills directories before reinstalling. The installer accepts identical copies and stops if an existing copy differs.

## Manual installation and chat

Copy the complete `go-performance/` directory into your client's skills folder. For clients that accept a ZIP with one skill folder, run `zip -qrX go-perf-skill.zip go-performance -x '*/.DS_Store'` from the repository root.

For chat, attach [SKILL.md](go-performance/SKILL.md), the relevant [references](go-performance/references/) and sanitized inputs. Without a terminal, use the manual comparison instructions.

## Verify

Start a new session and ask the agent to use `go-performance` to explain what it needs to compare two Go benchmarks without running commands. Explicit invocations include `/go-performance` in Claude Code and `/skill:go-performance` in Kimi Code CLI.

See the [benchmark examples](go-performance/references/benchmark-examples.md) and [comparison protocol](go-performance/references/benchmarking.md). From this repository's root, run the fixture checks without Go or the full runner suite with Go in the foreground.

```bash
bash go-performance/scripts/compare-benchmarks_test.sh --fixtures-only
bash go-performance/scripts/compare-benchmarks_test.sh
```

With Go 1.24+, `bash tests/examples.sh` compiles the examples directly from Markdown, runs their tests and benchmarks, checks the documented A/A comparison and injects one wrong intermediate result to verify that the benchmark catches it. The [agent scenarios](tests/scenarios.md) check diagnostic decisions independently of the scripts.

The comparison tool uses Bash 3.2+, standard system utilities and Go for benchmark binaries and build metadata. Benchstat, GoLand and continuous profiling are optional.
