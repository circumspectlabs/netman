#!/usr/bin/python3
import os
import glob
import re
import logging
from typing import Any, Optional
import datetime
import requests
import json
from copy import deepcopy

__apps = {
    'alpine': {
        'type': 'alpine',
        'rules': [
            {   # not everyone has adopted it yet
                'match': r'^3[.]25$',
                'action': 'drop',
                'until': '2026-12-31',
            },
            {
                'match': r'^3[.][0-9]+$',
                'action': 'keep',
            },
        ]
    },
    'sops': {
        'type': 'github',
        'github': 'getsops/sops'
    },
    'gotemplate': {
        'type': 'github',
        'github': 'coveooss/gotemplate'
    },
    'tini': {
        'type': 'github',
        'github': 'krallin/tini'
    },
    'gitsync': {
        'type': 'github',
        'github': 'kubernetes/git-sync',
    },
    'gosu': {
        'type': 'github',
        'github': 'tianon/gosu',
    },
    'chisel': {
        'type': 'github',
        'github': 'jpillora/chisel',
    },
    'pangolin': {
        'type': 'github',
        'github': 'fosrl/cli',
    },
    'xray': {
        'type': 'github',
        'github': 'XTLS/Xray-core',
    },
    'gost': {
        'type': 'github',
        'github': 'go-gost/gost',
    },
    'wstunnel': {
        'type': 'github',
        'github': 'erebe/wstunnel'
    },
    'go': {
        'type': 'go',
    },
}

__dockerfiles = sorted(
    glob.glob(os.path.join(os.path.dirname(os.path.abspath(__file__)), '*Dockerfile*'))
)


def __filter_by_match(versions: list[str], match: str) -> list[str]:
    pattern = re.compile(match)
    return [v for v in versions if pattern.match(v)]


def __filter_by_match_extract(versions: list[str], match_extract: str) -> list[str]:
    pattern = re.compile(match_extract)

    regroup = []
    for v in versions:
        match = pattern.match(v)
        if match:
            regroup.append(match.group(1))
    return regroup


def __filter_strip(versions: list[str]) -> list[str]:
    return [v.strip(' v') for v in versions]


def __filter_by_rules(versions: list[str], rules: list[dict]) -> list[str]:
    today = datetime.date.today().isoformat()

    def rule_active(rule: dict) -> bool:
        since = rule.get('since')
        until = rule.get('until')
        if since and today < since:
            return False
        if until and today >= until:
            return False
        return True

    keep_patterns = [re.compile(r['match']) for r in rules if r['action'] == 'keep' and rule_active(r)]  # type: ignore
    drop_patterns = [re.compile(r['match']) for r in rules if r['action'] == 'drop' and rule_active(r)]  # type: ignore

    def allowed(version: str) -> bool:
        if any(p.match(version) for p in drop_patterns):
            return False
        if any(p.match(version) for p in keep_patterns):
            return True
        return False  # no keep rule matched: drop by default

    versions = [v for v in versions if allowed(v)]

    return versions


def version_alpine(**kvargs: dict[str, Any]) -> Optional[str]:
    response = requests.get(
        url=f'https://dl-cdn.alpinelinux.org/alpine/',
        allow_redirects=True,
    )
    response.raise_for_status()
    html = response.text

    links = re.findall(r'<a href="([^"]+)">([^<]+)</a>', html)
    links = [(href, text) for href, text in links if href == text]

    pattern = re.compile(r'^v?[0-9._-]+[a-zA-Z0-9._-]*$')

    versions = []
    for href, _ in links:
        name = href.strip(' /')
        if pattern.match(name):
            versions.append(name)

    if 'match' in kvargs:
        versions = __filter_by_match(versions, kvargs['match'])  # type: ignore

    if len(versions) == 0:
        return None

    if 'match_extract' in kvargs:
        versions = __filter_by_match_extract(versions, kvargs['match_extract'])  # type: ignore
    else:
        versions = __filter_strip(versions)  # type: ignore

    rules: list = kvargs.get('rules', [])  # type: ignore
    if rules:
        versions = __filter_by_rules(versions, rules)

    if len(versions) == 0:
        return None

    def key(v):
        nums = re.findall(r'\d+', v)
        return tuple(map(int, nums))

    return max(versions, key=key)


def version_github(github: str) -> str:
    response = requests.head(
        url=f'https://github.com/{github}/releases/latest',
    )
    for header in response.headers.keys():
        if header.lower() == 'location':
            location = response.headers.get(header)
            return location.split('/')[-1].strip(' v')

    return None


def version_go() -> str:
    response = requests.get(
        url=f'https://go.dev/dl/',
        params={'mode': 'json'},
        allow_redirects=True,
    )
    for header in response.headers.keys():
        if header.lower() == 'content-type':
            if response.headers.get(header) == 'application/json':
                break
            else:
                return None

    versions = []
    try:
        versions = json.loads(response.text)
    except:
        return None

    for version in versions:
        if version['stable']:
            return re.sub(r'^go', '', version['version'])

    return None


def main() -> None:
    logging.basicConfig(
        level=logging.INFO,
        format='%(asctime)s,%(msecs)03d [%(levelname)s]: %(message)s',
        datefmt='%Y-%m-%d %H:%M:%S',
    )

    upgrades = []
    lines = []

    search = re.compile(r'^ARG[ ]+(?P<name>[^=]+)=(?P<value>[^#]+)(?P<comment>|#.+)$')

    for __dockerfile in __dockerfiles:
        logging.info(f'Handling "{__dockerfile}"')

        with open(__dockerfile, 'r') as fd:
            for line in fd.readlines():
                lines.append(line.rstrip(' \n'))

                groups = search.match(line)
                if groups is not None:
                    name = groups.group('name').strip(' \n')
                    value = groups.group('value').strip(' \n')
                    comment = groups.group('comment').strip(' \n')

                    if not name.endswith('_VERSION'):
                        continue

                    appname = name.replace('_VERSION', '').lower()

                    if appname not in __apps.keys():
                        logging.warning(f"{__dockerfile}: Found {name} variable ({value}), but the method of detecting the latest version hasn't been defined")
                        continue

                    func = globals()[f"version_{__apps[appname]['type']}"]
                    args = deepcopy(__apps[appname])
                    del args['type']

                    old_version = value
                    new_version = func(**args)

                    if old_version != new_version:
                        upgrades.append({
                            'name': name,
                            'value': value,
                            'comment': comment,
                            'appname': appname,
                            'old_version': old_version,
                            'new_version': new_version,
                        })

        for i in range(len(lines)):
            groups = search.match(lines[i])
            if groups is None:
                continue

            name = groups.group('name').strip(' \n')
            value = groups.group('value').strip(' \n')
            comment = groups.group('comment').strip(' \n')
            appname = name.replace('_VERSION', '').lower()
            old_version = ''
            new_version = ''

            if not name.endswith('_VERSION'):
                continue

            for item in upgrades:
                if item['name'] == name and item['value'] == value:
                    old_version = item['old_version']
                    new_version = item['new_version']
                    break

            if old_version == '' and new_version == '':
                continue

            logging.info(f'{__dockerfile}: Upgradeing "{name}" from {old_version} to {new_version}')

            if item['comment'] != '':
                lines[i] = f'ARG {name}={new_version} # {comment}'
            else:
                lines[i] = f'ARG {name}={new_version}'

        with open(__dockerfile, 'w') as fd:
            for line in lines:
                fd.write(f'{line}\n')

if __name__ == '__main__':
    main()
