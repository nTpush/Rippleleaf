#!/usr/bin/env python3
"""为 reading_offline.sqlite 增量打入裁剪后的 ECDICT 词条（MIT, skywind3000/ECDICT）。

只收录当前 6,436 条独立练段中实际出现的英文词，不打包 77 万全库。
用法：
    python3 build_ecdict_patch.py /Users/shining/Desktop/Aiapp/ECDICT-master/ecdict.csv
"""
import csv
import os
import re
import sqlite3
import sys

ROOT = os.path.dirname(os.path.abspath(__file__))
DB = os.path.join(ROOT, "ReadJournal", "Resources", "reading_offline.sqlite")
TOKEN = re.compile(r"[A-Za-z]+(?:['’][A-Za-z]+)?")


def clean_lines(text: str, max_lines: int, max_len: int) -> str:
    if not text:
        return ""
    lines = []
    for raw in text.replace("\r", "").split("\n"):
        line = raw.strip()
        if not line or line.startswith("[网络]"):
            continue
        if len(line) > max_len:
            line = line[:max_len].rstrip("，；,; ") + "…"
        lines.append(line)
        if len(lines) >= max_lines:
            break
    return "\n".join(lines)


def main() -> None:
    csv_path = sys.argv[1] if len(sys.argv) > 1 else "/Users/shining/Desktop/Aiapp/ECDICT-master/ecdict.csv"
    if not os.path.exists(csv_path):
        raise SystemExit(f"未找到 ECDICT 数据：{csv_path}")

    con = sqlite3.connect(DB)
    surfaces = set()
    for (txt,) in con.execute("SELECT text FROM exercises"):
        for m in TOKEN.findall(txt):
            s = m.lower().replace("’", "'").strip("'")
            if s:
                surfaces.add(s)
    print(f"练习词面：{len(surfaces)}")

    # 收集命中词条（含所有格去 's 后的回退查找）
    lookup_keys = set(surfaces)
    for s in surfaces:
        if s.endswith("'s"):
            lookup_keys.add(s[:-2])

    entries = {}
    with open(csv_path, encoding="utf-8", newline="") as f:
        for row in csv.DictReader(f):
            w = (row.get("word") or "").strip().lower()
            if w not in lookup_keys:
                continue
            translation = clean_lines(row.get("translation") or "", 3, 70)
            definition = clean_lines(row.get("definition") or "", 2, 100)
            if not translation and not definition:
                continue
            try:
                bnc = int(row.get("bnc") or 0)
            except ValueError:
                bnc = 0
            try:
                frq = int(row.get("frq") or 0)
            except ValueError:
                frq = 0
            entries[w] = (
                w,
                (row.get("phonetic") or "").strip()[:60],
                definition,
                translation,
                bnc,
                frq,
                (row.get("tag") or "").strip()[:60],
            )
    print(f"命中 ECDICT 词条：{len(entries)}")

    forms = {}
    for s in surfaces:
        if s in entries:
            forms[s] = s
        elif s.endswith("'s") and s[:-2] in entries:
            forms[s] = s[:-2]
    forms.update({w: w for w in entries})
    print(f"可查词面：{len(forms)}（覆盖练习词面 {len([s for s in surfaces if s in forms])}/{len(surfaces)}）")

    con.execute("DROP TABLE IF EXISTS dict_entries")
    con.execute("DROP TABLE IF EXISTS dict_forms")
    con.execute("""
        CREATE TABLE dict_entries (
            word TEXT PRIMARY KEY,
            phonetic TEXT,
            definition TEXT,
            translation TEXT,
            bnc INTEGER DEFAULT 0,
            frq INTEGER DEFAULT 0,
            tag TEXT
        )
    """)
    con.execute("""
        CREATE TABLE dict_forms (
            surface TEXT PRIMARY KEY,
            word TEXT NOT NULL
        )
    """)
    con.executemany(
        "INSERT INTO dict_entries (word, phonetic, definition, translation, bnc, frq, tag) "
        "VALUES (?,?,?,?,?,?,?)",
        entries.values(),
    )
    con.executemany("INSERT INTO dict_forms (surface, word) VALUES (?,?)", forms.items())
    con.execute("INSERT OR REPLACE INTO config (key, value) VALUES ('dictcount', ?)", (str(len(entries)),))
    con.execute(
        "INSERT OR REPLACE INTO config (key, value) VALUES ('dictsource', ?)",
        ("ECDICT 1.0.28 (MIT, skywind3000/ECDICT)",),
    )
    con.commit()
    con.close()
    print(f"完成：{DB} ({os.path.getsize(DB)/1048576:.2f} MB)")


if __name__ == "__main__":
    main()
