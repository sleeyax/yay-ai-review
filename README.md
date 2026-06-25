# yay-ai-review

AI-assisted security review of AUR `PKGBUILD`s for [yay](https://github.com/Jguer/yay) 13+.

After the 2026 AUR malware flood, yay 13.0 added a [Lua hook system](https://jguer.github.io/yay/lua.html)
so you can script your own safety net. `yay-ai-review` plugs into that system: right
after yay downloads a package's build recipe — but **before** anything is built — it hands
the recipe to an AI model and prints a `PASS` / `SUSPICIOUS` / `DANGEROUS` verdict, so you
get a second opinion before you hit the build prompt.

It reviews **only the build recipe** that runs code on your machine:

- the `PKGBUILD`
- any `*.install` script (these run as **root** during package install)

It does **not** download or read the upstream source code, and it never executes the
recipe — it only reads the files as text.

## How it works

The hook registers yay's `AURPreInstall` autocmd, which fires once per AUR package base
**after the PKGBUILD is fetched but before the clean/diff/edit/build steps**. At that point
nothing in the recipe has run yet. The hook calls the `yay-ai-review` script, which:

1. finds the `PKGBUILD` (+ sibling `.install` scripts) in the build directory,
2. sends them to your chosen AI backend, running **sandboxed with no tools and no network**,
3. prints the model's reasoning, and a verdict.

We deliberately **do not** use the `AURPostDownload` hook — that one fires after
`makepkg --verifysource` and would expose the downloaded upstream source. This tool only
cares about the recipe.

## Backends

Pick one in the config file:

| Backend  | CLI                                                                    | Sandbox used                                   |
| -------- | ---------------------------------------------------------------------- | ---------------------------------------------- |
| `claude` | [Claude Code](https://www.claude.com/product/claude-code) (`claude`)   | `--tools ""` (no tools, no network)            |
| `codex`  | [OpenAI Codex CLI](https://developers.openai.com/codex/cli/) (`codex`) | `--sandbox read-only --ask-for-approval never` |

## Install

Requires yay ≥ 13.0 and at least one of the `claude` or `codex` CLIs on your `PATH`.

```bash
git clone https://github.com/sleeyax/yay-ai-review
cd yay-ai-review
./install.sh
```

`install.sh` will:

- copy `yay-ai-review` to `~/.local/bin`,
- copy `yay-ai-review.lua` to `~/.config/yay/`,
- seed `~/.config/yay-ai-review/config` from `config.example` (only if missing),
- offer to add `require("yay-ai-review")` to your `~/.config/yay/init.lua`.

That `require` line is all that's needed in `init.lua` (see `init.lua.example`).

## Uninstall

```bash
./uninstall.sh
```

`uninstall.sh` reverses the install:

- removes `yay-ai-review` from `~/.local/bin`,
- removes `yay-ai-review.lua` from `~/.config/yay/`,
- removes the `require("yay-ai-review")` line (and its comment) from `~/.config/yay/init.lua`,
- offers to delete `~/.config/yay-ai-review/` (kept by default, since it holds your config).

## Configuration

All settings live in `~/.config/yay-ai-review/config` (a simple `KEY=value` file). Any value
can be overridden by a `YAY_AI_<KEY>` environment variable.

| Key          | Default     | Meaning                                          |
| ------------ | ----------- | ------------------------------------------------ |
| `BACKEND`    | `claude`    | `claude` or `codex`                              |
| `MODEL`      | per-backend | Model id (empty = default)                       |
| `MAX_BYTES`  | `60000`     | Max recipe bytes sent per package                |
| `TIMEOUT`    | `120`       | Per-package timeout, seconds                     |
| `BLOCK`      | `off`       | `off` \| `suspicious` \| `dangerous` — see below |
| `CLAUDE_BIN` | `claude`    | Path to the Claude CLI                           |
| `CODEX_BIN`  | `codex`     | Path to the Codex CLI                            |

### Advisory vs blocking

By default the review is **advisory** (`BLOCK=off`): it prints a verdict but never aborts,
leaving yay's own diff/edit/confirm prompt as the real gate — exactly like a human-in-the-loop
review. Running the review is safe in its own right: it happens before any build step, and the
recipe is only ever read as text, never executed.

But advisory mode only *informs* — it does not protect. A `DANGEROUS` verdict does not stop
the install; its entire value depends on (1) yay's interactive confirm/diff prompt still being
present and (2) you actually reading the verdict and choosing to abort there. If you install
non-interactively (e.g. `yay --noconfirm`, or with the diff/edit prompts auto-answered), that
gate is gone and advisory mode becomes a no-op — it will print a threat verdict and build
anyway. For those cases, use `BLOCK` (below).

If you want the hook to actually stop the install, set `BLOCK=dangerous` (abort on
`DANGEROUS`) or `BLOCK=suspicious` (abort on `SUSPICIOUS` or worse). yay then aborts via
`yay.abort()` before building, regardless of how prompts are answered.

If the backend is missing, errors, or times out, the tool **fails open** (reports `ERROR`,
never blocks) so it can't lock you out of installing packages.

## Standalone use

The reviewer works without yay too:

```bash
yay-ai-review /path/to/dir/with/PKGBUILD
```

Human-readable findings go to stderr; the machine-readable result (`VERDICT=…` / `ACTION=…`,
consumed by the Lua hook) goes to stdout.

## Limitations

- Only AUR packages have a PKGBUILD, so binary-repo packages are not reviewed.
- This is **advisory**, not a guarantee. AI can miss things or false-alarm. It complements,
  and does not replace, reading the build files yourself. Avoid security theater.

## License

[MIT](LICENSE)

---

Inspired by [zackpollard/paru-ai-review](https://github.com/zackpollard/paru-ai-review),
which does the same thing for [paru](https://github.com/Morganamilo/paru) via its
`FileManager` hook. `yay-ai-review` adapts the idea to yay's Lua hook system and adds an
optional Codex backend.
