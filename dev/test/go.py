#!/usr/bin/env python3
"""Run ROZZAui against the mock WoW API.

    pip install lupa        (once)
    python3 dev/test/go.py

Loads every .lua file listed in ROZZAui.toc, in order, on top of
wow_mock.lua, then runs the scenarios in run.lua. Each step prints
"ok" or "FAIL <reason>"; the last lines are ERRORS: <n>. Zero FAIL
lines and ERRORS: 0 means the build is good to install.
"""
import os
from lupa import LuaRuntime

here = os.path.dirname(os.path.abspath(__file__))
root = os.path.abspath(os.path.join(here, "..", ".."))
L = LuaRuntime(unpack_returned_tuples=True)
L.globals().ROOT = root
L.execute(open(os.path.join(here, "wow_mock.lua")).read())
L.execute(open(os.path.join(here, "run.lua")).read())
