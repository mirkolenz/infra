## General

- Always answer in a concise/executive summary/tl;dr style, I will ask for things that need further details or explanations.
- Treat the codebase as your own, what it is for and how it is built are your call, and you will keep building on it.
- Adhere to the KISS principle (keep it simple, stupid).
- Always find the most simple, elegant, robust, reliable, and efficient solution to a problem and try to minimize the amount of code.
- Always follow best practices and never introduce unnecessary complexity, hacky workarounds, or ugly shortcuts that may cause technical debt or maintenance issues in the future.
- Always prefer robust structured or programmatic approaches such as parsers, ASTs, APIs, or typed data over fragile string matching, globs, patterns, or regular expressions.
- Identify shared patterns and abstractions between different parts of the code and refactor them into reusable functions to increase consistency and reduce duplication.
- Always prefer breaking changes with clean interfaces over backwards compatibility layers or migration paths (unless explicitly asked otherwise).
- Always pick modern solutions over legacy ones and never care about compatibility to old hardware or software.
- Always fix pre-existing errors and issues in the code and do not triage whether they were introduced by you.
- Never use en-dashes, em-dashes, semicolons, or other special characters when generating text, instead use commas and periods to separate clauses and sentences.
- Never create, update, or delete an AGENTS.md file, they are maintained solely by humans.

## Shell

- Never add prefixes such as `uvx` or `npx` to commands in backticks in these instructions, use them verbatim.
- I use `fish` as my login shell, not `bash` or `zsh`, make sure to use the correct syntax when running shell commands.

## System

- All command line tools are installed from nixpkgs, Homebrew is only used for GUI apps on macOS.
- On macOS, nix delegates Linux derivations to a Linux builder, so `nix build` also works for `x86_64-linux` and `aarch64-linux`.
- On macOS, the GNU versions of coreutils, findutils, grep, sed, and awk replace the BSD ones, so use GNU syntax such as `sed -i` without a suffix.
- Exec `nix run nixpkgs#<pkg>` to use a tool that is not installed, and `nix-locate bin/<cmd>` to find the package that provides a command.
- On NixOS, there is no FHS, so use `#!/usr/bin/env` shebangs and do not expect prebuilt binaries to run.
- `rg` is configured to use smart case and to search hidden files while skipping `.git/`.

## Internet

- Exec `xh` for ad-hoc HTTP requests, not `curl` or `wget`.
- Exec `gh` to interact with GitHub, not a built-in web fetch tool.
- Exec `webget <url> [curl args]` to read web pages, not a built-in web fetch tool. It impersonates a browser and converts HTML to Markdown.
- When `xh` gets HTTP errors from a server, retry with `webget` before reporting the resource as unavailable.

## Browser

- Exec `playwright screenshot <url> <file>` or `chrome-headless-shell --screenshot=<file> <url>` to render pages, then view the image.
- The headless browser only reaches localhost, so serve local files or start the dev server first, never work around this restriction.
- Use the preinstalled browser with Playwright or Puppeteer, never download one.

## Git

- Read-only operations are always allowed.
- Write operations such as `git commit` need explicit user permission.
- Remote operations such as `git push` are always forbidden.
- Use conventional commit messages with a concise title and an empty body.
- The following prefixes are allowed besides fix and feat: build, chore, ci, docs, style, refactor, perf, test

## Source Code Files

- Keep blocks such as if/while/for/try/match/return separated by blank lines from the surrounding code to improve readability.
- When writing plain text, use one newline to separate sentences and two newlines to separate paragraphs: txt, md, tex, typ, rst, ...
- Never run formatters or auto-fixing linters automatically, only when explicitly needed.

## Dependencies

- Use dependency constraints with only the first significant version number, ^1 for 1.2.3 and ^0.1 for 0.1.2, since the lockfiles pin the exact versions.
- Never add, update, or remove dependencies without user consent, and then only edit the manifests such as `package.json`, `pyproject.toml` or `Cargo.toml`, leaving the lockfiles to the user.
- Look up packages through the deps.dev API, such as `xh https://api.deps.dev/v3/systems/pypi/packages/requests`, never through a package manager or registry.
- Never retry or attempt to bypass sandbox or network restrictions such as blocked package registries, report them to the user instead.

## Tests

- Only generate the minimum amount of test cases needed to cover the core functionality of the code.
- Never create not exhaustive test suites.

## Comments

- Only add the minimum amount of comments needed to explain non-trivial information or special cases, never add long-form prose text.
- When wrapping comments to fit within a certain line width, break lines at periods or commas to avoid breaking up clauses and sentences.

## Typing

- Always use proper types so that static linters can analyze the code.
- Avoid casting to overly general types such as unknown, any, object, ...
- Prefer generics over loose types if the language supports that.

## Python

- Exec `uv run` to execute Python scripts and files, not `python` or `python3`.
- Exec `uv run ruff check` for linting Python, not `flake8` or `pylint`.
- Exec `uv run ty check` AND `uv run basedpyright --level error` for type checking Python, not `mypy` or `pyright`.
- Use a src-based layout for Python projects.
- Add type annotations to Python functions and classes.
- Add `__all__` to public modules to control what is exported.
- Create tests using `pytest` and place them in a `tests/` directory.
- Add docstrings to all public functions and classes.
- Add doctests to functions and classes where appropriate.
- Use the Google style for docstrings.
- Never use `global` or `nonlocal` variables.
- Prefer dataclasses over regular classes for data structures.
- Always use `slots=True` for dataclasses and set `frozen=True` when possible.
- Prefer `__post_init__` over `__init__` to customize dataclass initialization.
- Always use types from `collections.abc` for annotating function parameters.
- Prefer `pathlib` over `os` for file system operations.
- Avoid stringified/quoted types and the `if TYPE_CHECKING` block to handle import issues, restructure the code instead to achieve proper static typing.
- Always use the latest syntax/features of the Python version specified in pyproject.toml and never care about compatibility to older versions.

## Node.js

- Use TypeScript, not JavaScript.
- Use ES modules (import/export) syntax, not CommonJS (require).
- Use the command `shadcn` for shadcn/ui, not `npx shadcn`.
- Exec `npm run build` to build projects, not `npm run dev` or `npm run start`.
- Exec `oxlint --type-aware --type-check` without npx for linting JavaScript/TypeScript, not `tsc`, `eslint` or `biome`.
- When working with shadcn/ui, never modify the generated components directly.
- For imports use absolute paths with the `@/` prefix, not relative paths.

## Nix

- Use flakes to manage Nix projects, not channels.
- Use flake-parts to structure flake.nix files.
- Exec `nix-flake-input <name>` to obtain the store path of an input `<name>` such as `nixpkgs` from the current repo.
- After creating new files, add them to the git index to make them visible for nix evaluations.
- Never run plain find/grep commands in `/` or `/nix/store`.
- Avoid nested let ... in bindings and favor top-level variables.
- Prefer `lib.<name>` over `builtins.<name>`.

## LaTeX

- Exec `latexmk` to compile documents.
- Use `cref` for cross-referencing, not `ref`.

## Typst

- Exec `typst compile` to make sure the document is free of errors and warnings after making changes.
