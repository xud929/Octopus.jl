"""Build a disposable public search index. The reader can also run in memory."""
import json
import re
import sqlite3

from catalog import digest, headings, markdown, read, references, require, slug, tracked
from graph import pilot

SCHEMA = """
CREATE VIRTUAL TABLE search USING fts5(path, anchor, title, body, tokenize='unicode61 tokenchars _');
CREATE TABLE node(id TEXT PRIMARY KEY, value TEXT NOT NULL);
CREATE TABLE edge(src TEXT, rel TEXT, dst TEXT, PRIMARY KEY(src,rel,dst));
CREATE TABLE ref(path TEXT, line INTEGER, relation TEXT, target TEXT, fragment TEXT);
CREATE TABLE lesson(id TEXT PRIMARY KEY, path TEXT NOT NULL, anchor TEXT NOT NULL);
CREATE TABLE meta(key TEXT PRIMARY KEY, value TEXT NOT NULL);
"""


def sections(text):
    lines = text.splitlines(keepends=True)
    hs = list(headings(text))
    for i, (line, level, title, anchor) in enumerate(hs):
        end = hs[i + 1][0] - 1 if i + 1 < len(hs) else len(lines)
        yield anchor, title, "".join(lines[line - 1 : end])


def check_public(text, forbidden=()):
    # An optional synthetic canary lets a caller test the actual output
    # boundary without ever opening the user's personal notes.
    import os

    if marker := os.environ.get("OCTOPUS_AGENT_CANARY"):
        forbidden = [*forbidden, marker]
    require(
        not re.search(r"(?<![\w/])/?local[/\\]", text, re.I)
        and not any(marker in text for marker in forbidden),
        "private material in public output",
    )
    return text


def build(db, graph, docs, files):
    db.executescript(SCHEMA)
    # Index every document and file name. No crawling ignored directories,
    # following links into user files or indexing arbitrary log payloads.
    for path in sorted(files):
        check_public(path)
        if path not in docs:
            if path.startswith("docs/"):
                db.execute("INSERT INTO search VALUES(?,?,?,?)", (path, "", path.rsplit("/", 1)[-1], ""))
            continue
        text = docs[path]
        require(
            "## Open questions from studies" not in text or path != "docs/todo.md",
            "study section pending migration",
        )
        # The frozen plan describes the private boundary with a literal path.
        text = re.sub(r"(?<![\w/])/?local/[\w/.-]*", "[excluded]", text)
        check_public(text)
        blocks = list(sections(text))
        if path.startswith("docs/experiences/"):
            ids = re.findall(r"^<!-- (L\d+) -->\n## (.+)$", text, re.M)
            db.executemany("INSERT INTO lesson VALUES(?,?,?)", ((k, path, slug(t)) for k, t in ids))
        if not blocks or not text.startswith("#"):
            db.execute("INSERT INTO search VALUES(?,?,?,?)", (path, "", path, text.split("\n#", 1)[0]))
        db.executemany("INSERT INTO search VALUES(?,?,?,?)", ((path, *s) for s in blocks))
    db.executemany(
        "INSERT INTO ref VALUES(?,?,?,?,?)",
        ((p, line, rel, dest, a) for rel, p, line, dest, a in references(docs, files)),
    )
    require(
        not db.execute("SELECT 1 FROM ref WHERE relation='broken'").fetchone(),
        "unresolved document links",
    )
    check_public(graph.export())
    db.executemany("INSERT INTO node VALUES(?,?)", ((k, json.dumps(v)) for k, v in graph.nodes.items()))
    db.executemany("INSERT INTO edge VALUES(?,?,?)", sorted(graph.edges))
    db.execute("INSERT INTO meta VALUES(?,?)", ("graph", digest(graph.export())))
    db.commit()


