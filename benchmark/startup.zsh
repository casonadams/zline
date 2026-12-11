#!/usr/bin/env zsh

exec python3 "${${(%):-%x}:A:h}/startup.py" "$@"
