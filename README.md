<p align="center">
  <img src="www/favicon.svg" width="90" height="90" alt="zline logo" />
</p>

<h1 align="center">zline</h1>

<p align="center">
  <b>Fast, modern, and flexible pure-Zsh prompt engine.</b><br>
  Sub-millisecond synchronous rendering, zero subshell forks, Base16 palette harmony, and declarative array configuration.
</p>

<p align="center">
  <a href="https://github.com/casonadams/zline/actions/workflows/ci.yml"><img src="https://github.com/casonadams/zline/actions/workflows/ci.yml/badge.svg" alt="CI Status" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="License: MIT" /></a>
  <img src="https://img.shields.io/badge/zsh-5.8%2B-blueviolet.svg" alt="Zsh 5.8+" />
  <img src="https://img.shields.io/badge/render-%3C%201ms-success.svg" alt="Sub-millisecond render" />
  <img src="https://img.shields.io/badge/subshells-0-brightgreen.svg" alt="Zero subshells" />
</p>

---

## Highlights

- ⚡ **Sub-Millisecond Rendering**: A prompt renders in under **1 ms** (typically 0.6–0.7 ms) with **0 subshell forks** on the critical path.
- 📦 **100% Pure Zsh**: Zero compiled C++ daemons or binary downloads. Runs anywhere Zsh 5.8+ is installed (macOS, Linux, BSDs, Alpine/musl, Termux).
- 🧩 **Declarative Array Syntax**: Configure with concise, composable Zsh arrays instead of long lists of global variables.
- 🎨 **Base16 / Term16 Palette First**: Standardizes on ANSI 0–15 colors, adapting harmoniously to any terminal theme (Catppuccin, Tokyo Night, Gruvbox, Nord, Dracula).
- 📁 **Smart Path Shortening**: Intermediate directory shortening (`~/s/g/c/zline`), tail shortening (`--last 2`), path aliases, project root anchoring, and custom formatters.
- 🌿 **Two-Phase Git Status**: Synchronous branch detection in **0.07 ms** + non-blocking background worker with granular per-state icons (`--staged-icon`, `--ahead-icon`).
- 🛠️ **58 Built-In Segments**: Rich ecosystem covering cloud (AWS, GCP, Azure, K8s, Terraform, Docker, Helm, Pulumi), runtimes (Node, Bun, Deno, Rust, Go, Python, Ruby, PHP, Java, .NET, Lua, Zig, Elixir, Crystal, Haskell, Scala, Kotlin, Swift, Dart, Julia, OCaml, Clojure, Erlang, Perl, R, Solidity), build tools (CMake, Meson, Bazel), version control (Git, Jujutsu / jj), environments (Mise, Nix, Direnv, OS/Distro, Containers, Shell Depth), text badges (`text`), modal editing (Vi-Mode), system metrics (RAM, Load, Battery), and universal `.tool-versions` detection.
- 🧼 **Transient Prompt**: Automatically collapses multi-line prompts down to a minimal `❯` symbol on Enter, keeping your terminal scrollback pristine.
- 📐 **Responsive Layout**: Re-renders on terminal resize and shrinks in stages on narrow terminals (shorter paths, truncated branches, then dropping low-priority segments). Right prompt placement honors `ZLE_RPROMPT_INDENT`; cached git details stay visible while a background refresh runs.
- 🌐 **Modern Terminal Protocols**: Native OSC 133 semantic shell integration, OSC 7 directory inheritance, OSC 8 hyperlinks, and OSC 777 / OSC 9 long-command desktop notifications.

---

## Quickstart

### 1. With [zload](https://github.com/casonadams/zload) (Recommended)

```zsh
# In ~/.zshrc
plugins=(
  casonadams/zline
)
zload "${plugins[@]}"

zline preset lean --transient
zline init
```

### 2. Manual Installation

```zsh
git clone https://github.com/casonadams/zline.git ~/.zline
```

Add to your `~/.zshrc`:

