# Reads lane transcripts for /tld-hub. They pass 50 MB, so a tick reads only the bytes added
# since the last one.
#   scan.py --find <cwd> <title>              the transcript whose title this is
#   scan.py <transcript> <offset> <pattern>   what is new since that byte; the END line is the
#                                             offset to give the next read
#   scan.py --method <transcript> <KEY>       the skill calls that built this ticket (whole file)
import sys, json, re, os, glob
if sys.argv[1] == '--find':                      # scan.py --find <cwd> <title>
    cwd, title = sys.argv[2], sys.argv[3]
    d = os.path.expanduser('~/.claude/projects/' + re.sub(r'[/.]', '-', cwd))
    for p in sorted(glob.glob(d + '/*.jsonl'), key=os.path.getmtime, reverse=True):
        titles = [l for l in open(p, 'rb') if b'"custom-title"' in l]
        if titles and json.loads(titles[-1]).get('customTitle') == title:
            print(p); break
    sys.exit()
if sys.argv[1] == '--method':                    # scan.py --method <path> <KEY>: whole file
    path, key = sys.argv[2], sys.argv[3]
    for l in open(path, 'rb'):
        if b'"Skill"' not in l: continue
        for x in (json.loads(l).get('message') or {}).get('content') or []:
            if isinstance(x, dict) and x.get('name') == 'Skill':
                i = x.get('input', {})
                if re.fullmatch(r'tld-(full-auto|docs|audit|run-test)', i.get('skill', '')) and re.search(rf'\b{re.escape(key)}\b', i.get('args', '')):
                    print(i['skill'], key)
    sys.exit()
path, offset, pattern = sys.argv[1], int(sys.argv[2]), sys.argv[3]
with open(path, 'rb') as fh:                     # from one byte earlier: a line that starts at the
    fh.seek(max(offset - 1, 0)); raw = fh.read() # offset is kept, a line cut by it is dropped
end = max(offset - 1, 0) + raw.rfind(b'\n') + 1 if b'\n' in raw else offset   # after the last whole line
lines = raw.split(b'\n')[1:] if offset else raw.split(b'\n')
last_text = last_user = None
for l in lines:
    try: d = json.loads(l)
    except Exception: continue
    ts, msg = d.get('timestamp', ''), d.get('message') or {}
    content = msg.get('content') if isinstance(msg.get('content'), list) else []
    if d.get('type') == 'user' and isinstance(msg.get('content'), str):
        last_user = (ts, msg['content'][:300])
    for x in content:
        if x.get('type') == 'text' and d.get('type') == 'assistant':
            last_text = (ts, x['text'])
        if x.get('type') != 'tool_use': continue
        name, inp = x.get('name', ''), x.get('input', {})
        if name == 'Skill': print('SKILL', ts, inp.get('skill'), inp.get('args', '')[:80])
        flat = json.dumps(inp)
        if name.endswith('transitionJiraIssue') or ('acli' in flat and 'transition' in flat):
            print('TRANSITION', ts, flat[:200])
        if name == 'Bash':
            cmd = inp.get('command', '')
            if re.search(r'git commit', cmd): print('COMMIT', ts, cmd[:120])
            if re.search(r'gh pr (merge|create)', cmd): print('PR', ts, cmd[:160])
            if re.search(pattern, cmd): print('SAFETY', ts, cmd[:300])
print('LAST_TEXT', *(last_text or ('-', '')))
print('LAST_USER', *(last_user or ('-', '')))
print('END', end)
