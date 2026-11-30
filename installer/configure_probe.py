#!/usr/bin/env python3
"""Interactive upstream model probe and selection helper for configure.sh.

Reads nothing from argv beyond mode/connection info, prints prompts to stderr,
and prints only final shell assignments to stdout so the caller can capture them:

    UPSTREAM_MODEL=<model id>
    CLAUDE_CODE_MAX_CONTEXT_TOKENS=<tokens>   (only when explicitly chosen)
"""
import json
import sys
import urllib.error
import urllib.parse
import urllib.request

CONTEXT_KEYS = (
    'max_input_tokens',
    'context_window',
    'context_window_size',
    'context_length',
    'context_tokens',
    'max_context_tokens',
    'max_model_len',
    'max_tokens',
)


def eprint(*args, **kwargs):
    kwargs['file'] = sys.stderr
    kwargs['flush'] = True
    print(*args, **kwargs)


def fetch_models(api_base, api_key, timeout=10):
    url = api_base.rstrip('/') + '/models'
    req = urllib.request.Request(url, headers={'Authorization': 'Bearer ' + api_key})
    host = urllib.parse.urlsplit(url).hostname or ''
    if host in ('localhost', '127.0.0.1', '::1'):
        # Never route loopback probes through a corporate proxy.
        opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
    else:
        # Keep environment proxy behavior: intranet APIs are often reachable
        # only through the deployment proxy policy.
        opener = urllib.request.build_opener()
    with opener.open(req, timeout=timeout) as resp:
        payload = json.loads(resp.read().decode('utf-8'))
    data = payload.get('data') if isinstance(payload, dict) else None
    if not isinstance(data, list):
        raise ValueError('unexpected /models response shape')
    models = []
    for entry in data:
        if not isinstance(entry, dict) or not entry.get('id'):
            continue
        tokens = extract_context_tokens(entry)
        models.append({'id': str(entry['id']), 'context_tokens': tokens})
    return models


def extract_context_tokens(entry):
    candidates = [entry]
    for nest in ('model_info', 'litellm_params', 'info', 'metadata'):
        if isinstance(entry.get(nest), dict):
            candidates.append(entry[nest])
    for obj in candidates:
        for key in CONTEXT_KEYS:
            value = obj.get(key)
            if isinstance(value, (int, float)) and value >= 1024:
                return int(value)
            if isinstance(value, str) and value.isdigit() and int(value) >= 1024:
                return int(value)
    return None


def read_input(prompt):
    eprint(prompt, end='')
    line = sys.stdin.readline()
    if line == '':
        raise SystemExit('no input available; use --non-interactive with explicit flags')
    return line.strip()


def main():
    if len(sys.argv) < 4 or sys.argv[1] != 'interact':
        raise SystemExit('usage: configure_probe.py interact <api_base> <api_key> [current_model]')
    api_base, api_key = sys.argv[2], sys.argv[3]
    current_model = sys.argv[4] if len(sys.argv) > 4 else ''

    eprint('probing upstream model list at %s/models ...' % api_base.rstrip('/'))
    probe_error = None
    try:
        models = fetch_models(api_base, api_key)
    except urllib.error.HTTPError as exc:
        probe_error = 'HTTP %s from /models (check API key/permissions)' % exc.code
        models = []
    except Exception as exc:  # probe must never crash configuration; fall back to manual entry
        probe_error = '%s: %s' % (type(exc).__name__, exc)
        models = []

    model = ''
    probed_context = None
    if models:
        eprint('available models:')
        default_index = 0
        for index, item in enumerate(models, 1):
            suffix = '  context=%s' % item['context_tokens'] if item['context_tokens'] else ''
            marker = ''
            if item['id'] == current_model:
                default_index = index - 1
                marker = '  (current)'
            eprint('  %d) %s%s%s' % (index, item['id'], suffix, marker))
        default_id = models[default_index]['id']
        choice = read_input('select model [1-%d, or type a model id] (default %s): ' % (len(models), default_id))
        if not choice:
            model = default_id
        elif choice.isdigit() and 1 <= int(choice) <= len(models):
            model = models[int(choice) - 1]['id']
        else:
            model = choice
        for item in models:
            if item['id'] == model:
                probed_context = item['context_tokens']
                break
    else:
        eprint('WARN: model list probe failed: %s' % (probe_error or 'empty model list'))
        eprint('falling back to manual entry; doctor may not be able to validate the model name.')
        default_hint = ' (default %s)' % current_model if current_model else ''
        model = read_input('upstream model%s: ' % default_hint) or current_model

    if not model:
        raise SystemExit('no model selected')

    context_tokens = ''
    if probed_context:
        answer = read_input('context window tokens for %s (default %s, probed; enter to accept or type a value): ' % (model, probed_context))
        context_tokens = answer or str(probed_context)
    else:
        answer = read_input('context window tokens for %s (unknown; enter to skip correction, or type e.g. 128000): ' % model)
        context_tokens = answer

    if context_tokens:
        if not context_tokens.isdigit() or int(context_tokens) < 1024:
            raise SystemExit('invalid context window value: %s' % context_tokens)

    print('UPSTREAM_MODEL=%s' % model)
    if context_tokens:
        print('CLAUDE_CODE_MAX_CONTEXT_TOKENS=%s' % int(context_tokens))


if __name__ == '__main__':
    main()
