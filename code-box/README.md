# code-box

A coding agent you open in the browser: [opencode](https://opencode.ai) on a small EC2 server,
with a cheap DeepSeek model pre-selected through OpenRouter. One script puts it up, one takes
it down. For demos only.

## Use

```bash
echo 'OPENROUTER_API_KEY=sk-or-...' > .env   # first time only; the file is gitignored
bash launch.sh                               # about 3 minutes
bash teardown.sh                             # deletes the server and everything coded on it
```

Open the address, click **Use password** and enter `OPENCODE_PASSWORD` from `.env` (`launch.sh`
generates it the first time). Then press **+** for a new session in the `demo` project.

## What is on AWS

| Piece | Detail |
|---|---|
| Server | `t3.small` (2 GB RAM + 2 GB swap, 20 GB disk), Ubuntu 24.04, eu-central-1, no IAM role |
| Address | Elastic IP + DNS record, HTTPS certificate from Caddy |
| Open ports | 80 and 443. No SSH: the server installs itself at first boot from EC2 user-data |
| Cost | roughly 0.75 USD a day while it exists (list prices, December 2026), plus the model |

Everything is named or tagged `code-box`. Python 3, Node.js 24, git and build tools are installed.

## Change it

- **Model:** `model` in `opencode.json`, as `openrouter/<id from openrouter.ai/models>`. For a
  single session, use the model picker under the prompt.
- **opencode version:** version and checksum at the top of `setup.sh`.
- **Any of these on a running server:** `teardown.sh`, then `launch.sh`.
- **Something failed at boot:** `aws ec2 get-console-output --latest --instance-id <id>`.

## Limits

The agent runs every command without asking and has `sudo` on the server. It can also read the
OpenRouter key, and so can anyone who has the password. Use a key with a low spending limit, and
do not put private code or data on the box.
