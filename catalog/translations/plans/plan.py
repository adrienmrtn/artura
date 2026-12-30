"""Lesson plans: written once in English notes, then used by the author of every language.

  python3 plans/plan.py build                      plans/<slug>.txt -> plans/json/<slug>.json (what the authors read)
  python3 plans/plan.py check <lang> <slug> [...]  usual build.py checks, then length compared with the plan (warnings)

<slug>.txt: '# ' lines are notes on the whole lesson, then one line per string of the English lesson, in its order
(teaser, blocks, quiz, true/false). Line = [role |] point ; point ; ... [=> how the block must end].
Target lengths, block types, right answers and truth values are taken from the English lesson, never typed by hand.
"""
import glob, json, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
TR = os.path.dirname(HERE)
sys.path.insert(0, TR)
import build  # noqa: E402

LABEL = re.compile(r'(\.title|\.label)$')
SLACK = {'he': (0.6, 1.2), 'ar': (0.65, 1.3), 'ja': (0.3, 1.0), 'zh': (0.2, 0.8), 'zh-Hant': (0.2, 0.8), 'ko': (0.35, 1.0)}  # compact scripts


def parse(line, path, english):
    if LABEL.search(path):
        return {'means': line}
    if re.search(r'\.(question|options\[\d+\])$', path) or re.match(r'\.facts\[\d+\]\.text$', path):
        return {'says': line}
    p = {}
    line, _, end = line.partition(' => ')
    if ' | ' in line:
        p['role'], line = line.split(' | ', 1)
    p['points'] = [x.strip() for x in line.split(' ; ')]
    if end:
        p['ends_on'] = end.strip()
    p['chars'] = len(re.sub(r' \([^)]*(?:feet|ft|inches)[^)]*\)', '', english))
    return p


def compile_plan(slug):
    raw = open(os.path.join(HERE, slug + '.txt'), encoding='utf-8').read().splitlines()
    notes = [x[2:] for x in raw if x.startswith('# ')]
    lines = [x for x in raw if x.strip() and not x.startswith('# ')]
    d = build.english(slug)
    src = build.strings(d)
    n = len(list(build.walk(src)))
    if n != len(lines):
        sys.exit(f'{slug}: {len(lines)} lines for {n} strings')
    it = iter(lines)

    def fill(v, path=''):
        if isinstance(v, dict):
            return {k: (x if k == 'type' else fill(x, f'{path}.{k}')) for k, x in v.items()}
        if isinstance(v, list):
            return [fill(x, f'{path}[{i}]') for i, x in enumerate(v)]
        return parse(next(it), path, v)

    plan = fill(src)
    for q, e in zip(plan['quiz'], d['quiz']):
        q['answer'] = e['answer']
    for f, e in zip(plan['facts'], d['facts']):
        f['truth'] = e['isTrue']
    return {'notes': notes, **plan}


def pairs(plan, text, path=''):
    if isinstance(text, str):
        yield path, plan, text
    elif isinstance(text, dict):
        for k, x in text.items():
            if k != 'type':
                yield from pairs(plan[k], x, f'{path}.{k}')
    else:
        for i, x in enumerate(text):
            yield from pairs(plan[i], x, f'{path}[{i}]')


def check(slug, lang):
    err, warn = build.check_lesson(slug, lang), []
    if err:
        return err, warn
    text = json.load(open(os.path.join(TR, lang, 'lessons', slug + '.json'), encoding='utf-8'))
    lo, hi = SLACK.get(lang, (0.75, 1.35))
    for path, p, t in pairs(compile_plan(slug), text):
        if 'means' in p and len(t.split()) > 5:
            warn.append(f'{path}: {len(t.split())} words (1 to 5)')
        if p.get('chars', 0) >= 60 and not lo * p['chars'] <= len(t) <= hi * p['chars']:
            warn.append(f'{path}: {len(t)} characters (target {p["chars"]})')
    return err, warn


def main():
    if sys.argv[1] == 'build':
        os.makedirs(os.path.join(HERE, 'json'), exist_ok=True)
        for f in sorted(glob.glob(os.path.join(HERE, '*.txt'))):
            slug = os.path.basename(f)[:-4]
            with open(os.path.join(HERE, 'json', slug + '.json'), 'w', encoding='utf-8') as out:
                json.dump(compile_plan(slug), out, ensure_ascii=False, indent=1)
            print(slug, 'OK')
    else:
        bad = 0
        for slug in sys.argv[3:]:
            err, warn = check(slug, sys.argv[2])
            bad += bool(err)
            print(slug, 'errors' if err else 'OK', *[f'\n   error: {x}' for x in err], *[f'\n   warning: {x}' for x in warn])
        sys.exit(1 if bad else 0)


if __name__ == '__main__':
    main()
