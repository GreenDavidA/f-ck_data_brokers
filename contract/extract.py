"""Extract the app's contract from the CLI's own source: read-only, standard library only.

The contract is a machine-readable specification of each command's control path — the seam
between the CLI and the Mac app. Neither side reads it at runtime; it exists so both test
suites can police the mapping. The CLI end is tests/test_contract.py; the app end is
macos/Tests/FDBAppTests/ContractTests.swift.

Where the data comes from:

* Inputs: cli.COMMANDS, which is already a data table (name, help, arguments and options).
* Handlers: the dispatch table in cli.py, plus the six commands special-cased before it.
  The special cases are checked against the source, so an upstream restructure fails loudly
  instead of silently dropping the link.
* Prompts: an AST scan of the modules that call the prompts API. Literal text, source order
  and the enclosing condition are kept — the condition is the skip rule: the app leaves a
  prompt's answer out when another control already satisfies it.

Run from the repo root:  python3 contract/extract.py
Writes contract/commands.json. Deterministic: same source, same bytes.
"""

import ast
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / 'src'))

from fuck_data_brokers import cli  # noqa: E402

CONTRACT_VERSION = 1

# The closed vocabulary of controls. Each kind has exactly one rendering in the app and one
# place its value travels to: a flag in argv, or a line in stdin.
CONTROL_KINDS = ['text', 'number', 'choice', 'toggle', 'secret', 'confirm', 'menu']

# The modules whose prompts the app pipes answers into — the same scope the anchor tests pin.
PROMPT_MODULES = ['commands.py', 'mailsettings.py', 'cloudmail.py', 'menu.py']

# prompts API call -> control kind. read_prompt is secret or text depending on its argument.
PROMPT_KINDS = {'ask': 'text', 'read_prompt': None, 'menu_number': 'menu', 'confirm_quit': 'confirm'}

# Commands special-cased before cli.py's dispatch table: they are not keys of that table.
# Handlers are dotted paths; each is checked against the source here, so a rename or a move
# fails the extraction instead of quietly recording something stale.
SPECIAL_HANDLERS = {
    'mcp': 'mcp_server.mcp_serve',
    'optout': 'optouts.template',  # imported inside the command's own branch
    'update': 'commands.do_update',
    'password': 'commands.do_password',
    'update-list': 'commands.do_update_list',
    'optout-all': 'commands.do_optout_all',
}

# Prompt sites the app reaches from a command rather than the command's own handler: the
# mailbox interview lives in mailsettings/cloudmail, reached by setup --mail. Each site is
# checked to exist in its module, so a rename fails the extraction.
REACHES = {
    'setup --mail smtp|bridge': ['mailsettings.py:configure'],
    'setup --mail graph|gmail': ['cloudmail.py:configure'],
}


def control_for(opts):
    """The control kind an argparse option renders as, and where its value travels."""
    if opts.get('action') == 'store_true':
        return 'toggle'
    if 'choices' in opts:
        return 'choice'
    type_name = getattr(opts.get('type'), '__name__', '')
    if type_name in ('whole_number', 'int'):
        return 'number'
    return 'text'


def serialize_input(arg, opts):
    entry = {'arg': arg, 'control': control_for(opts)}
    if not arg.startswith('-'):
        entry['positional'] = True
    entry['dest'] = opts.get('dest') or arg.lstrip('-').replace('-', '_')
    if 'choices' in opts:
        entry['choices'] = [str(choice) for choice in opts['choices']]
    if 'default' in opts:
        default = opts['default']
        if isinstance(default, str) and (default.startswith('/') or re.match(r'[A-Za-z]:[\\/]', default)):
            # A default that is a path on the machine running the code (the bundled list's
            # location) means nothing in the contract: record the name, not the local prefix.
            default = re.split(r'[/\\]', default)[-1]
        if isinstance(default, (str, int, float, bool)) or default is None:
            entry['default'] = default
        else:
            entry['default'] = str(default)
    if 'nargs' in opts:
        nargs = opts['nargs']
        entry['nargs'] = nargs if isinstance(nargs, str) else str(nargs)
    if 'metavar' in opts:
        metavar = opts['metavar']
        entry['metavar'] = list(metavar) if isinstance(metavar, tuple) else metavar
    if 'help' in opts:
        entry['help'] = opts['help']
    return entry


def dispatch_handlers(source):
    """command name -> handler function, from cli.py's dispatch table plus the special cases."""
    tree = ast.parse(source)
    table = {}
    for node in ast.walk(tree):
        if not isinstance(node, ast.Dict):
            continue
        pairs = {key.value: value for key, value in zip(node.keys, node.values)
                 if isinstance(key, ast.Constant) and isinstance(key.value, str)
                 and isinstance(value, ast.Lambda)}
        if len(pairs) > len(table):
            table = pairs
    handlers = {}
    for name, lam in table.items():
        handlers[name] = None
        for sub in ast.walk(lam):
            if (isinstance(sub, ast.Call) and isinstance(sub.func, ast.Attribute)
                    and isinstance(sub.func.value, ast.Name) and sub.func.value.id == 'commands'):
                handlers[name] = 'commands.' + sub.func.attr
                break
    for name, handler in SPECIAL_HANDLERS.items():
        if handler not in source:
            raise SystemExit('cli.py no longer dispatches {} to {}: the contract '
                             'extractor\'s special-case list is stale'.format(name, handler))
        handlers[name] = handler
    return handlers


def _secret(call):
    for keyword in call.keywords:
        if keyword.arg == 'secret' and isinstance(keyword.value, ast.Constant):
            return bool(keyword.value.value)
    if len(call.args) > 1 and isinstance(call.args[1], ast.Constant):
        return bool(call.args[1].value)
    return False


