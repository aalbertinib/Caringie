"""Shared by the refactor tools: split GDScript into code / string / comment chunks."""


def code_segments(text):
    """Split GDScript source into (is_code, chunk): strings and comments are not code."""
    out, i, n, start = [], 0, len(text), 0
    while i < n:
        ch = text[i]
        if ch == "#":
            out.append((True, text[start:i]))
            j = text.find("\n", i)
            j = n if j < 0 else j
            out.append((False, text[i:j]))
            i = start = j
            continue
        if ch in "\"'":
            q = ch * 3 if text.startswith(ch * 3, i) else ch
            out.append((True, text[start:i]))
            j = i + len(q)
            while j < n and not text.startswith(q, j):
                j += 2 if text[j] == "\\" else 1
            j = min(n, j + len(q))
            out.append((False, text[i:j]))
            i = start = j
            continue
        i += 1
    out.append((True, text[start:]))
    return out
