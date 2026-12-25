# Runs every test and prints only the counts and what failed.
#   & dev\test\run.ps1        good = FAIL: 0 and 8 zero-error sections
$o = & python (Join-Path $PSScriptRoot 'go.py') 2>&1 | ForEach-Object { "$_" }
"ok: " + @($o | Where-Object { $_ -like "ok *" }).Count + "  FAIL: " + @($o | Where-Object { $_ -like "FAIL*" }).Count + "  zero-error sections: " + @($o | Where-Object { $_ -match "^ERRORS:\s+0$" }).Count
$o | Where-Object { $_ -cmatch "^FAIL|^ERRORS:\s+[1-9]|Traceback|LuaError|^  .*\.lua" }
