#!/usr/bin/env python3
"""Turn a Wikipedia XML dump (bz2) into plain text lines, roughly.

Good enough for counting which word follows which: templates, tables, links and tags are
removed, and only article paragraphs are kept. Only articles (namespace 0) are read, not
project, help or discussion pages, whose wording ("thank you, <editor>") is not everyday text.
Text goes to stdout.

  python3 scripts/wiki-text.py tawiki-latest-pages-articles.xml.bz2 > ta-wiki.txt
"""
import bz2
import re
import sys
import xml.etree.ElementTree as ET

TEMPLATE = re.compile(r"\{\{[^{}]*\}\}")
TABLE = re.compile(r"\{\|.*?\|\}", re.S)
REF = re.compile(r"<ref[^>]*/>|<ref[^>]*>.*?</ref>", re.S)
TAG = re.compile(r"<[^>]+>")
FILE_LINK = re.compile(r"\[\[(?:File|Image|படிமம்|கோப்பு):[^\]]*\]\]", re.I)
# Category tags ([[Category:Living people]]) would otherwise become lines of text that teach
# "Category" as the most common first word.
CATEGORY = re.compile(r"\[\[(?:Category|பகுப்பு):[^\]]*\]\]", re.I)
LINK = re.compile(r"\[\[(?:[^|\]]*\|)?([^\]]+)\]\]")
EXTERNAL = re.compile(r"\[https?://[^\s\]]+\s*([^\]]*)\]")
QUOTES = re.compile(r"'{2,}")


def clean(text):
    for _ in range(3):  # nested templates
        text = TEMPLATE.sub("", text)
    text = TABLE.sub("", text)
    text = REF.sub("", text)
    text = FILE_LINK.sub("", text)
    text = CATEGORY.sub("", text)
    text = LINK.sub(r"\1", text)
    text = EXTERNAL.sub(r"\1", text)
    text = TAG.sub("", text)
    text = QUOTES.sub("", text)
    for line in text.split("\n"):
        line = line.strip()
        if not line or line[0] in "=*#:;|!{}[" or line.startswith("__"):
            continue
        yield line


def main():
    path = sys.argv[1]
    out = sys.stdout
    namespace = None
    with bz2.open(path, "rb") as f:
        for _, elem in ET.iterparse(f, events=("end",)):
            tag = elem.tag.rsplit("}", 1)[-1]
            if tag == "ns":
                namespace = (elem.text or "").strip()
            elif tag == "text" and elem.text and namespace == "0" and not elem.text.lstrip().lower().startswith("#redirect"):
                for line in clean(elem.text):
                    out.write(line + "\n")
            elif tag == "page":
                namespace = None
                elem.clear()


if __name__ == "__main__":
    main()
