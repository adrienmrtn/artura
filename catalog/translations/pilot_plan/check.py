"""Checks a lesson written from a plan: python3 pilot_plan/check.py <slug> [<slug> ...] (run from catalog/translations/).

Runs the usual build.py checks (same structure as the English source, no empty string, no em dash, length limits),
then compares each text with its plan (warnings only): length from 25% below to 35% above the target
(French runs longer than English), titles and labels of 1 to 5 words.
"""
import json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
import build  # noqa: E402

V2 = '--v2' in sys.argv
LANG = 'pilot_plan/v2/fr' if V2 else 'pilot_plan/fr'
BASE = os.path.join(HERE, 'v2') if V2 else HERE


def pairs(plan, text, path=''):
    """(path, plan object, written string) for every text of the lesson."""
    if isinstance(plan, dict) and ('points' in plan or 'facts' in plan or 'means' in plan):
        yield path, plan, text
    elif isinstance(plan, dict):
        for k, v in plan.items():
            if k in ('notes', 'type', 'thread') or not isinstance(text, dict) or k not in text:
                continue
            yield from pairs(v, text[k], f'{path}.{k}')
    elif isinstance(plan, list) and isinstance(text, list):
        for i, (p, t) in enumerate(zip(plan, text)):
            yield from pairs(p, t, f'{path}[{i}]')


def check(slug):
    err = build.check_lesson(slug, LANG)
    if err:
        return err, []
    plan = json.load(open(os.path.join(BASE, 'plans', slug + '.json')))
    text = json.load(open(os.path.join(BASE, 'fr', 'lessons', slug + '.json')))
    warn = []
    if len(text['teaser']) > 130:
        err.append(f'.teaser: {len(text["teaser"])} characters (max 130)')
    for path, p, t in pairs(plan, text):
        if 'means' in p:
            n = len(t.split())
            if not 1 <= n <= 5:
                warn.append(f'{path}: {n} words (1 to 5)')
        elif p.get('chars'):
            lo, hi = int(p['chars'] * 0.75), int(p['chars'] * 1.35)
            if not lo <= len(t) <= hi:
                warn.append(f'{path}: {len(t)} characters (target {p["chars"]}, {lo} to {hi})')
    return err, warn


def main():
    bad = 0
    for slug in [a for a in sys.argv[1:] if a != '--v2']:
        e, w = check(slug)
        print(slug, 'errors' if e else 'OK')
        for line in e:
            print('   error:', line)
        for line in w:
            print('   warning:', line)
        bad += bool(e)
    sys.exit(1 if bad else 0)


if __name__ == '__main__':
    main()
