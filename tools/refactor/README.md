# Splitting main.gd into components

`make_component.py spec.json control_members.txt` does it in one go (functions, `vars`, `consts`,
renames, every caller rewired); its docstring shows the spec. The steps below are what it runs.

`extract_component.py` moves top-level functions (and `var:` state) out of `scripts/app/main.gd`
into a new script that reaches main through `main.`; with `FIELD=name`, main's remaining code
calls the moved names through `name.`. It does not touch other scripts that reach into main
(`scripts/dev/dev_modes.gd`): rewire those by hand, then rename the moved API to public names.

```sh
godot --headless --script tools/refactor/dump_control_members.gd -- /tmp/control_members.txt
FIELD=rules_win python -I tools/refactor/extract_component.py scripts/app/main.gd /tmp/control_members.txt \
    scripts/ui/windows/rules_window.gd header.gd _build_rules _open_rules var:rules_panel
```

Then: `--headless --quit` (parse), `--autotest` (output must equal the previous run byte for
byte), `--tutotest`, the `--shot*` modes and, for anything online, the `--nettest-*` trio.

Known limit: `extract_component.py` reads one line at a time, so a string literal that
spans two lines (a line starting with `"`) hides the code after it; the parse check
then reports « Identifier … not declared » there: add the `main.` prefix by hand.
`compare_strings.py` lexes whole files, so it does catch a prefix added inside such a string.

Other tools: `gd_diagnostics.py <godot>` prints every GDScript error and warning the editor
reports (through its language server); `rename_members.py` renames main.gd members in code
only; `tidy_vars.py` types and aligns member blocks.
