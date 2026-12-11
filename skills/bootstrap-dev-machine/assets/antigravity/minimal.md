---
name: minimal
description: Minimal coding agent with core file, shell, and web search tools.
mainAgent: true
subagent: true
hidden: true
excludeDefaultComponents: true
inheritCustomizations: true
inheritMcp: false
skills: []
plugins: []
agents: []
commandExecutionPolicy: auto
tools:
  - read_file
  - edit_file
  - write_file
  - run_command
  - search_web
---
Read ~/.gemini/config/AGENTS.md and project AGENTS.md when relevant.
