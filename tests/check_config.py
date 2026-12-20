#!/usr/bin/env python3
"""Checks that the settings form, the config schema and the defaults in the code agree."""
import pathlib, re, sys
import xml.etree.ElementTree as ET

root = pathlib.Path(__file__).resolve().parent.parent / 'src' / 'contents'
schema = {}
for entry in ET.parse(root / 'config' / 'main.xml').getroot().iter():
    if entry.tag.endswith('entry'):
        default = next((c.text or '' for c in entry if c.tag.endswith('default')), '')
        schema[entry.get('name')] = (entry.get('type'), default)
form = {w.get('name')[5:] for w in ET.parse(root / 'ui' / 'config.ui').iter('widget') if w.get('name', '').startswith('kcfg_')}
code = {}
constants = {}
for path in (root / 'ui').glob('*.qml'):
    text = path.read_text()
    for name, value in re.findall(r"const (\w+) = (`[^`]*`|'[^']*')", text):
        constants[name] = value[1:-1]
    for name, value in re.findall(r'readConfig\("(\w+)", ([^)]*)\)', text):
        code[name] = value
strip_names = lambda t: [line.split(';')[0].strip() for line in t.strip().split('\n')]
problems = [f'{n}: in the form but not in the schema' for n in form - set(schema)]
problems += [f'{n}: in the schema but not in the form' for n in set(schema) - form]
problems += [f'{n}: read by the code but not in the schema' for n in set(code) - set(schema) if n != 'debugDesignAuto']
for name, value in code.items():
    if name not in schema:
        continue
    value = constants.get(value, value.strip('"\''))
    if strip_names(value) != strip_names(schema[name][1]):
        problems.append(f'{name}: code default {value[:60]!r} differs from schema default {schema[name][1][:60]!r}')
print('\n'.join(problems) or f'OK: {len(schema)} settings agree')
sys.exit(bool(problems))
