#!/usr/bin/python3
import os
import glob
import re
import logging
import requests
import json
from copy import deepcopy

__apps = {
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
    'go': {
        'type': 'go',
    },
}

__dockerfiles = sorted(
    glob.glob(os.path.join(os.path.dirname(os.path.abspath(__file__)), '*Dockerfile*'))
)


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