def search(db, query, limit=12):
    # Handle literal titles and historical heading fragments before full text.
    term = query.split("#")[-1]
    exact = db.execute(
        """SELECT path,anchor,title FROM search
        WHERE title = ? COLLATE NOCASE OR (anchor = ? AND anchor != '')
        ORDER BY path LIKE 'docs/experiences/%' DESC, path LIMIT ?""",
        (term, slug(term), limit),
    ).fetchall()
    if exact:
        return exact
    phrase = '"' + term.replace('"', '""') + '"'
    return db.execute(
        """SELECT path,anchor,title FROM search WHERE search MATCH ?
        ORDER BY bm25(search, 2, 1, 8, 1), path LIMIT ?""",
        (phrase, limit),
    ).fetchall()


def walk(db, term):
    rows = db.execute("SELECT id,value FROM node").fetchall()
    matches = [
        key for key, value in rows if term.lower() in (key.lower(), json.loads(value)["title"].lower())
    ]
    if not matches:
        matches = [key for key, value in rows if term.lower() in (key + " " + value).lower()]
    require(matches, "unknown graph subject")
    subjects = [(None, "subject", key, value) for key, value in rows if key in matches]
    return (
        subjects
        + db.execute(
            """
        WITH RECURSIVE reach(id) AS (
          SELECT id FROM node WHERE id IN (SELECT value FROM json_each(?))
          UNION SELECT e.dst FROM reach JOIN edge e ON reach.id=e.src
        )
        SELECT e.src,e.rel,e.dst,n.value FROM reach r JOIN edge e ON e.src=r.id
        JOIN node n ON n.id=e.dst ORDER BY e.src,e.rel,e.dst""",
            (json.dumps(matches),),
        ).fetchall()
    )


def signature(files, docs, graph):
    payload = [graph.export(), *sorted(files), *(digest(docs[p]) for p in sorted(docs))]
    return digest("\0".join(payload))


def index(directory, persist=False, environment=None):
    import os
    import tempfile

    graph = pilot(environment)
    docs, files = markdown(), tracked()
    key = signature(files, docs, graph)
    path = directory / "library.sqlite"
    if not persist:
        if path.is_file():
            db = sqlite3.connect(path.as_uri() + "?mode=ro", uri=True)
            try:
                if db.execute("SELECT value FROM meta WHERE key='signature'").fetchone() == (key,):
                    return db
            except sqlite3.DatabaseError:
                # A truncated cache can be ignored. Queries must not repair it on disk.
                pass
            db.close()
        db = sqlite3.connect(":memory:")
        build(db, graph, docs, files)
        return db
    directory.mkdir(mode=0o700, exist_ok=True)
    fd, temp = tempfile.mkstemp(dir=directory)
    os.close(fd)
    try:
        db = sqlite3.connect(temp)
        try:
            build(db, graph, docs, files)
            db.execute("INSERT INTO meta VALUES('signature',?)", (key,))
            db.commit()
        finally:
            db.close()
        os.replace(temp, path)
    finally:
        if os.path.exists(temp):
            os.unlink(temp)
    return sqlite3.connect(path.as_uri() + "?mode=ro", uri=True)


def results(db, term):
    if re.fullmatch(r"L\d+", term):
        return db.execute(
            """SELECT path,anchor,title FROM search JOIN lesson
                             USING(path,anchor) WHERE lesson.id=?""",
            (term,),
        ).fetchall()
    return search(db, term)


def describe(db, term):
    for path, anchor, title in results(db, term):
        result = dict(title=title, source=path + ("#" + anchor if anchor else ""))
        row = db.execute("SELECT id FROM lesson WHERE path=? AND anchor=?", (path, anchor)).fetchone()
        if row:
            result["id"] = row[0]
            # Supersession notices live with the topic. Return them even
            # when a deep link jumps past the introduction.
            intro = read(path).split("<!--", 1)[0]
            notes = [s for s in intro.splitlines() if row[0] in s]
            if notes:
                result["review"] = notes
        yield result
