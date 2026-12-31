#!/usr/bin/env bash
# The engine as run.sh hands it to the server: a thread's game must not play over what a person listens to.
exec "$GODOT_MCP_ENGINE" --audio-driver Dummy "$@"
