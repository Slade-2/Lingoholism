#!/usr/bin/env python3
"""Reproducible, offline-after-download ECDICT -> read-only SQLite build."""
import argparse, csv, hashlib, json, pathlib, sqlite3, urllib.request
REVISION = 'bc015ed2e24a7abef49fc6dbbb7fe32c1dadaf8b'
ROOT = pathlib.Path(__file__).resolve().parents[1]
def main():
    p = argparse.ArgumentParser()
    p.add_argument('--csv', type=pathlib.Path)
    p.add_argument('--output', type=pathlib.Path, default=ROOT/'DictionaryData/ecdict.sqlite')
    args = p.parse_args()
    args.output.parent.mkdir(parents=True, exist_ok=True)
    source = args.csv or args.output.parent/'ecdict.csv'
    if not source.exists():
        urllib.request.urlretrieve(f'https://raw.githubusercontent.com/skywind3000/ECDICT/{REVISION}/ecdict.csv', source)
    digest = hashlib.sha256(source.read_bytes()).hexdigest()
    expected = json.loads((ROOT/'Resources/dictionary-manifest.json').read_text()) if (ROOT/'Resources/dictionary-manifest.json').exists() else {}
    if not args.csv and expected.get('sha256') and digest != expected['sha256']:
        raise SystemExit('ECDICT CSV checksum mismatch')
    temp = args.output.with_suffix('.building')
    if temp.exists(): temp.unlink()
    db = sqlite3.connect(temp)
    db.executescript('''PRAGMA journal_mode=OFF; PRAGMA synchronous=OFF;
    CREATE TABLE entries(word TEXT PRIMARY KEY COLLATE NOCASE,phonetic TEXT,pos TEXT,translation TEXT,definition TEXT,exchange TEXT);
    CREATE TABLE forms(form TEXT NOT NULL,lemma TEXT NOT NULL,priority INTEGER NOT NULL,PRIMARY KEY(form,lemma));
    CREATE TABLE metadata(key TEXT PRIMARY KEY,value TEXT NOT NULL);''')
    with source.open(encoding='utf-8-sig',newline='') as f:
        for row in csv.DictReader(f):
            word = row['word'].strip().lower()
            if not word: continue
            fields = [row.get(k,'').replace('\\n','\n') for k in ['phonetic','pos','translation','definition','exchange']]
            db.execute('INSERT OR IGNORE INTO entries VALUES(?,?,?,?,?,?)', [word]+fields)
            for item in row.get('exchange','').split('/'):
                kind, _, values = item.partition(':')
                if kind == '0':
                    for lemma in values.split(','):
                        if lemma and lemma.lower()!=word:
                            db.execute('INSERT OR REPLACE INTO forms VALUES(?,?,0)',(word,lemma.lower()))
                elif kind in ['p','d','i','3','r','t','s']:
                    for form in values.split(','):
                        if form and form.lower()!=word:
                            db.execute('INSERT OR IGNORE INTO forms VALUES(?,?,1)',(form.lower(),word))
    db.execute('INSERT INTO metadata VALUES(?,?)',('version',f'ECDICT {REVISION[:12]}'))
    db.execute('INSERT INTO metadata VALUES(?,?)',('source_sha256',digest))
    count = db.execute('SELECT COUNT(*) FROM entries').fetchone()[0]
    db.commit(); db.execute('VACUUM'); db.close()
    if args.output.exists(): args.output.chmod(0o644)
    temp.replace(args.output); args.output.chmod(0o444)
    manifest = dict(repository='https://github.com/skywind3000/ECDICT',revision=REVISION,sha256=digest,entries=count,license='MIT')
    if not args.csv: (ROOT/'Resources/dictionary-manifest.json').write_text(json.dumps(manifest,indent=2)+'\n')
    print(json.dumps(manifest,indent=2))
if __name__ == '__main__': main()
