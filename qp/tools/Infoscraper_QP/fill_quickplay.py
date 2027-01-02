#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Fills the QuickPlay lists ROMData.dat and History.dat.

Sources (set below in SOURCE_MODE):
    gamelist.xml   EmulationStation (local)
    launchbox.xml  platform XML of LaunchBox, e.g. written by Skraper (local)
    ScreenScraper  https://screenscraper.fr  (web API v2)

All files are in the same folder as this script:
    gamelist.xml   (optional, only read)
    launchbox.xml  (optional, only read; copy of the platform XML of LaunchBox)
    launchbox_db.json (optional, only read; year, players, description ... from the LaunchBox database,
                   written by infoscraper_qp.py; only fills empty fields)
    ROMData.dat    (the columns company / year / genre / rating / players are filled)
    History.dat    (created new or extended, see HISTORY_MODE; need not exist)
    ss_cache.json  (created automatically: remembered ScreenScraper answers)

Matching: by the ROM file name (path column of ROMData.dat), not by the title.
Rating:   5 - Excellent, 4 - Good, 3 - Average, 2 - Poor, 1 - Crap
Players:  "1" -> "1 Player", else e.g. "1-2 Players"
A .bak copy of existing files is made once.
"""
import atexit
import hashlib
import json
import os
import re
import shutil
import ssl
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET

# =============================================================== SETTINGS
# Where does the information come from?
#   "xml"                    local files only: gamelist.xml and/or launchbox.xml
#                            (gamelist.xml first, launchbox.xml fills the gaps)
#   "xml_then_screenscraper" local files, missing games from ScreenScraper
#   "screenscraper"          everything directly from ScreenScraper
SOURCE_MODE = "screenscraper"

# Which local files are used (each one fills what the ones before it do not have)?
USE_GAMELIST = True         # gamelist.xml (EmulationStation)
USE_LAUNCHBOX = True        # launchbox.xml (platform XML of LaunchBox)
USE_LAUNCHBOX_DB = True     # launchbox_db.json (LaunchBox database)

# Which field goes into the "company" column of the ROMData.dat?  "developer" or "publisher"
COMPANY_FIELD = "developer"

# History.dat mode:
#   "merge"   NEW games are appended to the existing History.dat. In the entries that are
#             there only missing information is added (description, year, genre, developer,
#             publisher, players, score) - nothing is overwritten. Entries in another format
#             (not written by this script) stay as they are.
#             Games with a complete line in the ROMData.dat and a complete entry in the
#             History.dat are skipped (no query).
#   "rebuild" the History.dat is created completely new (the old content is lost).
HISTORY_MODE = "merge"

# Lines of the ROMData.dat that are already in the History.dat but still incomplete
# in the ROMData.dat (company/year/genre/rating/players empty) are filled anyway.
#   False = do not touch lines that are already complete (saves ScreenScraper queries)
#   True  = fill all lines again (also overwrites manual corrections)
ROMDATA_UPDATE_EXISTING = False

# Only scrape games that have no entry in the History.dat yet (only with HISTORY_MODE = "merge").
# The ROMData.dat lines of all other games stay unchanged, even if they are incomplete.
ONLY_NEW = False

# Games that still have no year after all other sources: ask ScreenScraper for the year
# (and the number of players, if empty). Costs one request per game that is not in
# ss_cache.json yet; needs SS_DEVID / SS_DEVPASSWORD.
SS_FILL_MISSING_YEAR = False

# Text for the header of the History.dat ("source of the information"). Empty = automatic
# (EmulationStation gamelist.xml / ScreenScraper, depending on the source actually used).
HISTORY_SOURCE_TEXT = "ScreenScraper"

# ----- ScreenScraper -----------------------------------------------------------
# Your own ScreenScraper account (optional, gives higher daily limits / more threads)
SS_USER = ""
SS_PASSWORD = ""
# Developer access of the software (apply for it at ScreenScraper, see their forum).
# Without these two values the API refuses requests.
SS_DEVID = ""
SS_DEVPASSWORD = ""
SS_SOFTNAME = "QuickplayListFiller"

# ScreenScraper system ID (e.g. 57 = PlayStation). Empty/0 = search without a system.
# List: https://www.screenscraper.fr/api2/systemesListe.php (or on the website)
SS_SYSTEM_ID = 66

SS_LANG = "en"                                  # language for description / genre
SS_REGIONS = ["us", "wor", "eu", "ss", "jp"]    # order for name / date
SS_HASH_FILES = True        # send the MD5 of the ROM file if it can be reached locally
SS_MAX_HASH_MB = 200        # larger files are not hashed
SS_NAME_SEARCH = True       # fallback: search by name if hash/file name finds nothing
# Certificate check of the HTTPS connection. Only set it to False if ScreenScraper
# reports "certificate has expired / CERTIFICATE_VERIFY_FAILED" and you trust the
# connection anyway (the login data then go over the net unchecked!).
# Tip: with "pip install certifi" the script uses an up-to-date certificate bundle
# automatically - that often fixes the error without switching off the check.
SS_VERIFY_SSL = True
SS_DELAY = 0.1              # seconds of pause between requests (rate limit)
# ==============================================================================

COL_TITLE, COL_PATH = 0, 4
COL_COMPANY, COL_YEAR, COL_GENRE, COL_RATING, COL_PLAYERS = 6, 7, 8, 9, 17

SEP = b"\xac"
ENC = "cp1252"
EOL = "\r\n"
RATING_TEXT = {5: "5 - Excellent", 4: "4 - Good", 3: "3 - Average", 2: "2 - Poor", 1: "1 - Crap"}
SS_API = "https://api.screenscraper.fr/api2/"
DISC_EXT = {".cue", ".iso", ".chd", ".m3u", ".gdi", ".bin", ".img", ".pbp", ".ccd", ".mdf"}

BASE = os.path.dirname(os.path.abspath(__file__))
XML_FILE = os.path.join(BASE, "gamelist.xml")
LB_FILE = os.path.join(BASE, "launchbox.xml")
LBDB_FILE = os.path.join(BASE, "launchbox_db.json")
ROM_FILE = os.path.join(BASE, "ROMData.dat")
HIS_FILE = os.path.join(BASE, "History.dat")
CACHE_FILE = os.path.join(BASE, "ss_cache.json")


# ------------------------------------------------------------------ helpers
def rom_stem(path):
    """'E:\\roms\\Foo (USA).zip' or './Foo (USA).zip' -> 'Foo (USA)'"""
    name = re.split(r"[\\/]", path.strip())[-1]
    return os.path.splitext(name)[0]


def rom_filename(path):
    return re.split(r"[\\/]", path.strip())[-1]


def clean(s):
    table = {"\u201c": '"', "\u201d": '"', "\u201e": '"', "\u2018": "'",
             "\u2019": "'", "\u2013": "-", "\u2014": "-", "\u2026": "..."}
    for k, v in table.items():
        s = s.replace(k, v)
    return s.encode(ENC, errors="replace").decode(ENC)


def players_text(p):
    p = (p or "").strip()
    if not p:
        return ""
    return "%s Player" % p if p == "1" else "%s Players" % p


def make_game(name, desc, year, developer, publisher, genre, players, rating01):
    """Uniform game dict. rating01 = rating from 0.0 to 1.0 (or None)."""
    try:
        score = RATING_TEXT[min(5, max(1, int(float(rating01) * 5 + 0.5)))]
    except (TypeError, ValueError):
        score = ""
    players = (players or "").strip()
    return {
        "name": clean(name or ""),
        "desc": clean(desc or ""),
        "year": (year or "")[:4],
        "developer": clean(developer or ""),
        "publisher": clean(publisher or ""),
        "genre": clean(genre or ""),
        "players": players_text(players),
        "players_raw": players,
        "rating": score,
        "score": score,
    }


# ------------------------------------------------------------------ gamelist.xml
def load_xml_games():
    games = {}
    if not (USE_GAMELIST and os.path.isfile(XML_FILE)):
        return games

    def txt(g, tag):
        el = g.find(tag)
        return (el.text or "").strip() if el is not None else ""

    for g in ET.parse(XML_FILE).getroot().findall("game"):
        stem = rom_stem(txt(g, "path"))
        rating = txt(g, "rating")
        games[stem] = make_game(txt(g, "name"), txt(g, "desc"), txt(g, "releasedate"),
                                txt(g, "developer"), txt(g, "publisher"), txt(g, "genre"),
                                txt(g, "players"), rating if rating else None)
        games[stem]["src"] = "EmulationStation gamelist.xml"
    return games


# ------------------------------------------------------------------ LaunchBox
def load_launchbox_games():
    """Games of a LaunchBox platform XML (launchbox.xml), key = ROM file name without extension."""
    games = {}
    if not (USE_LAUNCHBOX and os.path.isfile(LB_FILE)):
        return games

    def txt(g, tag):
        el = g.find(tag)
        return (el.text or "").strip() if el is not None else ""

    def number(s):
        try:
            return float(s.replace(",", "."))
        except ValueError:
            return 0.0

    for g in ET.parse(LB_FILE).getroot().findall("Game"):
        stem = rom_stem(txt(g, "ApplicationPath"))
        if not stem:
            continue
        rating = None                              # LaunchBox: 0-5 stars, 0 = no rating
        for tag in ("StarRatingFloat", "CommunityStarRating", "StarRating"):
            v = number(txt(g, tag))
            if v > 0:
                rating = min(5.0, v) / 5.0
                break
        genre = " / ".join(x.strip() for x in txt(g, "Genre").split(";") if x.strip())
        game = make_game(txt(g, "Title"), txt(g, "Notes"), txt(g, "ReleaseDate"),
                         txt(g, "Developer"), txt(g, "Publisher"), genre,
                         txt(g, "MaxPlayers"), rating)
        game["src"] = "LaunchBox"
        game["lb_only"] = True                     # not added to the History.dat on its own
        games.setdefault(stem, game)
    return games


def load_lbdb():
    """{ROM file name without extension (lower case): record} from launchbox_db.json."""
    if not USE_LAUNCHBOX_DB:
        return {}
    try:
        with open(LBDB_FILE, "r", encoding="utf-8") as f:
            return {k.lower(): v for k, v in json.load(f).items()}
    except (OSError, ValueError):
        return {}


def lbdb_game(rec, title):
    """make_game() dict from a record of launchbox_db.json."""
    rating = rec.get("rating")
    g = make_game(rec.get("name") or title, rec.get("overview", ""), str(rec.get("year") or ""), rec.get("developer", ""),
                  rec.get("publisher", ""), rec.get("genre", ""), str(rec.get("players") or ""),
                  (float(rating) / 5.0) if rating else None)
    g["src"] = "LaunchBox database"
    return g


def fill_empty(g, other):
    """Copies the fields that are empty in g from other. True if the year was added."""
    year_added = not g.get("year") and bool(other.get("year"))
    for f in ("desc", "year", "developer", "publisher", "genre", "players", "players_raw", "rating", "score"):
        if not g.get(f) and other.get(f):
            g[f] = other[f]
    return year_added


def merge_local(xml_games, lb_games):
    """gamelist.xml first; LaunchBox fills empty fields and adds the games it alone knows."""
    lower = {k.lower(): k for k in xml_games}
    for stem, lb in lb_games.items():
        key = lower.get(stem.lower())
        if key is None:
            xml_games[stem] = lb
            continue
        g = xml_games[key]
        for f in ("name", "desc", "year", "developer", "publisher", "genre", "players",
                  "players_raw", "rating", "score"):
            if not g.get(f) and lb.get(f):
                g[f] = lb[f]
    return xml_games


# ------------------------------------------------------------------ ScreenScraper
class QuotaExceeded(Exception):
    pass


class SSError(Exception):
    pass


class SSFatal(SSError):
    """Error after which further queries make no sense (certificate, login data)."""


def _pick(items, key, prefs):
    """Choose the best entry from a list [{key: 'us', text: ...}] by preference."""
    if not items:
        return ""
    if isinstance(items, dict):
        return items.get("text", "")
    for p in prefs:
        for it in items:
            if it.get(key) == p:
                return it.get("text", "")
    return items[0].get("text", "")


def ss_parse(jeu):
    """ScreenScraper 'jeu' object -> make_game() dict."""
    name = _pick(jeu.get("noms"), "region", SS_REGIONS)
    desc = _pick(jeu.get("synopsis"), "langue", [SS_LANG, "en"])
    date = _pick(jeu.get("dates"), "region", SS_REGIONS)
    dev = (jeu.get("developpeur") or {}).get("text", "")
    pub = (jeu.get("editeur") or {}).get("text", "")
    players = (jeu.get("joueurs") or {}).get("text", "")
    genres = jeu.get("genres") or []
    names = []
    for g in genres:
        if str(g.get("principale", "0")) == "1":
            n = _pick(g.get("noms"), "langue", [SS_LANG, "en"])
            if n and n not in names:
                names.append(n)
    if not names and genres:
        n = _pick(genres[0].get("noms"), "langue", [SS_LANG, "en"])
        if n:
            names.append(n)
    rating01 = None
    note = (jeu.get("note") or {}).get("text", "")
    if str(note).strip().isdigit():
        rating01 = float(note) / 20.0                  # ScreenScraper: rating from 0-20
    return make_game(name, desc, date, dev, pub, " / ".join(names), players, rating01)


def parse_json(body):
    """Parse JSON tolerantly: ScreenScraper sometimes sends raw line breaks/tabs in texts
    (strict=False) or PHP warnings before/after the JSON."""
    try:
        return json.loads(body, strict=False)
    except ValueError:
        a, b = body.find("{"), body.rfind("}")
        if a != -1 and b > a:
            try:
                return json.loads(body[a:b + 1], strict=False)
            except ValueError:
                pass
        raise SSError("Answer from ScreenScraper not readable: " + body.strip()[:120].replace("\n", " "))


def ss_request(endpoint, **params):
    q = {"devid": SS_DEVID, "devpassword": SS_DEVPASSWORD, "softname": SS_SOFTNAME,
         "output": "json"}
    if SS_USER:
        q["ssid"], q["sspassword"] = SS_USER, SS_PASSWORD
    q.update({k: v for k, v in params.items() if v not in (None, "", 0)})
    url = SS_API + endpoint + "?" + urllib.parse.urlencode(q)
    req = urllib.request.Request(url, headers={"User-Agent": SS_SOFTNAME})
    if not SS_VERIFY_SSL:
        ctx = ssl._create_unverified_context()
    else:
        try:                                   # optional: current CA bundle (pip install certifi)
            import certifi
            ctx = ssl.create_default_context(cafile=certifi.where())
        except ImportError:
            ctx = None
    for attempt in range(3):
        try:
            with urllib.request.urlopen(req, timeout=40, context=ctx) as r:
                body = r.read().decode("utf-8", errors="replace")
            break
        except urllib.error.HTTPError as e:
            if e.code in (430, 431):
                raise QuotaExceeded("daily limit at ScreenScraper reached (HTTP %d)" % e.code)
            if e.code == 404:
                return None                                  # not found
            if e.code in (401, 403):
                raise SSFatal("login data refused (HTTP %d) - check SS_DEVID/SS_DEVPASSWORD/"
                              "SS_USER/SS_PASSWORD" % e.code)
            if e.code in (429, 423, 500, 502, 503) and attempt < 2:
                time.sleep(5 * (attempt + 1))                # server busy -> wait
                continue
            raise SSError("HTTP %d from ScreenScraper" % e.code)
        except (urllib.error.URLError, ssl.SSLError) as e:
            reason = getattr(e, "reason", e)
            if isinstance(reason, ssl.SSLError) or isinstance(e, ssl.SSLError):
                raise SSFatal("SSL certificate error (%s). Check the date/time of the PC and whether "
                              "https://api.screenscraper.fr opens in the browser. If the "
                              "certificate has expired on the server, you can set "
                              "SS_VERIFY_SSL = False in the settings part." % reason)
            if attempt < 2:
                time.sleep(3)
                continue
            raise SSError("no connection to ScreenScraper: %s" % reason)
    if not body.strip().startswith("{"):                     # errors sometimes come as plain text
        low = body.lower()
        if "quota" in low or "maximum" in low:
            raise QuotaExceeded(body.strip()[:150])
        if "non trouv" in low or "not found" in low:
            return None
        raise SSError("unexpected answer: " + body.strip()[:150])
    return parse_json(body).get("response", {})


def file_hashes(path):
    """(md5, size) of the local file or (None, None)."""
    if not (SS_HASH_FILES and path and os.path.isfile(path)):
        return None, None
    if os.path.splitext(path)[1].lower() in (".m3u", ".cue"):
        return None, None
    size = os.path.getsize(path)
    if size > SS_MAX_HASH_MB * 1024 * 1024:
        return None, None
    h = hashlib.md5()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest(), size


def search_term(name):
    """Name without (...) and [...] for the name search."""
    return re.sub(r"\s*[\(\[][^)\]]*[\)\]]", "", name).strip()


def ss_lookup(path, title=""):
    """Look up a game at ScreenScraper. Returns a make_game() dict or None.
    The name search tries the title of the ROMData.dat first (helps with MAME short
    names like 'blckjack'), then the file name."""
    fname = rom_filename(path)
    ext = os.path.splitext(fname)[1].lower()
    md5, size = file_hashes(path)
    resp = ss_request("jeuInfos.php", systemeid=SS_SYSTEM_ID, romtype="iso" if ext in DISC_EXT else "rom",
                      romnom=fname, md5=md5, romtaille=size)
    time.sleep(SS_DELAY)
    jeu = (resp or {}).get("jeu")
    if jeu:
        return ss_parse(jeu)
    if SS_NAME_SEARCH:
        terms = []
        for name in (title, rom_stem(path)):
            term = search_term(name or "")
            if term and term.lower() not in [x.lower() for x in terms]:
                terms.append(term)
        for term in terms:
            resp = ss_request("jeuRecherche.php", systemeid=SS_SYSTEM_ID, recherche=term)
            time.sleep(SS_DELAY)
            for jeu in (resp or {}).get("jeux") or []:
                if jeu and jeu.get("noms"):
                    return ss_parse(jeu)
    return None


def load_cache():
    """Remembered answers. Games that were not found are asked again in the next run."""
    try:
        return {k: v for k, v in json.load(open(CACHE_FILE, encoding="utf-8")).items() if v}
    except (OSError, ValueError):
        return {}


def save_cache(cache):
    with open(CACHE_FILE, "w", encoding="utf-8") as f:
        json.dump(cache, f, ensure_ascii=False, indent=1)


# ------------------------------------------------------------------ ROMData.dat
def read_romdata():
    lines = open(ROM_FILE, "rb").read().split(b"\r\n")
    rows = []
    for i, line in enumerate(lines):
        cols = line.split(SEP)
        if i > 0 and len(cols) > COL_PLAYERS:
            path = cols[COL_PATH].decode(ENC)
            title = cols[COL_TITLE].decode(ENC)
            complete = all(cols[c].strip() for c in
                           (COL_COMPANY, COL_YEAR, COL_GENRE, COL_RATING, COL_PLAYERS))
            rows.append({"idx": i, "title": title, "path": path, "complete": complete,
                         "stem": rom_stem(path) or title})
    return lines, rows


def write_romdata(lines, rows, games):
    for r in rows:
        g = games.get(r["key"]) if r.get("key") else None
        only_empty = False
        if not g and r.get("fill_only"):        # skipped game: only fill empty fields
            g, only_empty = r["fill_only"], True
        if not g:
            continue
        cols = lines[r["idx"]].split(SEP)
        values = {COL_COMPANY: g[COMPANY_FIELD], COL_YEAR: g["year"], COL_GENRE: g["genre"],
                  COL_RATING: g["rating"], COL_PLAYERS: g["players"]}
        for idx, val in values.items():
            if val and not (only_empty and cols[idx].strip()):
                cols[idx] = val.encode(ENC, errors="replace")
        lines[r["idx"]] = SEP.join(cols)
    if not os.path.exists(ROM_FILE + ".bak"):
        shutil.copy2(ROM_FILE, ROM_FILE + ".bak")
    open(ROM_FILE, "wb").write(b"\r\n".join(lines))


# ------------------------------------------------------------------ History.dat
def read_history_names():
    """All $info= names of the existing History.dat (lower case)."""
    names = set()
    if not os.path.isfile(HIS_FILE):
        return names
    for line in open(HIS_FILE, "rb").read().decode(ENC, errors="replace").splitlines():
        if line.startswith("$info="):
            n = line[6:].strip()
            if n.endswith(","):
                n = n[:-1]
            names.add(n.strip().lower())
    return names


TECH = "- TECHNICAL -"
TECH_FIELDS = (("Genre", "genre"), ("Developer", "developer"), ("Publisher", "publisher"),
               ("Players", "players_raw"), ("Score", "score"))
HEAD_LINE = re.compile(r"(?P<name>.*?)(?: \((?P<year>\d{4})\))?(?: \(c\)(?: (?P<cyear>\d{4})(?= |$))?(?P<rest>.*))?$")


def parse_entry(lines):
    """Positions of the parts of a History.dat entry written by this script (lines = from $info
    to before the next $info). None for entries in another format."""
    text = [z.strip() for z in lines]
    if len(text) < 3 or text[1] != "$bio" or text.count(TECH) != 1:
        return None
    tech = text.index(TECH)
    head = next((i for i in range(2, tech) if text[i]), None)
    if head is None:
        return None
    fields, last = {}, None
    for i in range(tech + 1, len(text)):
        if text[i] == "$end":
            last = i
            break
        if text[i]:
            key, sep, value = text[i].partition(" :")
            if not sep or key not in dict(TECH_FIELDS):
                return None
            fields[key] = (i, value.strip())
    if last is None or "Genre" not in fields:
        return None
    return {"head": head, "tech": tech, "fields": fields, "desc": any(text[head + 1:tech])}


def head_parts(line):
    """{'name', 'year', 'developer', 'publisher'} of the headline 'Name (year) (c) year dev / pub'."""
    m = HEAD_LINE.match(line.strip())
    dev, _, pub = (" " + (m.group("rest") or "").strip() + " ").partition(" / ")
    return {"name": m.group("name"), "year": m.group("year") or m.group("cyear") or "",
            "developer": dev.strip(), "publisher": pub.strip()}


def headline(name, year, developer, publisher):
    head = ("%s %s" % (name, "(%s)" % year if year else "")).strip()
    company = ""
    if year or developer or publisher:
        company = re.sub(r"\s+", " ", "(c) %s %s / %s" % (year, developer, publisher)).strip()
    return ("%s %s" % (head, company)).strip()


def entry_complete(lines):
    """True if nothing can be added to the entry (also for entries in another format)."""
    p = parse_entry(lines)
    return p is None or bool(p["desc"] and head_parts(lines[p["head"]])["year"]
                             and all(p["fields"].get(k, (0, ""))[1] for k, _ in TECH_FIELDS))


def fill_entry(lines, g):
    """The entry with the information of g that it does not have yet; nothing is overwritten.
    Returns the lines (the same list if there is nothing to add)."""
    p = parse_entry(lines)
    if p is None:
        return lines
    eol = "\r" if lines[0].endswith("\r") else ""
    new = list(lines)
    # from the bottom to the top, so that the positions above stay right
    at = {k: i for k, (i, _) in p["fields"].items()}
    known = {k: v for k, (_, v) in p["fields"].items()}
    for n, (key, source) in reversed(list(enumerate(TECH_FIELDS))):
        value = g.get(source)
        if known.get(key) or not value:
            continue
        line = "%s : %s %s" % (key, value, eol)
        if key in at:
            new[at[key]] = line
        else:                                  # below the field before it
            new.insert(max(at[k] for k, _ in TECH_FIELDS[:n] if k in at) + 1, line)
        known[key] = value
    if not p["desc"] and g.get("desc"):
        new[p["tech"]:p["tech"]] = [z.strip() + eol for z in g["desc"].splitlines()] + [" " + eol] * 2
    h = head_parts(lines[p["head"]])
    add = {"year": g.get("year"), "developer": known.get("Developer"), "publisher": known.get("Publisher")}
    if any(v and not h[k] for k, v in add.items()):
        h.update({k: v for k, v in add.items() if v and not h[k]})
        new[p["head"]] = headline(**h) + " " + eol
    return lines if new == lines else new


class History:
    """The existing History.dat (merge): its entries by name, to add missing information."""

    def __init__(self):
        self.blocks, self.index, self.changed = [], {}, set()
        if not os.path.isfile(HIS_FILE):
            return
        text = open(HIS_FILE, "rb").read().decode(ENC, errors="surrogateescape")
        block = []
        for line in text.split("\n"):
            if line.startswith("$info="):
                self.blocks.append(block)
                block = []
            block.append(line)
        self.blocks.append(block)
        for i, block in enumerate(self.blocks):
            if block and block[0].startswith("$info="):
                name = block[0][6:].strip()
                name = name[:-1] if name.endswith(",") else name
                self.index.setdefault(name.strip().lower(), i)

    def numbers(self, row):
        """The entries of a ROMData line (its title and its ROM name)."""
        found = {self.index.get(n.strip().lower()) for n in (row["title"], row["stem"])}
        return [i for i in found if i is not None]

    def complete(self, row):
        return all(entry_complete(self.blocks[i]) for i in self.numbers(row))

    def fill(self, row, sources):
        for i in self.numbers(row):
            for g in sources:
                new = fill_entry(self.blocks[i], g)
                if new is not self.blocks[i]:
                    self.blocks[i] = new
                    self.changed.add(i)

    def save(self):
        if self.changed:
            if not os.path.exists(HIS_FILE + ".bak"):
                shutil.copy2(HIS_FILE, HIS_FILE + ".bak")
            text = "\n".join(line for block in self.blocks for line in block)
            with open(HIS_FILE, "wb") as f:
                f.write(text.encode(ENC, errors="surrogateescape"))


def romdata_game(line):
    """The information of a ROMData line for its History.dat entry (without the company: it can
    be the developer or the publisher)."""
    cols = [clean(c.decode(ENC, errors="replace")).strip() for c in line.split(SEP)]
    players = re.sub(r"\s*Players?$", "", cols[COL_PLAYERS])
    year = cols[COL_YEAR] if re.fullmatch(r"\d{4}", cols[COL_YEAR]) else ""
    score = cols[COL_RATING] if cols[COL_RATING] in RATING_TEXT.values() else ""
    return {"year": year, "genre": cols[COL_GENRE], "players_raw": players, "score": score}


def build_history(games, rows, used_sources):
    header = [
        "## History.dat - generated by fill_quickplay.py",
        "## All information in this file was taken from: "
        + (HISTORY_SOURCE_TEXT or " / ".join(used_sources)) + ".",
    ]
    merge = HISTORY_MODE == "merge" and os.path.isfile(HIS_FILE)
    entries, seen, dups = [], (read_history_names() if merge else set()), []
    done = {r["key"] for r in rows if r.get("key")}
    items = [(r["key"], r["title"]) for r in rows if r.get("key") and not r.get("in_hist")]
    items += [(k, k) for k in games if k not in done]
    for stem, title in items:
        g = games[stem]
        names = [title] if title == stem else [title, stem]
        head = headline(g["name"] or stem, g["year"], g["developer"], g["publisher"])
        e = ["$info=@@,", "$bio", " ", " ", head + " ", " ", " "]
        if g["desc"]:
            e += [p.strip() for p in g["desc"].splitlines()] + [" ", " "]
        e += ["- TECHNICAL - ", " ", "Genre : %s " % g["genre"]]
        if g["developer"]:
            e.append("Developer : %s " % g["developer"])
        if g["publisher"]:
            e.append("Publisher : %s " % g["publisher"])
        if g["players_raw"]:
            e.append("Players : %s " % g["players_raw"])
        if g["score"]:
            e.append("Score : %s " % g["score"])
        e += [" ", " ", "$end", "", ""]
        for nm in names:                       # a separate entry for each name
            k = nm.strip().lower()
            if k in seen:                      # duplicate check: $info name already there
                dups.append(nm)
                continue
            seen.add(k)
            entries.append([e[0].replace("@@", nm)] + e[1:])
    body = [line for e in entries for line in e]
    if os.path.exists(HIS_FILE) and not os.path.exists(HIS_FILE + ".bak"):
        shutil.copy2(HIS_FILE, HIS_FILE + ".bak")
    if merge:
        if entries:
            old = open(HIS_FILE, "rb").read()
            old = old.rstrip(b"\r\n") + b"\r\n\r\n"
            with open(HIS_FILE, "wb") as f:
                f.write(old + EOL.join(body).encode(ENC, errors="replace"))
        return len(entries)
    content = EOL.join(header + [""] + body)
    with open(HIS_FILE, "wb") as f:
        f.write(content.encode(ENC, errors="replace"))
    if dups:
        print("History.dat : %d duplicate entries skipped:" % len(dups))
        for d in dups:
            print("   = " + d)
    return len(entries)


# ------------------------------------------------------------------ main
def main():
    if SOURCE_MODE not in ("xml", "xml_then_screenscraper", "screenscraper"):
        sys.exit("invalid SOURCE_MODE: " + SOURCE_MODE)
    if not os.path.isfile(ROM_FILE):
        sys.exit("file missing: " + ROM_FILE)
    use_xml = SOURCE_MODE in ("xml", "xml_then_screenscraper")
    use_ss = SOURCE_MODE in ("xml_then_screenscraper", "screenscraper")
    local = [f for f, use in ((XML_FILE, USE_GAMELIST), (LB_FILE, USE_LAUNCHBOX), (LBDB_FILE, USE_LAUNCHBOX_DB))
             if use]
    if SOURCE_MODE == "xml" and not any(os.path.isfile(f) for f in local):
        sys.exit("file missing: " + (" or ".join(local) or "no local file is switched on (USE_GAMELIST ...)"))
    if use_ss and not (SS_DEVID and SS_DEVPASSWORD):
        sys.exit("For ScreenScraper please enter SS_DEVID and SS_DEVPASSWORD in the settings part.")

    xml_games = merge_local(load_xml_games(), load_launchbox_games()) if use_xml else {}
    if use_xml:
        n_lb = sum(1 for g in xml_games.values() if g.get("src") == "LaunchBox")
        if USE_LAUNCHBOX and os.path.isfile(LB_FILE):
            print("launchbox.xml: %d games (only there: %d)" % (len(load_launchbox_games()), n_lb))
    xml_lower = {k.lower(): k for k in xml_games}
    lines, rows = read_romdata()
    cache = load_cache() if use_ss else {}
    if use_ss:
        atexit.register(save_cache, cache)    # save also on Ctrl+C / error
    games, miss, used = {}, [], set()
    ss_stop = False
    ss_new = 0

    hist_known = read_history_names() if HISTORY_MODE == "merge" else set()
    history = History() if HISTORY_MODE == "merge" else None
    only_new = ONLY_NEW and HISTORY_MODE == "merge"
    if ONLY_NEW and not only_new:
        print("ONLY_NEW is ignored: it only works with HISTORY_MODE = \"merge\".")
    elif only_new:
        print("Only games without an entry in the History.dat are scraped.")
    skipped = 0
    in_hist_n = 0
    for r in rows:
        stem = r["stem"]
        r["in_hist"] = bool(hist_known) and (r["title"].strip().lower() in hist_known
                                             or stem.strip().lower() in hist_known)
        if r["in_hist"]:
            in_hist_n += 1
            if only_new or (r["complete"] and not ROMDATA_UPDATE_EXISTING and history.complete(r)):
                skipped += 1                  # history there (and ROMData line complete)
                r["skip"] = True
                continue
        key = stem if stem in xml_games else xml_lower.get(stem.lower())
        if key:
            games[stem] = xml_games[key]
            r["key"] = stem
            used.add(xml_games[key].get("src") or "EmulationStation gamelist.xml")
            continue
        if use_ss:
            if stem in cache:
                g = cache[stem]
            elif ss_stop:
                g = None
            else:
                try:
                    g = ss_lookup(r["path"], r["title"])
                    cache[stem] = g
                    ss_new += 1
                    print("  ScreenScraper: %s -> %s" % (stem, "found" if g else "not found"))
                except QuotaExceeded as e:
                    print("  ! %s - further queries stopped, the matches so far stay "
                          "in the cache (start again tomorrow)." % e)
                    ss_stop = True
                    g = None
                except SSFatal as e:
                    print("  ! %s - further queries stopped." % e)
                    ss_stop = True
                    g = None
                except SSError as e:
                    print("  ! %s: %s" % (stem, e))
                    g = None
                if ss_new % 10 == 0:
                    save_cache(cache)
            if g:
                games[stem] = g
                r["key"] = stem
                used.add("ScreenScraper (screenscraper.fr)")
                continue
        miss.append("%s  (ROM: %s)" % (r["title"], stem))

    # LaunchBox database: fills empty fields (year, players ...); with local files only it
    # also gives a line for games no other source knows
    lbdb = load_lbdb()
    if lbdb:
        n_fill = n_year = n_new = 0
        for r in rows:
            if r.get("skip"):
                continue
            stem = r["stem"]
            rec = lbdb.get(stem.lower())
            if not rec:
                continue
            dbg = lbdb_game(rec, r["title"])
            if r.get("key"):
                games[stem] = g = dict(games[stem])
                before = dict(g)
                n_year += fill_empty(g, dbg)
                n_fill += g != before
            else:                         # no other source knows this game
                games[stem] = dbg
                r["key"] = stem
                n_new += 1
                n_year += bool(dbg["year"])
                used.add("LaunchBox database")
        print("LaunchBox database: %d games completed, %d years added, %d games only from the database"
              % (n_fill, n_year, n_new))
        if n_fill:
            used.add("LaunchBox database")

    # skipped games (only new games / already complete): the local sources still fill the
    # empty fields of their ROMData line - no requests, the History.dat stays as it is
    n_local = 0
    for r in rows:
        if not r.get("skip"):
            continue
        stem = r["stem"]
        key = stem if stem in xml_games else xml_lower.get(stem.lower())
        g = dict(xml_games[key]) if key else None
        rec = lbdb.get(stem.lower()) if lbdb else None
        if rec:
            dbg = lbdb_game(rec, r["title"])
            if g:
                fill_empty(g, dbg)
            else:
                g = dbg
        if g:
            r["fill_only"] = g
            n_local += 1
    if n_local:
        print("Skipped games: %d get empty ROMData fields from the local files" % n_local)

    # missing years from ScreenScraper
    if SS_FILL_MISSING_YEAR:
        def row_year_missing(r):
            if r.get("key"):
                return not games[r["stem"]].get("year")
            if r.get("skip"):                  # skipped game: year column of its line still empty?
                cols = lines[r["idx"]].split(SEP)
                return not cols[COL_YEAR].strip() and not (r.get("fill_only") or {}).get("year")
            return False
        need = [r for r in rows if row_year_missing(r)]
        if not (SS_DEVID and SS_DEVPASSWORD):
            print("SS_FILL_MISSING_YEAR: no ScreenScraper login (SS_DEVID / SS_DEVPASSWORD) - skipped.")
        elif need:
            if not use_ss:
                cache = load_cache()
                atexit.register(save_cache, cache)
            print("ScreenScraper: asking for the year of %d games ..." % len(need))
            n_year = 0
            for r in need:
                stem = r["stem"]
                if stem in cache:
                    g2 = cache[stem]
                elif ss_stop:
                    break
                else:
                    try:
                        g2 = ss_lookup(r["path"], r["title"])
                        cache[stem] = g2
                        ss_new += 1
                    except (QuotaExceeded, SSFatal) as e:
                        print("  ! %s - further queries stopped." % e)
                        ss_stop = True
                        break
                    except SSError as e:
                        print("  ! %s: %s" % (stem, e))
                        g2 = None
                    if ss_new % 10 == 0:
                        save_cache(cache)
                if g2 and g2.get("year"):
                    if r.get("key"):
                        games[stem] = g = dict(games[stem])
                    else:                          # skipped game: only its empty ROMData fields
                        r["fill_only"] = g = dict(r.get("fill_only") or {})
                        fill_empty(g, g2)
                    n_year += 1
                    print("  year %s: %s" % (g["year"], stem))
            if n_year:
                used.add("ScreenScraper (screenscraper.fr)")
            print("ScreenScraper: year added for %d of %d games" % (n_year, len(need)))
    miss = ["%s  (ROM: %s)" % (r["title"], r["stem"]) for r in rows if not r.get("key") and not r.get("skip")]

    if use_ss or cache:
        save_cache(cache)
    if HISTORY_MODE == "merge" and rows and skipped == len(rows) and not any(r.get("fill_only") for r in rows):
        if only_new:
            print("Nothing to do: all %d ROMs are in the History.dat already." % skipped)
        else:
            print("Nothing to do: all %d ROMs are complete in ROMData.dat and in the History.dat." % skipped)
        return
    add_to_history = HISTORY_MODE == "merge" and not only_new and in_hist_n
    if not games and not xml_games and not add_to_history and not any(r.get("fill_only") for r in rows):
        sys.exit("No information received - ROMData.dat and History.dat were NOT changed.")
    write_romdata(lines, rows, games)
    # games only in the XML (not in ROMData) also go into the History.dat
    for k, g in xml_games.items():
        if k not in games and not g.get("lb_only"):
            games[k] = g
            used.add("EmulationStation gamelist.xml")
    n = build_history(games, rows, sorted(used) or ["-"])
    # add what is missing in the entries, from the sources and then from the ROMData.dat
    n_added = 0
    if HISTORY_MODE == "merge" and not only_new:
        known, history = len(history.blocks), History()      # the new entries are at the end
        for r in rows:
            g = (games.get(r["key"]) if r.get("key") else None) or r.get("fill_only")
            history.fill(r, [s for s in (g, romdata_game(lines[r["idx"]])) if s])
        history.save()
        n_added = sum(1 for i in history.changed if i < known)

    print("ROMData.dat : %d of %d lines filled" % (sum(1 for r in rows if r.get("key") or r.get("fill_only")),
                                                 len(rows)))
    if ss_stop:
        print("   ! ScreenScraper queries stopped early: %d ROMs without information (see the message above)." % len(miss))
    else:
        for m in miss:
            print("   ! no information found for ROM: " + m)
    for k in xml_games:
        if xml_games[k].get("lb_only"):
            continue
        if k not in {r.get("key") for r in rows} and k.strip().lower() not in hist_known:
            print("   ! not in ROMData.dat (only in History.dat): " + k)
    if HISTORY_MODE == "merge":
        print("History.dat : %d ROMs already there (%s), %d new entries appended"
              % (in_hist_n, "unchanged, not scraped" if only_new else
                 "missing information added to %d entries" % n_added, n))
    else:
        print("History.dat : %d entries written" % n)


if __name__ == "__main__":
    main()