```zsh
source ~/.zline/zline.zsh

zline preset lean --transient

zline_left=(
  'dir --shorten 1 --alias github.com=gith --anchor git'
  'git --clean 2 --dirty 3'
  newline
  prompt_char
)

zline_right=(
  'status --hide-zero'
  'exec_time --min 2'
)

zline init
```

---

## Visual Presets

`zline` standardizes on Base16 / Term16 ANSI colors (0–15), so every preset automatically adapts to your terminal's active color scheme (Catppuccin, Tokyo Night, Gruvbox, Nord, Solarized, Dracula) with no manual adjustments.

| Preset | Description | Command |
| :--- | :--- | :--- |
| **Classic** | Uniform grey blocks with thin separators and a `╭─` / `╰─` frame, like p10k classic | `zline preset classic` |
| **Lean** | Flat, space-separated layout; the prompt character turns red on failure, like p10k lean | `zline preset lean` |
| **Rainbow** | Per-segment colored blocks in a `╭─` / `╰─` frame, like p10k rainbow | `zline preset rainbow` |
| **Pure** | Minimalist two-line prompt without icons, like p10k pure | `zline preset pure` |

All presets print a blank line before every prompt except the first (`--no-add-newline` disables it), and `--one-line` folds any preset onto a single line (`zline preset rainbow --one-line`). See [Migrating from p10k](docs/migrating-from-p10k.md#default-profile-alignment) for the exact segment mapping.

List all presets with `zline preset list` or inspect preset code with `zline preset show <name>`.

---

## Performance Benchmarks

Measured on macOS (Apple Silicon arm64, Zsh 5.9). Numbers vary a little with machine load:

```
============================================================
              zline Performance Benchmarks                  
============================================================

Benchmark                        Iterations       Per Op     Target   Status
-------------------------------- ---------- ------------ ---------- --------
Sync Prompt Render (Classic)           1000      0.71 ms  < 2.50 ms PASS
Sync Prompt Render (Lean)              1000      0.62 ms  < 2.00 ms PASS
Directory Shortening & Anchor          1000      0.11 ms  < 0.40 ms PASS
Synchronous Git HEAD Reader            1000     0.072 ms  < 0.40 ms PASS
============================================================
ALL BENCHMARKS PASSED!
```

Measure time to the first visible prompt in an interactive PTY with `zline bench --startup`.
It compares plain Zsh with the lean preset, with and without the Git segment (requires Python 3 and Git).
The first prompt can show the branch without waiting for Git worker setup or a full status scan.
On shell startup, zline renders at the first prompt and loads only enabled optional features.

Run benchmarks locally:
```zsh
zsh benchmark/bench.zsh
```

Compare against Powerlevel10k (set `P10K_DIR` to a checkout, or clone to `~/powerlevel10k`):
```zsh
zsh benchmark/compare.zsh        # per-prompt render cost
zsh benchmark/git_latency.zsh    # git status latency on a large repo
```

Background git status latency (synthetic repo, Apple Silicon). Both backends run off the render path; this is how long the git segment takes to update:

| Tracked files | zline worker (`git status`) | gitstatusd (p10k) |
| ---: | ---: | ---: |
| 30,000 | 69 ms | 34 ms |
| 100,000 | 165 ms | 92 ms |

gitstatusd is roughly 2x faster on large repos. zline trades that for zero compiled dependencies; the render itself never waits on it.

Run quality linting and specification verification gates:
```zsh
./scripts/lint
zsh test/verify_all.zsh
```

---

## Documentation

- [Configuration Syntax](docs/syntax.md)
- [Built-in Segments Reference](docs/segments.md)
- [Styling & Base16 Colors](docs/styling-and-colors.md)
- [Event Hooks & Extensibility](docs/hooks-and-extensibility.md)
- [Migrating from Powerlevel10k](docs/migrating-from-p10k.md)
- [Unix Manual Page](man/man1/zline.1) (`man zline`)

Web Documentation: [https://casonadams.github.io/zline/](https://casonadams.github.io/zline/)

---

## License

MIT © [Cason Adams](https://github.com/casonadams)
