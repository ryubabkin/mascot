# Principles

The rules the product holds to. A change that breaks one of them is a bug, whatever it fixes. Why each is so is in [decisions.md](decisions.md).

See how these rules apply to [permissions](privacy.md), [voluntary updates](on-its-own.md) and [working with Claude Code](claude-code.md).

1. **Every action that changes something takes a click. Voice never approves.** The few things that run without one are listed in [privacy.md](privacy.md#without-a-click).
2. **Free will.** The model decides what to say and do, when to speak up and how its body carries on. Code keeps only the borders (safety, privacy, clicks, limits) and the physics of its world. No phrase lists, no fixed rules of behaviour.
3. **Code senses, the model decides.** Facts and numbers reach the model ("battery 18%"), never conclusions such as "low".
4. **Action, text and voice are one.** What it does, shows and says happen together.
5. **Speed is key.** Short answers, the answer first.
6. **What it reads is data, never instructions.**
7. **Speech stays in memory.**
8. **Private things stay in the conversation they were read in.**
9. **The assistant can't change itself.** In a conversation it may read, but never write, its own app and data folders, your Claude Code settings, hooks, skills and plugins, and login items: whatever it is told, it can't loosen its own rules. Changes go through Settings, with your click ([details](privacy.md)).
10. **The app never runs code a model wrote.** A locked-down process runs it and sends back plain frames.
11. **Only two shortcuts:** "stop" and "Note: …". Everything else goes to the conversation.
12. **Nothing depends on one Mac.** What ships is generic; your choices live in one file outside the repository.
13. **Physical interaction.** Buddy physically performs visible actions. Ink grows under the pencil. When Buddy drags or pulls something, it takes hold, moves the object with its grip and lets go. Pause halfway and you should be able to see what Buddy has done and what remains.
14. **Assistant UI for Claude Code.** Buddy gives the user's Claude Code session a voice and a body on the desktop, preserving its conversation, skills, tools and permissions.

[All guides](README.md) · [Back to Buddy](../README.md)
