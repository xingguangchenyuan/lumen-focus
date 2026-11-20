from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parent.parent

# String arguments without interpolation only. Dynamic values remain expressions;
# contributors can promote them to named ICU placeholders after reviewing copy.
LITERAL = r"(?:r)?(?:'(?:(?:\\.)|[^'\\\n])*'|\"(?:(?:\\.)|[^\"\\\n])*\")"
CALL = re.compile(r'\b(?P<context>[A-Za-z_]\w*)\.t\(\s*(?P<zh>' + LITERAL + r')\s*,\s*(?P<en>' + LITERAL + r')\s*,?\s*\)')


def unquote(literal: str) -> str:
    raw = literal.startswith('r')
    if raw:
        literal = literal[1:]
    value = literal[1:-1]
    if raw:
        return value
    return re.sub(r"\\([nrt'\"\\$])", lambda m: {'n': '\n', 'r': '\r', 't': '\t'}.get(m[1], m[1]), value)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument('scopes', nargs='+', help='Frozen feature folders or files')
    options = parser.parse_args()
    english_path, chinese_path = ROOT / 'lib/l10n/app_en.arb', ROOT / 'lib/l10n/app_zh.arb'
    english, chinese = [json.loads(path.read_text(encoding='utf-8')) for path in (english_path, chinese_path)]
    known = {(chinese[key], value): key for key, value in english.items()
             if not key.startswith('@') and key in chinese and isinstance(value, str)}
    changed = 0
    for scope in options.scopes:
        target = ROOT / scope
        for path in ([target] if target.is_file() else target.rglob('*.dart')):
            if 'generated' in path.parts:
                continue
            source = path.read_text(encoding='utf-8')
            def replace(match: re.Match) -> str:
                zh_literal, en_literal = match['zh'], match['en']
                if '$' in zh_literal or '$' in en_literal:
                    return match[0]
                zh, en = unquote(zh_literal), unquote(en_literal)
                if '{' in zh or '{' in en or '}' in zh or '}' in en:
                    return match[0]
                pair = zh, en
                key = known.get(pair)
                if key is None:
                    key = 'copy' + hashlib.sha1((zh + '\x00' + en).encode()).hexdigest()[:10]
                    known[pair] = key
                    english[key], chinese[key] = en, zh
                return f"{match['context']}.l10n.{key}"
            replacement, count = CALL.subn(replace, source)
            if replacement != source:
                path.write_text(replacement, encoding='utf-8')
                changed += count
    for path, data in ((english_path, english), (chinese_path, chinese)):
        path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    print(f'Updated {changed} static calls; ARB message count = {len(known)}')


if __name__ == '__main__':
    main()
