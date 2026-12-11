---
name: pythia-task
description: |
  Delegates a self-contained task to Qwen on the pythia server through a stateless pi run, then checks the answer.
  The argument is the task and defaults to the current subtask.
  Use when a well-scoped task would use many tokens, such as a broad search, a summary of large files, or a mechanical edit.
  Also use when the user asks to use pythia or Qwen.
---

`pythia-task` runs pi with Qwen on the vLLM server of pythia.
Each run is stateless, pi keeps no session and reads no project settings or skills.
The run stays in the sandbox of the caller.

## Usage

```sh
pythia-task [--read-only] [--thinking <effort>] <task>
```

- Use `--read-only` for searches, summaries, and reviews, so pi can only read files.
- Use `--thinking low` for simple tasks, `pythia-task --help` lists the efforts.
- Give a long task through a quoted heredoc, such as `pythia-task "$(cat <<'EOF' ... EOF)"`.
- Run independent tasks in parallel.

## Steps

1. Write the task for a reader without the conversation.
   Name the files, the goal, the limits, and the format of the answer.
2. Run `pythia-task` with a timeout of 10 minutes or more, since a run can take minutes.
3. Check the answer before you use it, because Qwen makes more mistakes than you.
   Check claims about the code, and review every changed file with `git diff`.

## Errors

If pi cannot connect to pythia, the ssh tunnel is down.
Tell the user to start it with `ssh pythia-llm`, then do the task yourself.
