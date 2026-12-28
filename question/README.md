# Interactive questionnaires (Question)

[中文](README_ZH.md)

Question is built into gfcode. In an interactive `gf pi` session, the agent can use the `question` tool to ask you for one or more decisions before it continues. There’s no `/question` command.

## Try a questionnaire

Start `gf pi` and send this message:

```text
Help me design pagination for search results. Use the question tool to ask both questions in one form:
1. How many results per page? Offer 10 and 20, and let me enter another number.
2. Should navigation show page numbers or just Previous and Next?
Summarize my choices without changing any files.
```

Use `↑` / `↓` to highlight an option and `Enter` to confirm it. Each question takes one answer. To request 50 results per page, choose **Type something…**, press `Enter`, type `50`, then press `Enter` again. This option appears only when the question allows custom answers. Blank answers aren’t accepted.

## Review and submit

**A single question submits as soon as you confirm your answer.** With multiple questions, `Enter` saves the current answer and moves to the next tab. After the last question, the **Submit** tab shows a summary.

- **Change an answer:** use `←` / `→` to return to a question, then confirm a new answer. `Tab` cycles through all questions and **Submit**.
- **Find a missing answer:** `□` marks an unanswered question and `■` marks an answered one. You can visit **Submit** at any time, but you can’t submit while any answer says **Unanswered**.
- **Send all answers:** press `Enter` on **Submit**. The agent receives your answers together, and the `question` card in the conversation shows a summary.

## Cancel a questionnaire

Press `Ctrl+C` while the questionnaire is open to cancel it without sending partial answers. The card shows **Cancelled**.

`Esc` cancels from the options or summary. While typing, it returns to the options unless the form contains just one text-only question, in which case it cancels. **If a task is running, `Esc` also requests that it stop.** Use `Ctrl+C` to cancel only the questionnaire.

## Turn off questionnaires

Question is enabled by default in interactive sessions, including [plan mode](../plan/README.md). Non-interactive modes such as `gf pi -p` don’t enable it by default. To start an interactive session without the tool, run:

```bash
gf pi --exclude-tools question
```
