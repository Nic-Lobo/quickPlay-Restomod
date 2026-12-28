#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
get_system_info.py - system information for the QuickPlay media panel from Wikipedia

1. Looks up the Wikipedia article of the systems (only those of your lists in the folder
   data, or all in dats\\systems.dat) and saves its
   info table and introduction as texts\\<language>\\<QP system>.txt.
   Files that are already there are kept (also your changes in them).
2. After a question it enters the texts as Additional Information of the systems
   in dats\\MediaPanelCfg.ini (backup first: MediaPanelCfg.ini.bak_<time>).

The article is found by name: the QP system name, then the LaunchBox and ScreenScraper
names from dats\\system_mapping.csv and the folder names from dats\\SystemAliases.ini.
The rules of the system detection (detect_system in Infoscraper_QP\\infoscraper_qp.py, the
same as in the Multi-Directory Scan) decide which of these names belong to a system.
Other article names are set in articles.txt.
If an article does not exist in the chosen language, the English one is used.

The QuickPlay folder is found automatically (QPDir in tools\\paths.ini only if that fails).

Usage:
    python get_system_info.py [--lang de] [--all]
"""
import argparse
import collections
import csv
import datetime
import json
import locale
import os
import re
import shutil
import ssl
import sys
import time
import unicodedata
import urllib.error
import urllib.parse
import urllib.request
from html.parser import HTMLParser

SYSTEM_TABLE = "system_mapping.csv"      # central table in <QuickPlay>\\dats
ENC = "latin-1"                          # QuickPlay config files are ANSI; latin-1 keeps every byte as it is
ANSI = "mbcs" if os.name == "nt" else "cp1252"      # code page of the texts in QuickPlay
USER_AGENT = "QuickPlay-Restomod-SystemInfo/1.0 (https://github.com/Nic-Lobo/quickPlay-Restomod)"
PAUSE = 0.2                              # seconds between two articles

SCRIPTDIR = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(os.path.dirname(SCRIPTDIR), "Infoscraper_QP"))
import infoscraper_qp as sq                                              # noqa: E402
STAMP = datetime.datetime.now().strftime("%Y%m%d_%H%M%S")


# ------------------------------------------------------------------ helpers
def ci_child(folder, name):
    """Find a file/folder regardless of letter case."""
    try:
        for n in os.listdir(folder):
            if n.lower() == name.lower():
                return os.path.join(folder, n)
    except OSError:
        pass
    return None


def find_qp():
    p = SCRIPTDIR
    for _ in range(6):
        dats = ci_child(p, "dats")
        if dats and ci_child(dats, "systems.dat"):
            return p
        p = os.path.dirname(p)
    ini = ci_child(os.path.dirname(SCRIPTDIR), "paths.ini")
    if ini:
        with open(ini, "r", encoding="utf-8-sig", errors="replace") as f:
            m = re.search(r"^\s*QPDir\s*=(.*)$", f.read(), re.I | re.M)
        if m:
            return m.group(1).strip().rstrip("\\/")
    return ""


def ask(text):
    """Y/N question. Without a keyboard the answer is No."""
    if not sys.stdin or not sys.stdin.isatty():
        print(text + "N (no input possible)")
        return False
    while True:
        a = input(text).strip().lower()
        if a in ("y", "n"):
            return a == "y"
        print("  Please enter Y or N.")


def safe_name(s):
    return re.sub(r'[<>:"/\\|?*]', "_", s).strip(" .") or "System"


def windows_language():
    """Language of Windows, e.g. de"""
    try:
        import ctypes
        buf = ctypes.create_unicode_buffer(85)
        ctypes.windll.kernel32.GetUserDefaultLocaleName(buf, 85)
        name = buf.value
    except (ImportError, AttributeError, OSError):
        name = locale.getlocale()[0] or ""
    m = re.match(r"[a-z]{2}(?=[-_])", name)
    return m.group(0) if m else "en"


def ask_language():
    default = windows_language()
    if not sys.stdin or not sys.stdin.isatty():
        return default
    a = input("Language of the articles, e.g. en, de, fr [%s]: " % default).strip().lower()
    return a or default


def ask_all():
    """True = all systems, False = only the systems of the lists (default)"""
    if not sys.stdin or not sys.stdin.isatty():
        return False
    while True:
        a = input("All systems (a) or only the systems of your lists (d = dats) [d]: ").strip().lower()
        if a in ("", "a", "d", "all", "dats"):
            return a.startswith("a")
        print("  Please enter A or D.")


def used_systems(qp, systems):
    """Systems (lower case) of the lists in <QuickPlay>\\data: from the emulators of the games as in
    Infoscraper QP; for a list without such games from its folder name (system detection)."""
    emulators = sq.read_emulator_systems(qp)
    names = Names(qp)
    result = set()
    for folder, _, files in os.walk(ci_child(qp, "data") or ""):
        for n in files:
            if n.lower() == "romdata.dat":
                found = [s for s, _ in sq.list_systems(os.path.join(folder, n), emulators)[1]]
                if not found:
                    found = [sq.detect_system(os.path.basename(folder), systems, names.es, names.aliases)]
                result.update(s.lower() for s in found if s)
    return result


# ------------------------------------------------------------------ names of the articles
class Names:
    """Names of the systems for the search, checked with the rules of the system detection."""

    def __init__(self, qp):
        dats = os.path.join(qp, "dats")
        self.aliases = sq.read_aliases(qp)
        self.es, self.other, self.count = {}, {}, collections.Counter()
        p = ci_child(dats, SYSTEM_TABLE)
        if p:
            with open(p, "r", encoding="utf-8-sig", newline="") as f:
                for z in csv.DictReader(f, delimiter=";"):
                    system = (z.get("QP_name") or "").strip()
                    if not system:
                        continue
                    if (z.get("ES_name") or "").strip():
                        self.es[system] = z["ES_name"].strip()
                    found = [(z.get(c) or "").strip() for c in ("LB_platform", "SS_name")]
                    self.other[system] = [n for n in found if n]
                    self.count.update({n.lower() for n in found if n})
        # aliases of several words, eg "Sega - Mega Drive"; short ones (gb, flash) are no article names
        p = ci_child(dats, "SystemAliases.ini")
        if p:
            with open(p, "r", encoding="cp1252", errors="replace") as f:
                for z in f:
                    if "=" in z and not z.startswith((";", "[")):
                        n, system = (x.strip() for x in z.split("=", 1))
                        if " " in n and system in self.other:
                            self.other[system].append(n.replace(" - ", " "))
        self.systems = list(self.other)

    def detect(self, name):
        return sq.detect_system(name, self.systems, self.es, self.aliases)

    def standard(self, system):
        """The system in system_mapping.csv, also for names of your own (Chip 8 -> CHIP-8)"""
        for s in self.systems:
            if s.lower() == system.lower():
                return s
        return self.detect(system) or system

    def names(self, system):
        """Names to search for. A name that the rules give to another system is left out, a name
        that they do not know only counts if no other system has it too."""
        result = []
        for n in self.other.get(system, []):
            found = self.detect(n)
            if found == system or (not found and self.count[n.lower()] <= 1):
                result.append(n)
        return result


def read_articles():
    """articles.txt: QP system=article|name for the first line (the name can be left out),
    nothing after the = means no article. Returns {system: article}, {system: name}"""
    result, first = {}, {}
    p = ci_child(SCRIPTDIR, "articles.txt") or \
        os.path.join(os.path.dirname(SCRIPTDIR), "defaults", "SystemInfo", "articles.txt")
    if os.path.isfile(p):
        for z in read_text(p).splitlines():
            if "=" in z and not z.lstrip().startswith(";"):
                k, v = z.split("=", 1)
                v, _, name = v.partition("|")
                result[k.strip().lower()] = v.strip()
                if name.strip():
                    first[k.strip().lower()] = name.strip()
    return result, first


# ------------------------------------------------------------------ Wikipedia
CONTEXT = None                           # certificate check that works on this PC, see open_url


def open_url(req):
    """Opens the address. Some Python versions stumble over an expired certificate of Windows:
    then with the certificates of certifi (if installed), else without the check. Only public
    articles are read here, no login data are sent."""
    global CONTEXT
    try:
        return urllib.request.urlopen(req, timeout=30, context=CONTEXT)
    except urllib.error.URLError as e:
        if CONTEXT or not isinstance(e.reason, ssl.SSLCertVerificationError):
            raise
        error = e.reason
    try:
        import certifi
        context = ssl.create_default_context(cafile=certifi.where())
        answer = urllib.request.urlopen(req, timeout=30, context=context)
        CONTEXT = context
        return answer
    except ImportError:
        pass
    except urllib.error.URLError as e:
        if not isinstance(e.reason, ssl.SSLCertVerificationError):
            raise
    print("Note: certificate error (%s)." % error.verify_message)
    print("      Going on without the certificate check (pip install certifi avoids this).")
    CONTEXT = ssl._create_unverified_context()
    return urllib.request.urlopen(req, timeout=30, context=CONTEXT)


def api(lang, **params):
    params.update(format="json", formatversion="2")
    url = "https://%s.wikipedia.org/w/api.php?%s" % (lang, urllib.parse.urlencode(params))
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    for attempt in range(3):
        try:
            with open_url(req) as r:
                return json.loads(r.read().decode("utf-8"))
        except urllib.error.HTTPError as e:
            if e.code not in (429, 503) or attempt == 2:
                raise
            wait = e.headers.get("Retry-After") or ""
            time.sleep(min(int(wait), 60) if wait.isdigit() else 5)


def lookup(lang, names, other):
    """{name: (article, article in the language other)} for the names that are an article
    or a redirect to one. Disambiguation pages and redirects to a part of an article are left out."""
    result = {}
    names = sorted({n for n in names if n and not re.search(r"[#<>\[\]|{}]", n)})
    for i in range(0, len(names), 50):
        part = names[i:i + 50]
        cont = {}
        no_article = set()
        while cont is not None:
            r = api(lang, action="query", titles="|".join(part), redirects="1",
                    prop="pageprops|langlinks", ppprop="disambiguation",
                    lllang=other, lllimit="500", **cont)
            q = r.get("query", {})
            norm = {x["from"]: x["to"] for x in q.get("normalized", [])}
            redirects = {x["from"]: x for x in q.get("redirects", [])}
            pages = {x["title"]: x for x in q.get("pages", [])}
            for n in part:
                title = norm.get(n, n)
                part_of_article = False
                seen = set()
                while title in redirects and title not in seen:
                    seen.add(title)
                    part_of_article = part_of_article or bool(redirects[title].get("tofragment"))
                    title = redirects[title]["to"]
                p = pages.get(title)
                if not p or p.get("missing") or p.get("invalid") or part_of_article:
                    continue
                if "disambiguation" in p.get("pageprops", {}):
                    no_article.add(n)
                if n in no_article:
                    continue
                link = p["langlinks"][0]["title"] if p.get("langlinks") else ""
                old = result.get(n, ("", ""))[1]
                result[n] = (title, "" if "#" in link else (link or old))
            cont = r.get("continue")
    return result


def find_articles(systems, lang, names, articles):
    """{system: (language, article)}"""
    wanted, standard = {}, {}
    for s in systems:
        standard[s] = names.standard(s)
        own = [k for k in (s.lower(), standard[s].lower()) if k in articles]
        wanted[s] = [articles[own[0]]] if own else list(dict.fromkeys([s, standard[s]] + names.names(standard[s])))
    everything = [n for x in wanted.values() for n in x]
    english = lookup("en", everything, lang if lang != "en" else "de")
    local = lookup(lang, everything, "en") if lang != "en" else {}
    result = {}
    for s in systems:
        for n in wanted[s]:
            if n in local:
                article = (lang, local[n][0])
            elif n in english and lang != "en" and english[n][1]:
                article = (lang, english[n][1])
            elif n in english:
                article = ("en", english[n][0])
            else:
                continue
            # found by another name: the article must not be the one of another system
            if n != wanted[s][0] and names.detect(article[1]) not in ("", standard[s]):
                continue
            result[s] = article
            break
    return result


class ArticleParser(HTMLParser):
    """Info table (title and rows with two cells) and paragraphs of the first section of an article."""
    VOID = {"br", "img", "hr", "link", "meta", "input", "wbr", "col", "source"}
    SKIP_TAGS = {"style", "script", "sup", "figure", "math", "audio", "video"}
    SKIP_CLASSES = {"noprint", "IPA", "IPA-label", "Jpan", "infobox-caption", "error"}

    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.stack = []          # open tags: (tag, kind)
        self.skip = 0            # inside something that is not shown
        self.hidden = 0          # inside display:none
        self.tables = 0          # depth inside the info table
        self.done = False        # only the first info table
        self.row, self.cell, self.par = None, None, None
        self.title, self.heading = "", ""
        self.rows, self.paragraphs = [], []

    def add(self, text):
        if self.cell is not None:
            self.cell.append(text)
        elif self.par is not None:
            self.par.append(text)

    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        classes = (a.get("class") or "").split()
        if tag == "br":
            self.add("\n")
        if tag in self.VOID:
            return
        kind = ""
        if tag in self.SKIP_TAGS or self.SKIP_CLASSES & set(classes) or \
                (a.get("lang") or "")[:2] in ("ja", "zh", "ko"):
            kind = "skip"
            self.skip += 1
        elif re.search(r"display:\s*none", a.get("style") or ""):
            kind = "hidden"
            self.hidden += 1
        elif tag == "table" and (self.tables or ("infobox" in classes and not self.done)):
            kind = "table"
            self.tables += 1
        elif tag == "tr" and self.tables == 1:
            self.row = []
        elif tag in ("td", "th") and self.tables == 1 and self.row is not None:
            self.cell = []
        elif tag == "caption" and self.tables == 1:
            self.cell = []
        elif tag in ("li", "tr", "div", "p") and self.cell is not None:
            self.add("\n")
        elif tag == "p" and len(self.stack) == 1:      # not inside boxes, tables, notes
            self.par = []
            kind = "par"
        self.stack.append((tag, kind))

    def handle_endtag(self, tag):
        if not any(t == tag for t, _ in self.stack):
            return
        while self.stack:
            t, kind = self.stack.pop()
            if kind == "skip":
                self.skip -= 1
            elif kind == "hidden":
                self.hidden -= 1
            elif kind == "table":
                self.tables -= 1
                self.done = self.done or self.tables == 0
            elif kind == "par":
                self.paragraphs.append(clean(" ".join("".join(self.par).split())))
                self.par = None
            elif t in ("td", "th", "caption") and self.tables == 1 and self.cell is not None:
                lines = [clean(" ".join(z.split())) for z in "".join(self.cell).split("\n")]
                lines = [z for z in lines if z]
                self.cell = None
                # the name of the system above the table: caption or a heading row (one th)
                if t == "caption":
                    self.title = " / ".join(lines)
                else:
                    self.row.append(lines)
                    self.heading = " / ".join(lines) if t == "th" else ""
            elif t == "tr" and self.tables == 1 and self.row is not None:
                if len(self.row) == 2 and self.row[0] and self.row[1]:
                    self.rows.append((" ".join(self.row[0]), join_lines(self.row[1])))
                elif len(self.row) == 1 and not self.rows and not self.title:
                    self.title = self.heading
                self.heading = ""
                self.row = None
            if t == tag:
                break

    def handle_data(self, data):
        if self.skip:
            return
        if self.hidden:
            # the country in front of a date is only shown as a flag
            if self.cell is not None and re.match(r"^[^\W\d]+( [^\W\d]+)*$", data.strip()):
                self.add(data.strip() + " ")
            return
        self.add(data)


def join_lines(lines):
    """Lines of a table cell; what belongs together goes into one line"""
    result = [lines[0]]
    for z in lines[1:]:
        if result[-1][-1] in ",:" or z[0] in "(@":
            result[-1] += " " + z
        else:
            result.append(z)
    return [z.rstrip(";") for z in result]


# Width of the characters from the space to ~ in Tahoma, the usual font of QuickPlay (1000 = height)
WIDTHS = (313, 332, 401, 728, 546, 977, 674, 211, 383, 383, 546, 728, 303, 363, 303, 382, 546, 546, 546,
          546, 546, 546, 546, 546, 546, 546, 354, 354, 728, 728, 728, 474, 909, 600, 589, 601, 678, 561,
          521, 667, 675, 373, 417, 588, 498, 771, 667, 708, 551, 708, 621, 557, 584, 656, 597, 902, 581,
          576, 559, 383, 382, 383, 728, 546, 546, 525, 553, 461, 553, 526, 318, 553, 558, 229, 282, 498,
          229, 840, 558, 543, 553, 553, 360, 446, 334, 558, 498, 742, 495, 498, 444, 480, 382, 480, 728)
TAB = 8 * 548                            # a tab stop of a text field: 8 average letters
COLUMN = 3                               # the values start at this tab stop


def text_width(text):
    text = unicodedata.normalize("NFKD", text)
    return sum(WIDTHS[ord(c) - 32] if " " <= c <= "~" else 546 for c in text if not unicodedata.combining(c))


def table_row(label, values):
    """A row of the info table. The values start in the same column in every row. A label that ends
    near a tab stop gets some spaces, so that this is also right in other fonts and sizes."""
    while int(text_width(label) * 0.9 / TAB) != int(text_width(label) * 1.1 / TAB):
        label += " "
    tabs = max(COLUMN - int(text_width(label) / TAB), 1)
    return label + "\t" * tabs + ("\n" + "\t" * COLUMN).join(values)


def clean(text):
    """Only characters that QuickPlay (ANSI) can show; tidy up what is left of brackets."""
    out = []
    for c in unicodedata.normalize("NFC", text):
        if c in "\u00ad\u200b\u200e\u200f\u2060\ufeff":
            continue
        try:
            if c.encode("cp1252"):
                out.append(c)
                continue
        except UnicodeEncodeError:
            pass
        c = {"\u2032": "'", "\u2033": '"', "\u2212": "-", "\u2011": "-", "\u2010": "-", "\u2009": " ",
             "\u202f": " ", "\u2248": "~", "\u2192": "->"}.get(c) or unicodedata.normalize("NFKD", c)
        out.append(c.encode("cp1252", "ignore").decode("cp1252"))
    text = "".join(out)
    text = re.sub(r"\(\s*[,;:/]+\s*", "(", text)
    text = re.sub(r"\s*[,;:/]*\s*\)", ")", text)
    text = re.sub(r"\s*\(\s*\)", "", text)
    text = re.sub(r"\s+([,;.])(?=\s|$)", r"\1", text)
    return " ".join(text.split())


def make_text(html, lang, title):
    """(name above the info table, text for QuickPlay) from the first section of an article"""
    p = ArticleParser()
    p.feed(html)
    p.close()
    paragraphs = [z for z in p.paragraphs if z]
    if not p.rows and not paragraphs:
        return "", ""
    url = "https://%s.wikipedia.org/wiki/%s" % (lang, urllib.parse.quote(title.replace(" ", "_"), safe="/:(),"))
    blocks = []
    if p.rows:
        blocks.append("\n".join(table_row(a, b) for a, b in p.rows))
    blocks += paragraphs
    blocks.append("From Wikipedia, CC BY-SA 4.0 (https://creativecommons.org/licenses/by-sa/4.0/), shortened: " + url)
    return p.title, "\n\n".join(blocks) + "\n"


def first_line(system, name):
    """Empty line and row "Name": the longer one of the QP system name and the name above the info table"""
    return "\n" + table_row("Name", [system if len(name) < len(system) else name]) + "\n\n"


def get_text(lang, title):
    r = api(lang, action="parse", page=title, redirects="1", prop="text", section="0",
            disabletoc="1", disableeditsection="1")
    return make_text(r["parse"]["text"], lang, title) if "parse" in r else ("", "")


# ------------------------------------------------------------------ text files
def read_text(path):
    with open(path, "rb") as f:
        b = f.read()
    try:
        return b.decode("utf-8-sig")
    except UnicodeDecodeError:
        return b.decode(ANSI, "replace")


def write_text(path, text):
    with open(path, "w", encoding="utf-8-sig", newline="\r\n") as f:
        f.write(text)


# ------------------------------------------------------------------ MediaPanelCfg.ini
def section_of(line):
    """System in lower case for a line [<system>-CFG], '' for other sections, None for other lines"""
    m = re.match(r"^\s*\[(.+)\]\s*$", line)
    if not m:
        return None
    s = m.group(1).strip().lower()
    return s[:-4] if s.endswith("-cfg") else ""


def read_info(lines):
    """Systems (lower case) that have an Additional Information"""
    result, current = set(), ""
    for line in lines:
        s = section_of(line)
        if s is not None:
            current = s
        elif current:
            m = re.match(r"^\s*AddInfo\s*=\s*([0-9A-F]+)\s*$", line, re.I)
            if m and len(m.group(1)) % 2 == 0 and bytes.fromhex(m.group(1)).strip():
                result.add(current)
    return result


def set_info(lines, texts):
    """Set ShowAddInfo and AddInfo in [<system>-CFG] for each system; missing sections are appended."""
    new = {}
    for s, text in texts.items():
        data = "\r\n".join(text.splitlines()).encode(ANSI, "replace") + b"\r\n"
        new[s.lower()] = (s, ["ShowAddInfo=1", "AddInfo=" + data.hex().upper()])
    out, current, done = [], "", set()
    for line in lines:
        s = section_of(line)
        if s is not None:
            current = s
            out.append(line)
            if s in new and s not in done:
                out += new[s][1]
                done.add(s)
        elif not (current in new and re.match(r"^\s*(ShowAddInfo|AddInfo)\s*=", line, re.I)):
            out.append(line)
    for k, (s, entry) in new.items():
        if k not in done:
            if out and out[-1].strip():
                out.append("")
            out += ["[%s-CFG]" % s] + entry
    return out


# ------------------------------------------------------------------ main
def main():
    ap = argparse.ArgumentParser(description="System information for QuickPlay from Wikipedia")
    ap.add_argument("--lang", help="language of the articles, e.g. en or de (default: question)")
    ap.add_argument("--all", action="store_true", help="all systems, not only those of the lists")
    args = ap.parse_args()

    print("=== Get System Info - %s ===" % datetime.datetime.now().strftime("%Y-%m-%d %H:%M"))
    qp = find_qp()
    dats = ci_child(qp, "dats") if qp else None
    sysdat = ci_child(dats, "systems.dat") if dats else None
    if not sysdat:
        sys.exit("QuickPlay folder not found - set QPDir= in tools\\paths.ini")
    cfg = ci_child(dats, "MediaPanelCfg.ini") or os.path.join(dats, "MediaPanelCfg.ini")
    lines = []
    if os.path.isfile(cfg):
        with open(cfg, "rb") as f:
            lines = f.read().decode(ENC).split("\n")
        lines = [z.rstrip("\r") for z in lines]
    with open(sysdat, "r", encoding=ENC) as f:
        systems = [z.strip() for z in f if z.strip()]

    lang = (args.lang or ask_language()).lower()
    if not re.match(r"^[a-z][a-z-]{1,11}$", lang):
        sys.exit("Not a language: " + lang)
    everything = args.all or ask_all()
    target = os.path.join(SCRIPTDIR, "texts", lang)
    print("QuickPlay : " + qp)
    print("Texts     : " + target)
    print()

    print("Systems in systems.dat : %d" % len(systems))
    if not everything:
        used = used_systems(qp, systems)
        systems = [s for s in systems if s.lower() in used]
        print("Systems of your lists  : %d" % len(systems))
        if not systems:
            print("No lists found - start the tool again and choose A for all systems.")
            return 0
    existing = read_info(lines)
    other = [s for s in systems if s.lower() in existing]
    if other:
        print("%d systems already have a text, e.g. %s" % (len(other), ", ".join(other[:3])))
        if not ask("Replace these texts too? (Y/N) "):
            systems = [s for s in systems if s.lower() not in existing]

    # 1. text files
    os.makedirs(target, exist_ok=True)
    files = {s: os.path.join(target, safe_name(s) + ".txt") for s in systems}
    wanted = [s for s in systems if not os.path.isfile(files[s])]
    print("Text files there       : %d" % (len(systems) - len(wanted)))
    if wanted:
        print("Looking up %d systems ..." % len(wanted))
        print()
        articles, first = read_articles()
        try:
            found = find_articles(wanted, lang, Names(qp), articles)
        except (OSError, ValueError) as e:
            sys.exit("Wikipedia cannot be reached: %s" % e)
        errors, cache = 0, {}
        for s in wanted:
            if s not in found:
                continue
            try:
                if found[s] not in cache:
                    cache[found[s]] = get_text(*found[s])
                    time.sleep(PAUSE)
                name, text = cache[found[s]]
            except (OSError, ValueError) as e:
                print("   ERROR %s: %s" % (s, e))
                errors += 1
                continue
            if text:
                write_text(files[s], first_line(first.get(s.lower()) or s, first.get(s.lower()) or name) + text)
                print("   %s -> %s%s" % (s, found[s][1], "" if found[s][0] == lang else " (English)"))
        missing = [s for s in wanted if s not in found]
        if missing:
            print()
            print("No article found       : %d (own article names: articles.txt)" % len(missing))
            for s in missing:
                print("   - " + s)
        if errors:
            print("Errors                 : %d (start the tool again to get these)" % errors)

    # 2. MediaPanelCfg.ini
    ready = [s for s in systems if os.path.isfile(files[s])]
    print()
    if not ready:
        print("Nothing to enter.")
        return 0
    print("You can check, change or delete the text files now:")
    print("   " + target)
    if not ask("Enter the texts of %d systems in MediaPanelCfg.ini? (Y/N) " % len(ready)):
        print("The text files stay, nothing was entered.")
        return 0
    texts = {s: read_text(files[s]) for s in ready if os.path.isfile(files[s])}
    texts = {s: t for s, t in texts.items() if t.strip()}
    if os.path.isfile(cfg):
        shutil.copy2(cfg, cfg + ".bak_" + STAMP)
        with open(cfg, "rb") as f:                          # as it is now
            lines = [z.rstrip("\r") for z in f.read().decode(ENC).split("\n")]
    while lines and not lines[-1]:
        lines.pop()
    with open(cfg, "wb") as f:
        f.write(("\r\n".join(set_info(lines, texts)) + "\r\n").encode(ENC))
    print()
    print("Texts entered : %d" % len(texts))
    if os.path.isfile(cfg + ".bak_" + STAMP):
        print("Backup        : " + cfg + ".bak_" + STAMP)
    print()
    print("Restart QuickPlay to see the texts.")
    print("Until then do not press OK in the Media Panel options - that would")
    print("save the old entries over the new ones.")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except KeyboardInterrupt:
        print("\nCancelled.")
        raise SystemExit(130)
