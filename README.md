# go-perf-skill

**go-performance** is an Agent Skill for diagnosing Go performance problems, comparing benchmarks and checking regressions. It covers CPU, memory, GC, concurrency, I/O and application-level load testing. The instructions and all 19 references are in English. The skill responds in the language of your request.

For a [project-wide audit](go-performance/references/project-audit.md), track which packages were measured and separate isolated benchmarks, concurrent runs and end-to-end traffic.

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

See the [benchmark examples](go-performance/references/benchmark-examples.md) for Go 1.24+ and the [comparison protocol](go-performance/references/benchmarking.md). From this repository's root, run the fixture checks without Go or the full suite with Go in the foreground.

```bash
bash go-performance/scripts/compare-benchmarks_test.sh --fixtures-only
bash go-performance/scripts/compare-benchmarks_test.sh
```

The comparison tool uses Bash 3.2+, standard system utilities and Go for benchmark binaries and build metadata. Benchstat, GoLand and continuous profiling are optional.
