---
name: minimal
description: Minimal coding agent with bash, file reading, subagent delegation, web search, and URL fetch.
mainAgent: true
subagent: false
hidden: true
excludeDefaultComponents: false
inheritCustomizations: true
inheritMcp: false
skills: []
plugins: []
agents: []
commandExecutionPolicy: auto
tools:
  - run_command
  - read_file
  - define_subagent
  - invoke_subagent
  - search_web
mcpServers:
  - name: fetch
    command: uvx
    args:
      - mcp-server-fetch
---