def prompt_calls(module, source):
    """Every prompts.<ask|read_prompt|menu_number|confirm_quit>(...) call, in source order,
    with its enclosing function and the condition of the innermost enclosing if (the skip rule)."""
    tree = ast.parse(source)
    parents = {}
    for node in ast.walk(tree):
        for child in ast.iter_child_nodes(node):
            parents[child] = node
    found = []
    for node in ast.walk(tree):
        if not (isinstance(node, ast.Call) and isinstance(node.func, ast.Attribute)):
            continue
        if not (isinstance(node.func.value, ast.Name) and node.func.value.id == 'prompts'):
            continue
        via = node.func.attr
        if via not in PROMPT_KINDS or not node.args:
            continue
        func, cursor = '<module>', node
        while cursor in parents:
            cursor = parents[cursor]
            if isinstance(cursor, (ast.FunctionDef, ast.AsyncFunctionDef)):
                func = cursor.name
                break
        condition, cursor = None, node
        while cursor in parents:
            cursor = parents[cursor]
            if isinstance(cursor, ast.If):
                condition = ast.get_source_segment(source, cursor.test) or '?'
                break
        first = node.args[0]
        if isinstance(first, ast.Constant) and isinstance(first.value, str):
            text, literal = first.value, True
        else:
            text = (ast.get_source_segment(source, first) or '?').replace('\n', ' ')
            literal = False
        kind = PROMPT_KINDS[via]
        if kind is None:  # read_prompt: secret or text
            kind = 'secret' if _secret(node) else 'text'
        entry = {
            'at': '{}:{}'.format(module, node.lineno),
            'via': via,
            'control': kind,
            'text': text[:160],
            'literal': literal,
            'function': func,
        }
        if condition:
            entry['skip_if'] = condition[:120]
        found.append((node.lineno, node.col_offset, entry))
    found.sort(key=lambda item: (item[2]['function'] != '<module>', item[0], item[1]))
    return [entry for _, _, entry in found]


def scan_prompt_sites():
    """The prompts grouped into sites: one per module function, in first-asked order."""
    sites = []
    for module in PROMPT_MODULES:
        source = (ROOT / 'src' / 'fuck_data_brokers' / module).read_text(encoding='utf-8')
        by_function, order = {}, []
        for call in prompt_calls(module, source):
            if call['function'] not in by_function:
                by_function[call['function']] = []
                order.append(call['function'])
            by_function[call['function']].append(call)
        for func in order:
            sites.append({'module': module, 'function': func, 'prompts': by_function[func]})
    return sites


def setup_interview_fields():
    """The setup interview's field order, as data: the fields list in do_setup."""
    source = (ROOT / 'src' / 'fuck_data_brokers' / 'commands.py').read_text(encoding='utf-8')
    for node in ast.walk(ast.parse(source)):
        if isinstance(node, ast.FunctionDef) and node.name == 'do_setup':
            for sub in ast.walk(node):
                if isinstance(sub, ast.Assign) and any(isinstance(t, ast.Name) and t.id == 'fields'
                                                       for t in sub.targets):
                    if isinstance(sub.value, (ast.List, ast.Tuple)):
                        return [elt.elts[0].value for elt in sub.value.elts
                                if isinstance(elt, ast.Tuple) and elt.elts
                                and isinstance(elt.elts[0], ast.Constant)]
    raise SystemExit('do_setup no longer has a flat fields list: the contract extractor needs '
                     'the setup interview\'s field order and cannot find it')


def module_defines(module, func):
    source = (ROOT / 'src' / 'fuck_data_brokers' / module).read_text(encoding='utf-8')
    return any(isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef)) and node.name == func
               for node in ast.parse(source).body)


def build_contract():
    cli_source = (ROOT / 'src' / 'fuck_data_brokers' / 'cli.py').read_text(encoding='utf-8')
    handlers = dispatch_handlers(cli_source)
    sites = scan_prompt_sites()
    for link in REACHES.values():
        for site in link:
            module, func = site.split(':')
            if not module_defines(module, func):
                raise SystemExit('the contract\'s reaches list names {}:{} but that function no '
                                 'longer exists: the extractor\'s reach list is stale'.format(module, func))
    commands = []
    for name, help_text, args in cli.COMMANDS:
        if name not in handlers:
            raise SystemExit('cli.py does not dispatch {}: its dispatch table (or the '
                             'special-case list) no longer covers every command'.format(name))
        entry = {
            'name': name,
            'help': help_text,
            'handler': handlers[name],
            'json_output': any(arg == '--json' for arg, _ in args),
            'inputs': [serialize_input(arg, opts) for arg, opts in args],
        }
        if name == 'setup':
            entry['interview_fields'] = setup_interview_fields()
        commands.append(entry)
    return {
        'contract_version': CONTRACT_VERSION,
        'control_vocabulary': CONTROL_KINDS,
        'commands': commands,
        'prompt_sites': sites,
        'reaches': REACHES,
    }


def main():
    contract = build_contract()
    out = ROOT / 'contract' / 'commands.json'
    out.write_text(json.dumps(contract, indent=1, ensure_ascii=False) + '\n', encoding='utf-8')
    prompts = [p for site in contract['prompt_sites'] for p in site['prompts']]
    print('wrote {} ({} commands, {} inputs, {} prompt sites, {} prompts: {} secret, {} conditional)'.format(
        out.relative_to(ROOT), len(contract['commands']),
        sum(len(c['inputs']) for c in contract['commands']),
        len(contract['prompt_sites']), len(prompts),
        sum(p['control'] == 'secret' for p in prompts),
        sum('skip_if' in p for p in prompts)))


if __name__ == '__main__':
    main()
