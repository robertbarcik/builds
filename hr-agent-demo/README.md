# hr-agent-demo

A ten-minute live demo for HR audiences: one Slovak instruction to a coding agent (Claude Code)
turns 30 fictional exit-interview notes into a one-page management overview, a small public web
page and a Word document in a shared Google Drive folder. No code is written by the presenter.

All data are fictional (Lipa Logistics s.r.o. does not exist).

## Run it

1. Open a terminal in this folder and start `claude`. Accept the folder trust dialog once
   (the allow rules in `.claude/settings.json` only apply after that).
2. Paste prompt 1 from `ZADANIE.md`. A run takes about two minutes.
3. Optional: paste one of the follow-up prompts.

The agent's instructions are in `CLAUDE.md`. It publishes through two small scripts:

- `publikuj_web.sh <file.html>`: copies one object to the demos site bucket and invalidates only
  that path. Needs the AWS CLI with the `barcik-demos` profile.
- `uloz_na_drive.sh <file.md|.docx>`: converts Markdown to docx (pandoc) and copies it with rclone
  into one subfolder of the workshop's shared Drive folder. Needs the `pouzitia:` rclone remote.

To reuse the demo elsewhere, change the target variables at the top of the two scripts.

`zaloha/` holds the outputs of the rehearsal run (page, overview, docx, agent's final message,
screenshot) as a fallback if the live run stalls.
