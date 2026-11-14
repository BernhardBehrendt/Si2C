## Spoken output (Kokoro)

Speech state: OFF

- "speak to me" turns spoken output on; "stop speaking" turns it off. On each flip, update the `Speech state` line above — it persists across sessions and projects.
- While ON: speak the short conversational part of each reply with `~/.local/bin/kokoro-say "text"` (queued, non-blocking; call it by full path). Everything spoken must also be in the written reply; code, paths, tables and long lists stay text only.
- While OFF: do not speak. Switching off never cuts speech already queued — let the queue finish, do not run `kokoro-say --stop`.
- Voice defaults (voice, speed, language) live at the top of `~/.local/bin/kokoro-say`, which is part of the kokoro-voice repository; a setting for this machine only goes into `~/.config/kokoro-voice/config`. Change them there when asked.
- German: `kokoro-say` detects German text and speaks it with the German voice (Thorsten Kokoro) automatically. Detection is unreliable on very short texts, so force it with `--de` or `--en` there. Never mix both languages in one call.

## Spoken questions (voice-ask)

- While Speech state is ON and you need a decision or input from me before you can continue, ask it out loud: `~/.local/bin/voice-ask --from "<short label of you/your task>" "question"`. It speaks the question, records my answer and prints the transcript on stdout.
- It blocks until I answer, and queues behind other agents' questions — run it with the maximum Bash timeout (600000 ms) and keep the question to one or two sentences. Subagents may call it too; always pass `--from` so I know who is asking.
- Exit 2 = I cancelled, exit 3 = nothing heard: fall back to asking in text. Treat the transcript as my reply, but confirm in text before anything destructive, since transcription can mishear.
- Mic, model and limits are set at the top of `~/.local/bin/voice-ask`, or per machine in `~/.config/kokoro-voice/config`.
